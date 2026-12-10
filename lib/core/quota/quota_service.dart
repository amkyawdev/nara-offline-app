/// Persistent free-usage counters for the three offline features.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:nara_tts/core/platform/platform_bridge.dart';

enum QuotaFeature { tts, clone, recap, subtitleExtract }

extension QuotaFeatureInfo on QuotaFeature {
  String get storageKey => name;

  int get freeLimit => switch (this) {
        QuotaFeature.tts => 10,
        QuotaFeature.clone => 10,
        QuotaFeature.recap => 5,
        QuotaFeature.subtitleExtract => 5,
      };

  int get paidLimit => switch (this) {
        QuotaFeature.tts => 10,
        QuotaFeature.clone => 10,
        QuotaFeature.recap => 15,
        QuotaFeature.subtitleExtract => 5,
      };
}

class QuotaResult {
  const QuotaResult({
    required this.allowed,
    required this.consumed,
    required this.remaining,
  });

  final bool allowed;
  final bool consumed;
  final int remaining;
}

class QuotaExceededException implements Exception {
  const QuotaExceededException();
}

class QuotaService extends ChangeNotifier {
  QuotaService({
    required this.identity,
    required this.license,
    this.premium = false,
    this.unlimited = false,
    PlatformBridge? bridge,
  }) : _bridge = bridge ?? const PlatformBridge();

  final String identity;
  final String? license;
  bool premium;
  bool unlimited = false;
  final PlatformBridge _bridge;

  final Map<QuotaFeature, int> _used = <QuotaFeature, int>{
    QuotaFeature.tts: 0,
    QuotaFeature.clone: 0,
    QuotaFeature.recap: 0,
    QuotaFeature.subtitleExtract: 0,
  };
  final Map<QuotaFeature, String?> _lastKey = <QuotaFeature, String?>{};
  String? _dateKey;

  bool _loaded = false;

  bool get loaded => _loaded;

  int limit(QuotaFeature feature) => unlimited
      ? 1000000
      : (premium ? feature.paidLimit : feature.freeLimit);

  String get _todayKey {
    final DateTime now = DateTime.now().toUtc().add(
          const Duration(hours: 6, minutes: 30),
        );
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  int used(QuotaFeature feature) => _used[feature] ?? 0;

  int remaining(QuotaFeature feature) =>
      (limit(feature) - used(feature)).clamp(0, limit(feature));

  bool canUse(QuotaFeature feature) => remaining(feature) > 0;

  Future<void> load() async {
    final String? raw = await _bridge.quotaGet(identity);
    if (raw != null && raw.isNotEmpty) {
      try {
        final Map<String, dynamic> data =
            jsonDecode(raw) as Map<String, dynamic>;
        final String? storedLicense = data['license'] as String?;
        final String? storedDate = data['date'] as String?;
        _dateKey = _todayKey;
        if (storedDate != _todayKey) {
          _used.updateAll((_, __) => 0);
          _lastKey.clear();
        } else if (license != null && storedLicense != null && storedLicense != license) {
          // A fresh admin approval code issues a new license and resets the
          // free allowance for this account.
          _used.updateAll((_, __) => 0);
          _lastKey.clear();
        } else {
          for (final QuotaFeature feature in QuotaFeature.values) {
            _used[feature] =
                (data[feature.storageKey] as num?)?.toInt() ?? 0;
            _lastKey[feature] = data['last_${feature.storageKey}'] as String?;
          }
        }
      } on Object {
        // Corrupt counters: start fresh instead of blocking the user.
      }
    }
    _loaded = true;
    notifyListeners();
  }

  /// Consumes one free use. [dedupeKey] prevents the same text/video from
  /// consuming the allowance twice.
  Future<QuotaResult> consume(
    QuotaFeature feature, {
    String? dedupeKey,
  }) async {
    if (!_loaded) await load();
    if (unlimited) {
      return QuotaResult(
        allowed: true,
        consumed: false,
        remaining: limit(feature),
      );
    }
    if (_dateKey != _todayKey) {
      _used.updateAll((_, __) => 0);
      _lastKey.clear();
      _dateKey = _todayKey;
      await _persist();
    }
    if (dedupeKey != null && _lastKey[feature] == dedupeKey) {
      return QuotaResult(
        allowed: true,
        consumed: false,
        remaining: remaining(feature),
      );
    }
    if (!canUse(feature)) {
      return QuotaResult(
        allowed: false,
        consumed: false,
        remaining: 0,
      );
    }
    _used[feature] = used(feature) + 1;
    _lastKey[feature] = dedupeKey;
    await _persist();
    notifyListeners();
    return QuotaResult(
      allowed: true,
      consumed: true,
      remaining: remaining(feature),
    );
  }

  /// Return one use after a failed operation (for example, a video with no
  /// embedded subtitle track).
  Future<void> refund(QuotaFeature feature) async {
    _used[feature] = (used(feature) - 1).clamp(0, 1 << 30);
    _lastKey[feature] = null;
    await _persist();
    notifyListeners();
  }

  Future<void> reset() async {
    _used.updateAll((_, __) => 0);
    _lastKey.clear();
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final Map<String, dynamic> data = <String, dynamic>{
      'license': license,
      'date': _todayKey,
      for (final QuotaFeature feature in QuotaFeature.values)
        feature.storageKey: used(feature),
      for (final QuotaFeature feature in QuotaFeature.values)
        'last_${feature.storageKey}': _lastKey[feature],
    };
    await _bridge.quotaSet(identity, jsonEncode(data));
  }
}
