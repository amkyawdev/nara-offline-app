/// Downloads, verifies and deletes Nara voice packs.
///
/// A voice pack is three files (~186 MB) stored under the app's private files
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
    } on Object {
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
    }
    return dir;
  }

  Future<int> _downloadFile({
    required String url,
    required File target,
    required void Function(int received, int total) onProgress,
    bool Function()? isCancelled,
  }) async {
    final int resumeFrom = await target.exists() ? await target.length() : 0;
    final HttpClient client = HttpClient();
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      if (resumeFrom > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$resumeFrom-');
      }
      final HttpClientResponse response = await request.close();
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
          if (isCancelled?.call() ?? false) {
            throw const _Cancelled();
          }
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

  Future<void> delete(NaraVoice voice) async {
    final Directory directory = Directory(await directoryFor(voice));
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}
