/// Registration state for the activation gate.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:nara_tts/core/platform/platform_bridge.dart';
import 'package:nara_tts/features/auth/services/activation_api.dart';

enum ActivationStage {
  /// Reading the stored license on start-up.
  checking,

  /// No license: the user must register and enter an admin code.
  inactive,

  /// Registered; waiting for the 6-digit code from the admin.
  awaitingCode,

  /// License present, the app is usable.
  active,
}

class ActivationController extends ChangeNotifier {
  ActivationController({ActivationApi? api, PlatformBridge? bridge})
      : _api = api ?? ActivationApi(),
        _bridge = bridge ?? const PlatformBridge();

  static const String adminUrl = 'https://www.tiktok.com/@amkyaw.dev.1';

  final ActivationApi _api;
  final PlatformBridge _bridge;

  ActivationStage _stage = ActivationStage.checking;
  bool _busy = false;
  String? _error;
  String? _notice;
  String _email = '';
  String _deviceId = 'unknown';
  int? _userId;

  ActivationStage get stage => _stage;
  bool get busy => _busy;
  String? get error => _error;
  String? get notice => _notice;
  String get email => _email;
  int? get userId => _userId;

  Future<void> restore() async {
    _deviceId = await _bridge.deviceId();
    final StoredLicense? stored = await _bridge.license();
    if (stored != null) {
      _email = stored.email;
      _stage = ActivationStage.active;
      unawaited(_checkRevoked(stored));
    } else {
      _stage = ActivationStage.inactive;
    }
    notifyListeners();
  }

  /// Best-effort server check. Offline launches keep the local license.
  Future<void> _checkRevoked(StoredLicense stored) async {
    final ApiResult result = await _api.status(
      email: stored.email,
      license: stored.license,
    );
    if (!result.ok) return;
    if (result.status == 'blocked' ||
        result.status == 'rejected' ||
        result.status == 'revoked') {
      await _bridge.clearLicense();
      _stage = ActivationStage.inactive;
      _error = result.message ?? 'ဤအကောင့်ကို Admin က ပိတ်ထားပါသည်။';
      notifyListeners();
    }
  }

  void consumeNotice() {
    _notice = null;
    _error = null;
  }

  void backToForm() {
    if (_busy) return;
    _stage = ActivationStage.inactive;
    _error = null;
    _notice = null;
    _userId = null;
    notifyListeners();
  }

  Future<void> register(String email) async {
    if (_busy) return;
    final String trimmed = email.trim();
    if (!_looksLikeEmail(trimmed)) {
      _error = 'အီးမေးလ် လိပ်စာ မှန်ကန်စွာ ထည့်ပါ။';
      notifyListeners();
      return;
    }
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();

    final ApiResult result = await _api.register(
      email: trimmed,
      deviceId: _deviceId,
    );
    _busy = false;
    _email = trimmed;
    if (result.ok) {
      _userId = result.userId;
      _stage = ActivationStage.awaitingCode;
      _notice = result.message ??
          'မှတ်ပုံတင်မှု ရောက်ပါပြီ။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။';
    } else if (result.status == 'pending' || result.status == 'approved') {
      _userId = result.userId;
      _stage = ActivationStage.awaitingCode;
      _notice = 'ဤအီးမေးလ်ဖြင့် မှတ်ပုံတင်ထားပြီးဖြစ်ပါသည်။ Code ထည့်ပါ။';
    } else {
      _error = result.message ?? 'မှတ်ပုံတင်မှု မအောင်မြင်ပါ။ ပြန်ကြိုးစားပါ။';
    }
    notifyListeners();
  }

  Future<void> verify(String code) async {
    if (_busy) return;
    final String trimmed = code.trim();
    if (trimmed.length != 6 || int.tryParse(trimmed) == null) {
      _error = 'Code သည် ဂဏန်း ၆ လုံး ဖြစ်ရမည်။';
      notifyListeners();
      return;
    }
    if (_userId == null) {
      _error = 'User ID မတွေ့ပါ။ အီးမေးလ်ကို ပြန်မှတ်ပုံတင်ပြီး ထပ်ကြိုးစားပါ။';
      notifyListeners();
      return;
    }
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();

    final ApiResult result = await _api.verify(
      email: _email,
      userId: _userId!,
      code: trimmed,
      deviceId: _deviceId,
    );
    _busy = false;
    if (result.ok && result.license != null) {
      await _bridge.saveLicense(
        license: result.license!,
        email: result.email ?? _email,
      );
      _userId = result.userId ?? _userId;
      _stage = ActivationStage.active;
      _notice = result.message ?? 'အတည်ပြုပြီးပါပြီ။';
    } else {
      _error = result.message ?? 'Code မှားနေပါသည်။';
    }
    notifyListeners();
  }

  Future<bool> connectAdmin() => _bridge.openUrl(adminUrl);

  Future<void> signOut() async {
    await _bridge.clearLicense();
    _stage = ActivationStage.inactive;
    _error = null;
    _notice = null;
    _userId = null;
    notifyListeners();
  }

  bool _looksLikeEmail(String value) {
    return RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$')
        .hasMatch(value);
  }
}
