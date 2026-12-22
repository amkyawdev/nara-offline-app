/// Bridge to the Kotlin ONNX engine.
///
/// Text work (number verbalisation, G2P, tokenising, style picking) happens in
/// Dart; the native side owns the two ONNX graphs, the audio track and file
/// exports.
library;

import 'dart:async';

import 'package:flutter/services.dart';

import 'package:nara_tts/features/recap/models/recap_scene.dart';

/// One subtitle cue for timeline playback/export.
class TimelineCue {
  const TimelineCue({required this.startMs, required this.chunks});

  final int startMs;
  final List<EncodedChunk> chunks;

  Map<String, Object?> toMap() => <String, Object?>{
        'startMs': startMs,
        'chunks': chunks.map((EncodedChunk c) => c.toMap()).toList(),
      };
}

/// One encoder run, ready to synthesise.
class EncodedChunk {
  const EncodedChunk({required this.tokens, required this.styleIndex});

  /// Vocabulary ids, without the padding tokens the model adds itself.
  final List<int> tokens;

  /// Index into the voice pack's style vectors.
  final int styleIndex;

  Map<String, Object?> toMap() => <String, Object?>{
        'tokens': tokens,
        'style': styleIndex,
      };
}

/// One selected recap segment, in the source video timeline.
class RecapSegmentInput {
  const RecapSegmentInput({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int startMs;
  final int endMs;
  final String text;

  Map<String, Object?> toMap() => <String, Object?>{
        'startMs': startMs,
        'endMs': endMs,
        'text': text,
      };
}

/// The MP4 written by the native recap renderer.
class RecapRenderResult {
  const RecapRenderResult({
    required this.path,
    required this.durationMs,
    required this.width,
    required this.height,
    this.mode = 'transcode',
  });

  final String path;
  final int durationMs;
  final int width;
  final int height;

  /// `copy` when the native stream muxer produced the file without re-encoding.
  final String mode;

  bool get streamCopied => mode == 'copy';
}

/// Basic video metadata read by the native bridge.
class VideoInfo {
  const VideoInfo({
    required this.durationMs,
    required this.width,
    required this.height,
    required this.hasAudio,
  });

  final int durationMs;
  final int width;
  final int height;
  final bool hasAudio;

  factory VideoInfo.fromMap(Map<Object?, Object?> map) => VideoInfo(
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
        width: (map['width'] as num?)?.toInt() ?? 0,
        height: (map['height'] as num?)?.toInt() ?? 0,
        hasAudio: map['hasAudio'] == true,
      );
}

/// One subtitle cue read from the video's embedded text track.
class EmbeddedSubtitle {
  const EmbeddedSubtitle({
    required this.startMs,
    required this.endMs,
    required this.text,
    this.gender,
  });

  final int startMs;
  final int endMs;
  final String text;
  final String? gender;

  factory EmbeddedSubtitle.fromMap(Map<Object?, Object?> map) => EmbeddedSubtitle(
        startMs: (map['startMs'] as num?)?.toInt() ?? 0,
        endMs: (map['endMs'] as num?)?.toInt() ?? 0,
        text: '${map['text'] ?? ''}',
        gender: map['gender'] == null ? null : '${map['gender']}',
      );
}

/// Whether the on-device Burmese ASR model is installed.
class AsrStatus {
  const AsrStatus({required this.ready});

  final bool ready;

  factory AsrStatus.fromMap(Map<Object?, Object?> map) =>
      AsrStatus(ready: map['ready'] == true);
}

/// Playback / synthesis state pushed from the native engine.
class EngineEvent {
  const EngineEvent({
    required this.type,
    this.state,
    this.message,
    this.index,
    this.total,
    this.elapsedMs,
    this.file,
    this.done,
    this.bytesTotal,
  });

  final String type;
  final String? state;
  final String? message;
  final int? index;
  final int? total;
  final int? elapsedMs;
  final String? file;
  final int? done;
  final int? bytesTotal;

  static EngineEvent? fromEvent(dynamic raw) {
    if (raw is! Map) return null;
    final Map<Object?, Object?> map = raw;
    return EngineEvent(
      type: '${map['type']}',
      state: map['state'] == null ? null : '${map['state']}',
      message: map['message'] == null ? null : '${map['message']}',
      index: map['index'] is num ? (map['index'] as num).toInt() : null,
      total: map['total'] is num ? (map['total'] as num).toInt() : null,
      elapsedMs:
          map['elapsedMs'] is num ? (map['elapsedMs'] as num).toInt() : null,
      file: map['file'] == null ? null : '${map['file']}',
      done: map['done'] is num ? (map['done'] as num).toInt() : null,
      bytesTotal:
          map['total'] is num && map['done'] != null ? (map['total'] as num).toInt() : null,
    );
  }
}

/// One saved voice-clone profile.
class CloneProfileInfo {
  const CloneProfileInfo({
    required this.id,
    required this.name,
    required this.createdAt,
    this.reference,
  });

  final String id;
  final String name;
  final String createdAt;
  final String? reference;

  factory CloneProfileInfo.fromMap(Map<Object?, Object?> map) =>
      CloneProfileInfo(
        id: '${map['id'] ?? ''}',
        name: '${map['name'] ?? ''}',
        createdAt: '${map['createdAt'] ?? ''}',
        reference: (map['reference'] as String?)?.isEmpty ?? true
            ? null
            : map['reference'] as String?,
      );
}

/// Clone model/profile status.
class CloneStatus {
  const CloneStatus({
    required this.modelsReady,
    required this.profiles,
    required this.engineReady,
  });

  final bool modelsReady;
  final int profiles;
  final bool engineReady;

  factory CloneStatus.fromMap(Map<Object?, Object?> map) => CloneStatus(
        modelsReady: map['modelsReady'] == true,
        profiles: (map['profiles'] as num?)?.toInt() ?? 0,
        engineReady: map['engineReady'] == true,
      );
}

/// Result of rendering the same PCM to both WAV and MP3.
class RenderBothResult {
  const RenderBothResult({
    required this.wavPath,
    required this.mp3Path,
    required this.seconds,
    required this.wavBytes,
    required this.mp3Bytes,
  });

  final String wavPath;
  final String mp3Path;
  final double seconds;
  final int wavBytes;
  final int mp3Bytes;
}

/// Result of rendering a passage to a WAV file.
class RenderResult {
  const RenderResult({
    required this.path,
    required this.seconds,
    required this.bytes,
  });

  final String path;
  final double seconds;
  final int bytes;
}

/// Playback state of a rendered file, reported by the native file player.
class PlaybackState {
  const PlaybackState({
    required this.path,
    required this.positionMs,
    required this.durationMs,
    required this.playing,
    required this.finished,
  });

  final String? path;
  final int positionMs;
  final int durationMs;
  final bool playing;
  final bool finished;

  static PlaybackState fromMap(Map<Object?, Object?>? raw) {
    final Map<Object?, Object?> map = raw ?? const <Object?, Object?>{};
    return PlaybackState(
      path: map['path'] == null ? null : '${map['path']}',
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      playing: map['playing'] == true,
      finished: map['finished'] == true,
    );
  }
}

class NaraEngine {
  NaraEngine();

  static const MethodChannel _channel =
      MethodChannel('com.myanmar.tts/engine');
  static const EventChannel _events =
      EventChannel('com.myanmar.tts/engine_events');

  Stream<EngineEvent>? _eventStream;

  /// Events from the native engine: state changes and per-chunk progress.
  Stream<EngineEvent> get events => _eventStream ??= _events
      .receiveBroadcastStream()
      .map(EngineEvent.fromEvent)
      .where((EngineEvent? event) => event != null)
      .cast<EngineEvent>();

  Future<String> filesDir() async {
    final String? path = await _channel.invokeMethod<String>('filesDir');
    if (path == null) throw StateError('Native engine is not available');
    return path;
  }

  /// Load one voice pack (encoder, decoder, voice.json) into memory.
  Future<void> loadVoice(String directory) =>
      _channel.invokeMethod<void>('loadVoice', <String, Object?>{
        'directory': directory,
      });

  Future<bool> isVoiceLoaded() async =>
      await _channel.invokeMethod<bool>('isVoiceLoaded') ?? false;

  Future<void> speak(List<EncodedChunk> chunks, {required double speed}) =>
      _channel.invokeMethod<void>('speak', <String, Object?>{
        'chunks': chunks.map((EncodedChunk c) => c.toMap()).toList(),
        'speed': speed,
      });

  /// Play subtitle cues at their start times, inserting silence for gaps.
  Future<void> speakTimeline(List<TimelineCue> cues) =>
      _channel.invokeMethod<void>('speakTimeline', <String, Object?>{
        'cues': cues.map((TimelineCue c) => c.toMap()).toList(),
        'speed': 1.0,
      });

  Future<void> stop() => _channel.invokeMethod<void>('stop');

  /// Render a passage to a 16-bit mono WAV at the selected speed.
  Future<RenderResult> renderWav({
    required List<EncodedChunk> chunks,
    required String path,
    required double speed,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'renderWav',
      <String, Object?>{
        'chunks': chunks.map((EncodedChunk c) => c.toMap()).toList(),
        'path': path,
        'speed': speed,
      },
    );
    return RenderResult(
      path: '${raw?['path'] ?? path}',
      seconds: (raw?['seconds'] as num?)?.toDouble() ?? 0,
      bytes: (raw?['bytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Render a passage to a 64 kbps mono MP3 at the selected speed.
  Future<RenderResult> renderMp3({
    required List<EncodedChunk> chunks,
    required String path,
    required double speed,
    int bitrate = 128,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'renderMp3',
      <String, Object?>{
        'chunks': chunks.map((EncodedChunk c) => c.toMap()).toList(),
        'path': path,
        'speed': speed,
        'bitrate': bitrate,
      },
    );
    return RenderResult(
      path: '${raw?['path'] ?? path}',
      seconds: (raw?['seconds'] as num?)?.toDouble() ?? 0,
      bytes: (raw?['bytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Render the same original PCM to a lossless WAV and a 128 kbps MP3.
  Future<RenderBothResult> renderBoth({
    required List<EncodedChunk> chunks,
    required String wavPath,
    required String mp3Path,
    required double speed,
    int bitrate = 128,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'renderBoth',
      <String, Object?>{
        'chunks': chunks.map((EncodedChunk c) => c.toMap()).toList(),
        'wavPath': wavPath,
        'mp3Path': mp3Path,
        'speed': speed,
        'bitrate': bitrate,
      },
    );
    return RenderBothResult(
      wavPath: '${raw?['wavPath'] ?? wavPath}',
      mp3Path: '${raw?['mp3Path'] ?? mp3Path}',
      seconds: (raw?['seconds'] as num?)?.toDouble() ?? 0,
      wavBytes: (raw?['wavBytes'] as num?)?.toInt() ?? 0,
      mp3Bytes: (raw?['mp3Bytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Render subtitle cues to a lossless WAV and a 128 kbps MP3, inserting
  /// silence so each cue starts at its SRT time.
  Future<RenderBothResult> renderTimelineBoth({
    required List<TimelineCue> cues,
    required String wavPath,
    required String mp3Path,
    int bitrate = 128,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'renderTimelineBoth',
      <String, Object?>{
        'cues': cues.map((TimelineCue c) => c.toMap()).toList(),
        'wavPath': wavPath,
        'mp3Path': mp3Path,
        'bitrate': bitrate,
      },
    );
    return RenderBothResult(
      wavPath: '${raw?['wavPath'] ?? wavPath}',
      mp3Path: '${raw?['mp3Path'] ?? mp3Path}',
      seconds: (raw?['seconds'] as num?)?.toDouble() ?? 0,
      wavBytes: (raw?['wavBytes'] as num?)?.toInt() ?? 0,
      mp3Bytes: (raw?['mp3Bytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Mixes two 16-bit mono narration tracks into one WAV + MP3.
  Future<RenderBothResult> mixWavs({
    required String wavA,
    required String wavB,
    required String wavPath,
    required String mp3Path,
    int bitrate = 128,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'mixWavs',
      <String, Object?>{
        'wavA': wavA,
        'wavB': wavB,
        'wavPath': wavPath,
        'mp3Path': mp3Path,
        'bitrate': bitrate,
      },
    );
    return RenderBothResult(
      wavPath: '${raw?['wavPath'] ?? wavPath}',
      mp3Path: '${raw?['mp3Path'] ?? mp3Path}',
      seconds: (raw?['seconds'] as num?)?.toDouble() ?? 0,
      wavBytes: (raw?['wavBytes'] as num?)?.toInt() ?? 0,
      mp3Bytes: (raw?['mp3Bytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Render the selected video segments to an MP4 with burned subtitles,
  /// title/watermark and optional narration. Progress arrives as
  /// `recapProgress` engine events (index = 0..100).
  Future<RecapRenderResult> renderRecap({
    required String videoUri,
    required String outputPath,
    required List<RecapSegmentInput> segments,
    required int width,
    required int height,
    required String title,
    required String watermark,
    String? narrationPath,
    int narrationMs = 0,
    String? musicPath,
    double musicVolume = 0.35,
    bool muteOriginal = false,
    String? fontAsset,
    String subtitlePosition = 'bottom',
    String subtitleAlign = 'center',
    double subtitleSize = 0.052,
    int subtitleMaxLines = 2,
    double backgroundOpacity = 0.55,
    int textColor = 0xFFFFFFFF,
    int titleColor = 0xFFFFFFFF,
    double titleSize = 0.045,
    int backgroundColor = 0xFF000000,
    int outlineColor = 0xFF000000,
    int sourceWidth = 0,
    int sourceHeight = 0,
    bool sourceHasAudio = true,
    String subtitleAnimation = 'fade',
    double subtitleX = -1,
    double subtitleY = -1,
    double subtitleScale = 1,
    double titleX = -1,
    double titleY = -1,
    double titleScale = 1,
    double watermarkX = -1,
    double watermarkY = -1,
    double watermarkScale = 1,
    List<Map<String, Object?>> motionKeyframes =
        const <Map<String, Object?>>[],
    int motionDurationMs = 2000,
    double effectIntensity = 0.7,
    List<String> effects = const <String>[],
    List<Map<String, Object?>> overlays = const <Map<String, Object?>>[],
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'renderRecap',
      <String, Object?>{
        'videoUri': videoUri,
        'outputPath': outputPath,
        'segments': segments.map((RecapSegmentInput s) => s.toMap()).toList(),
        'width': width,
        'height': height,
        'title': title,
        'watermark': watermark,
        'narrationPath': narrationPath,
        'narrationMs': narrationMs,
        'musicPath': musicPath,
        'musicVolume': musicVolume,
        'muteOriginal': muteOriginal,
        'fontAsset': fontAsset,
        'subtitlePosition': subtitlePosition,
        'subtitleAlign': subtitleAlign,
        'subtitleSize': subtitleSize,
        'subtitleMaxLines': subtitleMaxLines,
        'backgroundOpacity': backgroundOpacity,
        'textColor': textColor,
        'titleColor': titleColor,
        'titleSize': titleSize,
        'backgroundColor': backgroundColor,
        'outlineColor': outlineColor,
        'sourceWidth': sourceWidth,
        'sourceHeight': sourceHeight,
        'sourceHasAudio': sourceHasAudio,
        'subtitleAnimation': subtitleAnimation,
        'subtitleX': subtitleX,
        'subtitleY': subtitleY,
        'subtitleScale': subtitleScale,
        'titleX': titleX,
        'titleY': titleY,
        'titleScale': titleScale,
        'watermarkX': watermarkX,
        'watermarkY': watermarkY,
        'watermarkScale': watermarkScale,
        'motionKeyframes': motionKeyframes,
        'motionDurationMs': motionDurationMs,
        'effectIntensity': effectIntensity,
        'effects': effects,
        'overlays': overlays,
      },
    );
    if (raw == null) throw StateError('Recap render returned no result');
    return RecapRenderResult(
      path: '${raw['path'] ?? outputPath}',
      durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
      width: (raw['width'] as num?)?.toInt() ?? width,
      height: (raw['height'] as num?)?.toInt() ?? height,
      mode: '${raw['mode'] ?? 'transcode'}',
    );
  }

  /// Cut and join the selected ranges without re-encoding (NDK media muxer).
  /// The result keeps the source resolution, audio and codecs; burned
  /// subtitles, title, watermark and narration are not applied.
  Future<RecapRenderResult> streamCopyRecap({
    required String videoUri,
    required String outputPath,
    required List<RecapSegmentInput> segments,
    int sourceWidth = 0,
    int sourceHeight = 0,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'streamCopyRecap',
      <String, Object?>{
        'videoUri': videoUri,
        'outputPath': outputPath,
        'segments': segments.map((RecapSegmentInput s) => s.toMap()).toList(),
      },
    );
    if (raw == null) throw StateError('Stream copy returned no result');
    return RecapRenderResult(
      path: '${raw['path'] ?? outputPath}',
      durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
      width: (raw['width'] as num?)?.toInt() ?? sourceWidth,
      height: (raw['height'] as num?)?.toInt() ?? sourceHeight,
      mode: '${raw['mode'] ?? 'copy'}',
    );
  }

  Future<void> cancelRecap() => _channel.invokeMethod<void>('cancelRecap');

  /// Whether the Nara ASR (offline Burmese speech-to-text) model is installed.
  /// Auto Scene model availability (TransNetV2, MobileNetV3, Silero VAD).
  Future<Map<String, bool>> sceneModelsStatus() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('sceneModelsStatus');
    return <String, bool>{
      for (final String key in <String>['transnet', 'mobilenet', 'vad'])
        key: raw?[key] == true,
    };
  }

  Future<Map<String, bool>> downloadSceneModels() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('downloadSceneModels');
    return <String, bool>{
      for (final String key in <String>['transnet', 'mobilenet', 'vad'])
        key: raw?[key] == true,
    };
  }

  Future<AsrStatus> asrStatus() async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>('asrStatus');
    return AsrStatus.fromMap(raw ?? const <Object?, Object?>{});
  }

  Future<AsrStatus> translateStatus() async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>('translateStatus');
    return AsrStatus(ready: raw?['ready'] == true);
  }

  Future<AsrStatus> downloadTranslateModels() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('downloadTranslateModels');
    return AsrStatus(ready: raw?['ready'] == true);
  }

  Future<AsrStatus> downloadAsrModels() async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>('downloadAsrModels');
    return AsrStatus.fromMap(raw ?? const <Object?, Object?>{});
  }

  /// Transcribe the video's audio track on-device (Burmese ASR).
  Future<List<EmbeddedSubtitle>> transcribeVideo(
    String videoUri, {
    String engine = 'ondevice',
  }) async {
    final List<Object?>? raw = await _channel.invokeListMethod<Object?>(
      'transcribeVideo',
      <String, Object?>{'videoUri': videoUri, 'engine': engine},
    );
    return (raw ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(EmbeddedSubtitle.fromMap)
        .toList(growable: false);
  }

  /// Split the video into scenes and write thumbnails to [thumbDir].
  Future<List<RecapScene>> detectScenes(
    String videoUri,
    String thumbDir, {
    double threshold = 0.32,
    int maxScenes = 24,
  }) async {
    final List<Object?>? raw = await _channel.invokeListMethod<Object?>(
      'detectScenes',
      <String, Object?>{
        'videoUri': videoUri,
        'thumbDir': thumbDir,
        'threshold': threshold,
        'maxScenes': maxScenes,
      },
    );
    return (raw ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(RecapScene.fromMap)
        .toList(growable: false);
  }

  /// Copy the encoded audio track into an M4A without decoding it.
  Future<Map<Object?, Object?>> extractAudioStream(
    String videoUri,
    String outputPath,
  ) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'extractAudioStream',
      <String, Object?>{'videoUri': videoUri, 'outputPath': outputPath},
    );
    return raw ?? const <Object?, Object?>{};
  }

  /// Decode the video's audio track to a 16 kHz mono WAV file.
  Future<String> extractAudio(String videoUri, String outputPath) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'extractAudio',
      <String, Object?>{'videoUri': videoUri, 'outputPath': outputPath},
    );
    return '${raw?['path'] ?? outputPath}';
  }

  /// Start playing a rendered WAV/MP3 file from the beginning.
  Future<PlaybackState> playFile(String path) async => PlaybackState.fromMap(
        await _channel.invokeMethod<Map<Object?, Object?>>(
          'playFile',
          <String, Object?>{'path': path},
        ),
      );

  Future<PlaybackState> pauseFile() async => PlaybackState.fromMap(
        await _channel.invokeMethod<Map<Object?, Object?>>('pauseFile'),
      );

  Future<PlaybackState> resumeFile() async => PlaybackState.fromMap(
        await _channel.invokeMethod<Map<Object?, Object?>>('resumeFile'),
      );

  Future<PlaybackState> seekFile(int positionMs) async => PlaybackState.fromMap(
        await _channel.invokeMethod<Map<Object?, Object?>>(
          'seekFile',
          <String, Object?>{'positionMs': positionMs},
        ),
      );

  Future<void> stopFile() => _channel.invokeMethod<void>('stopFile');

  Future<PlaybackState> playerState() async => PlaybackState.fromMap(
        await _channel.invokeMethod<Map<Object?, Object?>>('playerState'),
      );

  Future<void> shareFile(String path) =>
      _channel.invokeMethod<void>('share', <String, Object?>{'path': path});

  Future<void> playVideo(String path) =>
      _channel.invokeMethod<void>('playVideo', <String, Object?>{'path': path});

  Future<VideoInfo> videoInfo(String uri) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'videoInfo',
      <String, Object?>{'uri': uri},
    );
    return VideoInfo.fromMap(raw ?? const <Object?, Object?>{});
  }

  /// Read the first embedded subtitle track (SRT/ASS/VTT/tx3g) from a video.
  Future<List<EmbeddedSubtitle>> extractSubtitles(String uri) async {
    final List<Object?>? raw = await _channel.invokeListMethod<Object?>(
      'extractSubtitles',
      <String, Object?>{'uri': uri},
    );
    return (raw ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(EmbeddedSubtitle.fromMap)
        .toList(growable: false);
  }

  /// Copy a rendered file into Downloads/Myanmar TTS App and return its
  /// user-visible path.
  Future<String> saveToDownloads({
    required String path,
    required String displayName,
    required String mimeType,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'saveToDownloads',
      <String, Object?>{
        'path': path,
        'displayName': displayName,
        'mimeType': mimeType,
      },
    );
    final String? publicPath = raw?['path'] as String?;
    if (publicPath == null || publicPath.isEmpty) {
      throw StateError('Could not save the file to Downloads');
    }
    return publicPath;
  }

  Future<String> sha256File(String path) async =>
      await _channel.invokeMethod<String>('sha256', <String, Object?>{
        'path': path,
      }) ??
      '';

  Future<void> deleteDirectory(String path) =>
      _channel.invokeMethod<void>('deleteDirectory', <String, Object?>{
        'path': path,
      });

  Future<int> directoryBytes(String path) async =>
      await _channel.invokeMethod<int>('directoryBytes', <String, Object?>{
        'path': path,
      }) ??
      0;

  Future<bool> cloneModelsReady() async =>
      await _channel.invokeMethod<bool>('cloneModelsReady') ?? false;

  Future<CloneStatus> cloneStatus() async => CloneStatus.fromMap(
        await _channel.invokeMethod<Map<Object?, Object?>>('cloneStatus') ??
            const <Object?, Object?>{},
      );

  Future<void> downloadCloneModels() =>
      _channel.invokeMethod<void>('downloadCloneModels');

  Future<List<CloneProfileInfo>> cloneProfiles() async {
    final List<Object?> raw =
        await _channel.invokeListMethod<Object?>('cloneProfiles') ?? const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(CloneProfileInfo.fromMap)
        .toList(growable: false);
  }

  Future<void> deleteClone(String id) =>
      _channel.invokeMethod<void>('deleteClone', <String, Object?>{'id': id});

  Future<CloneProfileInfo> enrollClone({
    required String path,
    required String name,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'enrollClone',
      <String, Object?>{'path': path, 'name': name},
    );
    if (raw == null) throw StateError('Enrollment returned no profile');
    return CloneProfileInfo.fromMap(raw);
  }

  Future<List<double>> enrollTone(String path) async {
    final List<Object?> raw =
        await _channel.invokeListMethod<Object?>(
          'enrollTone',
          <String, Object?>{'path': path},
        ) ??
        const [];
    return raw.map((Object? e) => (e as num).toDouble()).toList(growable: false);
  }

  Future<RenderResult> renderCloneWav({
    required List<EncodedChunk> chunks,
    required List<double> srcTone,
    required List<double> destTone,
    required String path,
    required double speed,
  }) async {
    final Map<Object?, Object?>? raw =
        await _channel.invokeMethod<Map<Object?, Object?>>(
      'renderCloneWav',
      <String, Object?>{
        'chunks': chunks.map((EncodedChunk c) => c.toMap()).toList(),
        'srcTone': srcTone,
        'destTone': destTone,
        'path': path,
        'speed': speed,
      },
    );
    return RenderResult(
      path: '${raw?['path'] ?? path}',
      seconds: (raw?['seconds'] as num?)?.toDouble() ?? 0,
      bytes: (raw?['bytes'] as num?)?.toInt() ?? 0,
    );
  }
}
