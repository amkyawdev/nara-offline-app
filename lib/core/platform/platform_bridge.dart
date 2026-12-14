/// Host bridge for the activation gate: device id, stored license, and opening
/// the admin contact link.
library;

import 'package:flutter/services.dart';

class StoredLicense {
  const StoredLicense({
    required this.license,
    required this.email,
    required this.approved,
    this.expiryDate,
    this.trialExpires,
    this.paymentStatus,
    this.isAdmin = false,
  });

  final String license;
  final String email;
  final bool approved;
  final int? expiryDate;
  final int? trialExpires;
  final String? paymentStatus;
  final bool isAdmin;
}

class PickedTextFile {
  const PickedTextFile({required this.name, required this.content});

  final String name;
  final String content;
}

class PickedWavFile {
  const PickedWavFile({
    required this.path,
    required this.name,
    required this.size,
  });

  final String path;
  final String name;
  final int size;
}

class PickedVideoFile {
  const PickedVideoFile({
    required this.name,
    required this.size,
    this.uri,
    this.path,
  });

  final String name;
  final int size;

  /// `content://` or `file://` URI the renderer can open.
  final String? uri;

  /// Local copy of the picked video (preferred for playback/rendering).
  final String? path;
}

class PickedImage {
  const PickedImage({
    required this.name,
    required this.path,
    required this.size,
  });

  final String name;
  final String path;
  final int size;
}

class PickImagesResult {
  const PickImagesResult({required this.images, required this.status});

  final List<PickedImage> images;
  final String status;
}

class PlatformBridge {
  const PlatformBridge();

  static const MethodChannel _channel = MethodChannel('com.myanmar.tts/app');

  Future<String> deviceId() async {
    try {
      return await _channel.invokeMethod<String>('deviceId') ?? 'unknown';
    } on PlatformException {
      return 'unknown';
    } on MissingPluginException {
      return 'unknown';
    }
  }

  Future<StoredLicense?> license() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('licenseGet');
      final String? token = raw?['license'] as String?;
      if (token == null || token.isEmpty) return null;
      return StoredLicense(
        license: token,
        email: (raw?['email'] as String?) ?? '',
        approved: raw?['approved'] == true,
        expiryDate: (raw?['expiryDate'] as num?)?.toInt(),
        trialExpires: (raw?['trialExpires'] as num?)?.toInt(),
        paymentStatus: raw?['paymentStatus'] as String?,
        isAdmin: raw?['admin'] == true,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> saveLicense({
    required String license,
    required String email,
    int? expiryDate,
    int? trialExpires,
    String? paymentStatus,
    bool isAdmin = false,
  }) async {
    await _channel.invokeMethod<bool>('licenseSet', <String, Object?>{
      'license': license,
      'email': email,
      if (expiryDate != null) 'expiryDate': expiryDate,
      if (trialExpires != null) 'trialExpires': trialExpires,
      if (paymentStatus != null) 'paymentStatus': paymentStatus,
      'admin': isAdmin,
    });
  }

  Future<void> clearLicense() async {
    await _channel.invokeMethod<bool>('licenseClear');
  }

  Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', <String, Object?>{
            'url': url,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<Map<String, String>> settings() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('settingsGet');
      if (raw == null) return <String, String>{};
      return raw.map(
        (Object? key, Object? value) =>
            MapEntry<String, String>('$key', '$value'),
      );
    } on PlatformException {
      return <String, String>{};
    } on MissingPluginException {
      return <String, String>{};
    }
  }

  Future<void> saveSettings(Map<String, String> values) async {
    try {
      await _channel.invokeMethod<bool>('settingsSet', values);
    } on PlatformException {
      // Settings stay in memory when the host cannot persist them.
    } on MissingPluginException {
      // Same fallback for tests and desktop builds.
    }
  }

  Future<bool> storagePermissionGranted() async {
    try {
      return await _channel.invokeMethod<bool>('storagePermissionStatus') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestStoragePermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestStoragePermission') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> openAppSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String?> selectedVoiceId() async {
    try {
      return await _channel.invokeMethod<String>('voiceGet');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> saveSelectedVoiceId(String voiceId) async {
    try {
      await _channel.invokeMethod<bool>('voiceSet', <String, Object?>{
        'voiceId': voiceId,
      });
    } on PlatformException {
      // The selection stays in memory when the host cannot persist it.
    } on MissingPluginException {
      // Same fallback for tests and desktop builds.
    }
  }

  Future<PickedTextFile?> pickTextFile() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickTextFile');
      if (raw == null) return null;
      return PickedTextFile(
        name: '${raw['name'] ?? 'import.txt'}',
        content: '${raw['content'] ?? ''}',
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<PickedWavFile?> pickWavFile() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickWavFile');
      if (raw == null) return null;
      final String? path = raw['path'] as String?;
      if (path == null || path.isEmpty) return null;
      return PickedWavFile(
        path: path,
        name: '${raw['name'] ?? 'reference.wav'}',
        size: (raw['size'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<PickedVideoFile?> pickVideoFile() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickVideoFile');
      if (raw == null) return null;
      return PickedVideoFile(
        name: '${raw['name'] ?? 'video'}',
        size: (raw['size'] as num?)?.toInt() ?? 0,
        uri: raw['uri'] as String?,
        path: raw['path'] as String?,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<PickedVideoFile?> pickAudioFile() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickAudioFile');
      if (raw == null) return null;
      return PickedVideoFile(
        name: '${raw['name'] ?? 'audio'}',
        size: (raw['size'] as num?)?.toInt() ?? 0,
        uri: raw['uri'] as String?,
        path: raw['path'] as String?,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Opens the system picker for PNG/JPG/WEBP.
  ///
  /// The status explains an empty result: `ok`, `canceled`, `busy`,
  /// `copy_failed`, `no_picker`, `timeout` or `error:<message>`.
  Future<PickImagesResult> pickImages() async {
    try {
      final Map<Object?, Object?>? raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickImages');
      if (raw == null) {
        return const PickImagesResult(images: <PickedImage>[], status: 'null');
      }
      final List<Object?> list =
          (raw['images'] as List<Object?>?) ?? const <Object?>[];
      final List<PickedImage> images = list
          .whereType<Map<Object?, Object?>>()
          .map((Map<Object?, Object?> map) => PickedImage(
                name: '${map['name'] ?? 'image'}',
                path: '${map['path'] ?? ''}',
                size: (map['size'] as num?)?.toInt() ?? 0,
              ))
          .where((PickedImage image) => image.path.isNotEmpty)
          .toList(growable: false);
      return PickImagesResult(
        images: images,
        status: '${raw['status'] ?? (images.isEmpty ? 'empty' : 'ok')}',
      );
    } on PlatformException catch (error) {
      return PickImagesResult(
        images: const <PickedImage>[],
        status: 'error:${error.message ?? error.code}',
      );
    } on MissingPluginException {
      return const PickImagesResult(
        images: <PickedImage>[],
        status: 'missing_plugin',
      );
    }
  }

  Future<String?> quotaGet(String identity) async {
    try {
      return await _channel.invokeMethod<String>('quotaGet', <String, Object?>{
        'identity': identity,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> quotaSet(String identity, String json) async {
    try {
      await _channel.invokeMethod<bool>('quotaSet', <String, Object?>{
        'identity': identity,
        'json': json,
      });
    } on PlatformException {
      // Quota stays in memory when the host cannot persist it.
    } on MissingPluginException {
      // Same fallback for tests and desktop builds.
    }
  }

  Future<void> quotaClear(String identity) async {
    try {
      await _channel.invokeMethod<bool>('quotaClear', <String, Object?>{
        'identity': identity,
      });
    } on PlatformException {
      // Ignore.
    } on MissingPluginException {
      // Ignore.
    }
  }
}
