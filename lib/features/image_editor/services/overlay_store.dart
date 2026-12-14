/// Persistence for the image editor: the uploaded library and the overlay set.
library;

import 'dart:convert';
import 'dart:io';

import 'package:nara_tts/core/platform/nara_method_channel.dart';
import 'package:nara_tts/features/image_editor/models/overlay_item.dart';

class OverlayStore {
  OverlayStore({NaraEngine? engine}) : _engine = engine ?? NaraEngine();

  final NaraEngine _engine;
  Directory? _folder;

  Future<Directory> _dir() async {
    final Directory cached = _folder ?? Directory('${await _engine.filesDir()}/overlay_editor');
    await cached.create(recursive: true);
    _folder = cached;
    return cached;
  }

  Future<File> _file(String name) async => File('${(await _dir()).path}/$name');

  Future<List<OverlayAsset>> loadLibrary() async {
    final File file = await _file('library.json');
    if (!await file.exists()) return const <OverlayAsset>[];
    try {
      final Object? raw = jsonDecode(await file.readAsString());
      if (raw is! List) return const <OverlayAsset>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(OverlayAsset.fromMap)
          .where((OverlayAsset asset) =>
              asset.path.isNotEmpty && File(asset.path).existsSync())
          .toList(growable: false);
    } catch (_) {
      return const <OverlayAsset>[];
    }
  }

  Future<void> saveLibrary(List<OverlayAsset> assets) async {
    final File file = await _file('library.json');
    await file.writeAsString(
      jsonEncode(assets.map((OverlayAsset asset) => asset.toMap()).toList()),
    );
  }

  Future<List<OverlayItem>> loadOverlays() async {
    final File file = await _file('overlays.json');
    if (!await file.exists()) return const <OverlayItem>[];
    try {
      final Object? raw = jsonDecode(await file.readAsString());
      if (raw is! List) return const <OverlayItem>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(OverlayItem.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const <OverlayItem>[];
    }
  }

  Future<void> saveOverlays(List<OverlayItem> overlays) async {
    final File file = await _file('overlays.json');
    await file.writeAsString(
      jsonEncode(overlays.map((OverlayItem item) => item.toMap()).toList()),
    );
  }

  /// Removes an uploaded file and drops it from the library.
  Future<void> deleteAsset(OverlayAsset asset) async {
    try {
      final File file = File(asset.path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // The entry still disappears from the library.
    }
  }
}
