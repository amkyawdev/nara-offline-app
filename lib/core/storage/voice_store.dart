/// Downloads, verifies and deletes Nara voice packs.
///
/// A voice pack is three files (~190 MB) stored under the app's private files
/// directory. Everything after the download works with the radio off.
library;

import 'dart:async';
import 'dart:io';

import 'package:nara_tts/shared/models/voices.dart';
import 'package:nara_tts/core/platform/nara_method_channel.dart';

class InstalledVoice {
  const InstalledVoice({
    required this.voice,
    required this.directory,
    required this.bytes,
  });

  final NaraVoice voice;
  final String directory;
  final int bytes;

  String get label => voice.name;
}

class VoiceDownloadProgress {
  const VoiceDownloadProgress({
    required this.file,
    required this.fileFraction,
    required this.receivedBytes,
    required this.totalBytes,
  });

  final String file;
  final double fileFraction;
  final int receivedBytes;
  final int totalBytes;

  double get fraction => totalBytes == 0 ? 0 : receivedBytes / totalBytes;
}

class VoiceStore {
  VoiceStore(this.engine);

  final NaraEngine engine;
  String? _root;

  Future<String> root() async {
    _root ??= '${await engine.filesDir()}/voices';
    return _root!;
  }

  Future<String> directoryFor(NaraVoice voice) async =>
      '${await root()}/${voice.id}';

  /// Voices whose three files are all present on disk.
  Future<List<InstalledVoice>> installed() async {
    final List<InstalledVoice> found = <InstalledVoice>[];
    for (final NaraVoice voice in naraVoices) {
      final String dir = await directoryFor(voice);
      final bool complete = File('$dir/encoder.onnx').existsSync() &&
          File('$dir/decoder.onnx').existsSync() &&
          File('$dir/voice.json').existsSync();
      if (!complete) continue;
      found.add(InstalledVoice(
        voice: voice,
        directory: dir,
        bytes: await engine.directoryBytes(dir),
      ));
    }
    return found;
  }

  /// True when [voice] is already installed (used to avoid a re-download).
  Future<bool> isInstalled(NaraVoice voice) async {
    final String dir = await directoryFor(voice);
    return File('$dir/encoder.onnx').existsSync() &&
        File('$dir/decoder.onnx').existsSync() &&
        File('$dir/voice.json').existsSync();
  }

  /// True when all three files match the published SHA-256 checksums.
  Future<bool> verify(NaraVoice voice) async {
    final String dir = await directoryFor(voice);
    final List<List<String>> files = <List<String>>[
      <String>['voice.json', voice.metadataSha256],
      <String>['encoder.onnx', voice.encoderSha256],
      <String>['decoder.onnx', voice.decoderSha256],
    ];
    for (final List<String> entry in files) {
      final File file = File('$dir/${entry[0]}');
      if (!await file.exists()) return false;
      final String digest = await engine.sha256File(file.path);
      if (digest.toLowerCase() != entry[1].toLowerCase()) return false;
    }
    return true;
  }

  /// Download and verify one voice pack.
  ///
  /// Throws when a file fails its published SHA-256, and removes the partial
  /// download so the next attempt starts clean.
  Future<String> download(
    NaraVoice voice, {
    void Function(VoiceDownloadProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final String dir = await directoryFor(voice);
    final Directory directory = Directory(dir);
    await directory.create(recursive: true);

    final List<List<String>> files = <List<String>>[
      <String>['voice.json', voice.metadataSha256],
      <String>['encoder.onnx', voice.encoderSha256],
      <String>['decoder.onnx', voice.decoderSha256],
    ];

    var completedBytes = 0;
    try {
      for (int i = 0; i < files.length; i++) {
        final String name = files[i][0];
        final String expected = files[i][1];
        final File target = File('$dir/$name');
        final File partial = File('$dir/$name.part');

        if (await target.exists()) {
          final String existing = await engine.sha256File(target.path);
          if (existing.toLowerCase() == expected.toLowerCase()) {
            completedBytes += await target.length();
            continue;
          }
          await target.delete();
          if (await partial.exists()) await partial.delete();
        }

        final int bytes = await _downloadFile(
          url: voice.urlFor(name),
          target: partial,
          onProgress: (int received, int total) {
            onProgress?.call(VoiceDownloadProgress(
              file: name,
              fileFraction: total == 0 ? 0 : received / total,
              receivedBytes: completedBytes + received,
              totalBytes: NaraVoice.downloadBytes,
            ));
          },
          isCancelled: isCancelled,
        );

        final String digest = await engine.sha256File(partial.path);
        if (digest.toLowerCase() != expected.toLowerCase()) {
          await partial.delete();
          throw StateError('$name failed its checksum');
        }
        if (await target.exists()) await target.delete();
        await partial.rename(target.path);
        completedBytes += bytes;
      }
    } on _Cancelled {
      // Keep the verified files and the per-chunk partials so the next attempt
      // resumes instead of starting from zero.
      rethrow;
    } on Object {
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
    }
    return dir;
  }

  /// Downloads one file. Large files are fetched over several parallel range
  /// requests; each chunk is kept in its own `.part.<n>` file so an interrupted
  /// download resumes where it stopped instead of starting over.
  Future<int> _downloadFile({
    required String url,
    required File target,
    required void Function(int received, int total) onProgress,
    bool Function()? isCancelled,
  }) async {
    final _RemoteFile? remote = await _probe(url);
    if (remote == null || remote.total <= 0) {
      return _downloadSingle(
        url: url,
        target: target,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    }
    if (!remote.ranges || remote.total < _parallelThreshold) {
      return _downloadSingle(
        url: url,
        target: target,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    }

    // A partial file from an older single-stream build cannot be resumed as
    // chunks, so start clean.
    if (await target.exists()) await target.delete();

    final int total = remote.total;
    final int chunks = total >= 64 * 1024 * 1024 ? 6 : 4;
    final List<int> starts = List<int>.generate(chunks, (int i) => total * i ~/ chunks);
    final List<int> ends = List<int>.generate(
      chunks,
      (int i) => (i == chunks - 1 ? total : total * (i + 1) ~/ chunks) - 1,
    );
    final List<File> parts = List<File>.generate(
      chunks,
      (int i) => File('${target.path}.part.$i'),
    );
    final List<int> received = List<int>.filled(chunks, 0);
    var lastReport = DateTime.now().millisecondsSinceEpoch;

    void report() {
      final int now = DateTime.now().millisecondsSinceEpoch;
      if (now - lastReport < 150) return;
      lastReport = now;
      onProgress(received.fold<int>(0, (int a, int b) => a + b), total);
    }

    final HttpClient client = HttpClient()..maxConnectionsPerHost = chunks;
    try {
      await Future.wait<void>(<Future<void>>[
        for (var i = 0; i < chunks; i++)
          _downloadRange(
            client: client,
            url: url,
            part: parts[i],
            start: starts[i],
            end: ends[i],
            onBytes: (int delta) {
              received[i] += delta;
              report();
            },
            isCancelled: isCancelled,
          ),
      ]);

      final IOSink sink = target.openWrite(mode: FileMode.write);
      try {
        for (final File part in parts) {
          await sink.addStream(part.openRead());
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      for (final File part in parts) {
        if (await part.exists()) await part.delete();
      }
      onProgress(total, total);
      return total;
    } on Object catch (error) {
      if (error is! _Cancelled) {
        for (final File part in parts) {
          if (await part.exists()) await part.delete();
        }
        if (await target.exists()) await target.delete();
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _downloadRange({
    required HttpClient client,
    required String url,
    required File part,
    required int start,
    required int end,
    required void Function(int delta) onBytes,
    bool Function()? isCancelled,
  }) async {
    final int expected = end - start + 1;
    var existing = await part.exists() ? await part.length() : 0;
    if (existing > expected) {
      await part.delete();
      existing = 0;
    }
    if (existing > 0) onBytes(existing);
    if (existing == expected) return;
    var attempts = 0;
    while (existing < expected) {
      attempts++;
      try {
        final HttpClientResponse response = await _get(
          client,
          url,
          range: 'bytes=${start + existing}-$end',
        );
        if (response.statusCode != HttpStatus.partialContent) {
          await response.drain<void>();
          throw HttpException('HTTP ${response.statusCode} for $url');
        }
        final IOSink sink = part.openWrite(mode: FileMode.append);
        try {
          await for (final List<int> chunk in response) {
            if (isCancelled?.call() ?? false) throw const _Cancelled();
            sink.add(chunk);
            existing += chunk.length;
            onBytes(chunk.length);
          }
        } finally {
          await sink.flush();
          await sink.close();
        }
      } on Object {
        if (attempts >= 4 || (isCancelled?.call() ?? false)) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 400 * attempts));
      }
    }
  }

  /// Single-connection fallback with byte-range resume.
  Future<int> _downloadSingle({
    required String url,
    required File target,
    required void Function(int received, int total) onProgress,
    bool Function()? isCancelled,
  }) async {
    final int resumeFrom = await target.exists() ? await target.length() : 0;
    final HttpClient client = HttpClient();
    try {
      final HttpClientResponse response = await _get(
        client,
        url,
        range: resumeFrom > 0 ? 'bytes=$resumeFrom-' : null,
      );
      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.partialContent) {
        throw HttpException('HTTP ${response.statusCode} for $url');
      }
      final bool appending = response.statusCode == HttpStatus.partialContent;
      final int total = (response.contentLength < 0 ? 0 : response.contentLength) +
          (appending ? resumeFrom : 0);
      final IOSink sink =
          target.openWrite(mode: appending ? FileMode.append : FileMode.write);
      var received = appending ? resumeFrom : 0;
      try {
        await for (final List<int> chunk in response) {
          if (isCancelled?.call() ?? false) throw const _Cancelled();
          sink.add(chunk);
          received += chunk.length;
          onProgress(received, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      return received;
    } finally {
      client.close(force: true);
    }
  }

  /// Resolves the Hugging Face redirect chain once to learn the final size and
  /// whether the CDN honours range requests.
  Future<_RemoteFile?> _probe(String url) async {
    final HttpClient client = HttpClient();
    try {
      final HttpClientResponse response = await _get(client, url, range: 'bytes=0-0');
      final bool ranges = response.statusCode == HttpStatus.partialContent;
      final String? range = response.headers.value('content-range');
      final int total = range != null && range.contains('/')
          ? (int.tryParse(range.split('/').last) ?? 0)
          : (response.contentLength > 0 ? response.contentLength : 0);
      if (ranges) {
        await response.drain<void>();
      }
      return _RemoteFile(total: total, ranges: ranges);
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<HttpClientResponse> _get(
    HttpClient client,
    String url, {
    String? range,
  }) async {
    Uri current = Uri.parse(url);
    for (var hop = 0; hop < 6; hop++) {
      final HttpClientRequest request = await client.getUrl(current)
        ..followRedirects = false
        ..headers.set(HttpHeaders.userAgentHeader, 'nara-android/2.0');
      if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
      final HttpClientResponse response = await request.close();
      if (response.statusCode >= 300 &&
          response.statusCode < 400 &&
          response.headers.value(HttpHeaders.locationHeader) != null) {
        final String location = response.headers.value(HttpHeaders.locationHeader)!;
        await response.drain<void>();
        current = current.resolve(location);
        continue;
      }
      return response;
    }
    throw HttpException('too many redirects for $url');
  }

  Future<void> delete(NaraVoice voice) async {
    final Directory directory = Directory(await directoryFor(voice));
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _RemoteFile {
  const _RemoteFile({required this.total, required this.ranges});

  final int total;
  final bool ranges;
}

const int _parallelThreshold = 8 * 1024 * 1024;
