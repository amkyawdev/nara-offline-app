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
  static const String botUrl = 'https://t.me/TTS_App_Accepbot';

  final ActivationApi _api;
  final PlatformBridge _bridge;

  ActivationStage _stage = ActivationStage.checking;
  bool _busy = false;
  String? _error;
  String? _notice;
  String _email = '';
  String _deviceId = 'unknown';
  String? _license;
  int? _userId;
  String? _plan;
  int? _expiryDate;
  int? _daysLeft;
  String? _subscriptionStatus;
  String? _paymentStatus;
  String? _expiryWarning;
  bool _deviceLocked = false;
  Timer? _expiryTimer;
  int? _trialExpires;
  bool _trialExpired = false;
  int? _amount;
  String? _paymentToken;
  bool _isAdmin = false;

  ActivationStage get stage => _stage;
  bool get busy => _busy;
  String? get error => _error;
  String? get notice => _notice;
  String get email => _email;
  String? get license => _license;
  int? get userId => _userId;
  String? get plan => _plan;
  int? get expiryDate => _expiryDate;
  int? get daysLeft => _daysLeft;
  String? get subscriptionStatus => _subscriptionStatus;
  String? get paymentStatus => _paymentStatus;

  bool get deviceLocked => _deviceLocked;
  int? get trialExpires => _trialExpires;
  bool get trialExpired => _trialExpired;
  int? get amount => _amount;
  String? get paymentToken => _paymentToken;
  bool get isAdmin => _isAdmin;

  bool get isPaymentApproved => _paymentStatus == 'approved';

  /// True when the free trial or paid subscription has ended and the user
  /// must pay before using the app again.
  bool get paymentLocked {
    if (_isAdmin) return false;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (_subscriptionStatus == 'expired') return true;
    if (_expiryDate != null && _expiryDate! <= now) return true;
    if (_trialExpired) return true;
    final int? trial = _trialExpires;
    return _paymentStatus != 'approved' &&
        trial != null &&
        trial <= now;
  }

  int? get trialDaysLeft {
    final int? value = _trialExpires;
    if (value == null) return null;
    return ((value - DateTime.now().millisecondsSinceEpoch) /
            Duration.millisecondsPerDay)
        .ceil()
        .clamp(0, 9999);
  }

  String get planLabel => switch (_plan) {
        '1m' => '၁ လ (ရက် ၃၀)',
        '6m' => '၆ လ (ရက် ၁၈၀)',
        '12m' => '၁၂ လ (ရက် ၃၆၅)',
        _ => '—',
      };

  String get expiryLabel {
    final int? value = _expiryDate;
    if (value == null) return '—';
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(value);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  String? consumeExpiryWarning() {
    final String? warning = _expiryWarning;
    _expiryWarning = null;
    return warning;
  }

  Future<void> restore() async {
    _deviceId = await _bridge.deviceId();
    final StoredLicense? stored = await _bridge.license();
    if (stored != null &&
        stored.approved &&
        stored.license.trim().isNotEmpty &&
        stored.email.trim().isNotEmpty) {
      if (stored.isAdmin) {
        _email = stored.email;
        _license = stored.license;
        _isAdmin = true;
        _paymentStatus = 'approved';
        _trialExpired = false;
        _stage = ActivationStage.active;
        _deviceLocked = false;
        unawaited(_checkRevoked(stored));
        notifyListeners();
        return;
      }
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int? storedExpiry = stored.expiryDate;
      final int? storedTrial = stored.trialExpires;
      final bool paid = stored.paymentStatus == 'approved';
      if (!paid && storedTrial != null && storedTrial <= now) {
        _email = stored.email;
        _license = stored.license;
        _trialExpires = storedTrial;
        _paymentStatus = stored.paymentStatus;
        _trialExpired = true;
        _stage = ActivationStage.inactive;
        _error = '၁ လ အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ။ '
            'ဆက်လက်အသုံးပြုရန် Payment လုပ်ပါ။';
        unawaited(_checkRevoked(stored));
        notifyListeners();
        return;
      }
      if (storedExpiry != null && storedExpiry <= now) {
        _email = stored.email;
        _license = stored.license;
        _expiryDate = storedExpiry;
        _paymentStatus = stored.paymentStatus;
        _stage = ActivationStage.inactive;
        _error = 'သက်တမ်း ကုန်ဆုံးပါပြီ။ Admin ကို ဆက်သွယ်ပြီး သက်တမ်း တိုးပါ။';
        unawaited(_checkRevoked(stored));
        notifyListeners();
        return;
      }
      _email = stored.email;
      _license = stored.license;
      _trialExpires = storedTrial;
      _paymentStatus = stored.paymentStatus;
      _expiryDate = storedExpiry;
      _daysLeft = storedExpiry == null
          ? null
          : ((storedExpiry - DateTime.now().millisecondsSinceEpoch) /
                  Duration.millisecondsPerDay)
              .ceil()
              .clamp(0, 9999);
      _stage = ActivationStage.active;
      _deviceLocked = false;
      _scheduleExpiryCheck();
      unawaited(_checkRevoked(stored));
    } else {
      await _bridge.clearLicense();
      _license = null;
      _stage = ActivationStage.inactive;
      unawaited(_checkDeviceLock());
    }
    notifyListeners();
  }

  /// Background check so an offline launch is never blocked by the network.
  Future<void> _checkDeviceLock() async {
    final ApiResult device = await _api.deviceStatus(deviceId: _deviceId);
    if (!device.ok) return;
    if (device.status == 'used' ||
        device.status == 'locked' ||
        device.status == 'approved' ||
        device.status == 'pending') {
      _deviceLocked = device.status == 'used' || device.status == 'locked';
      _error = device.message ??
          'ဤစက်တွင် အသုံးပြုပြီးဖြစ်သည်။ Admin ကို ဆက်သွယ်ပါ။';
      notifyListeners();
    }
  }

  /// Best-effort server check. Offline launches keep the local license, but
  /// the locally stored expiry date is still enforced above.
  Future<void> _checkRevoked(StoredLicense stored) async {
    final ApiResult result = await _api.status(
      email: stored.email,
      license: stored.license,
    );
    if (!result.ok) return;
    if (result.expired) {
      _stage = ActivationStage.inactive;
      _trialExpired = result.trialExpired;
      _error = result.trialExpired
          ? '၁ လ အခမဲ့ အသုံးပြုခွင့် ကုန်ဆုံးပါပြီ။ Payment လုပ်ပါ။'
          : 'သက်တမ်း ကုန်ဆုံးပါပြီ။ Admin ကို ဆက်သွယ်ပြီး သက်တမ်း တိုးပါ။';
      notifyListeners();
      return;
    }
    if (result.status == 'blocked' ||
        result.status == 'rejected' ||
        result.status == 'revoked' ||
        result.status == 'pending' ||
        result.status == 'locked' ||
        result.status == 'unknown') {
      await _bridge.clearLicense();
      _license = null;
      _stage = ActivationStage.inactive;
      _error = result.message ?? 'Admin အတည်ပြုချက် မရှိသေးပါ။ Code ကို Admin ထံမှ ရယူပါ။';
      notifyListeners();
      return;
    }
    _plan = result.plan;
    _expiryDate = result.expiryDate ?? _expiryDate;
    _daysLeft = result.daysLeft ?? _daysLeft;
    _subscriptionStatus = result.subscriptionStatus;
    _paymentStatus = result.paymentStatus;
    _isAdmin = result.admin;
    if (result.admin || result.paymentStatus == 'approved') {
      _trialExpired = false;
      _stage = ActivationStage.active;
      _error = null;
    }
    _trialExpires = result.trialExpires ?? _trialExpires;
    _amount = result.amount ?? _amount;
    _paymentToken = result.paymentToken ?? _paymentToken;
    _scheduleExpiryCheck();
    if (result.expiryDate != null ||
        result.trialExpires != null ||
        result.paymentStatus != null) {
      await _bridge.saveLicense(
        license: stored.license,
        email: stored.email,
        expiryDate: result.expiryDate ?? stored.expiryDate,
        trialExpires: result.trialExpires ?? stored.trialExpires,
        paymentStatus: result.paymentStatus ?? stored.paymentStatus,
        isAdmin: result.admin || stored.isAdmin,
      );
    }
    if (_daysLeft != null && _daysLeft! <= 3) {
      _expiryWarning =
          'သက်တမ်း $_daysLeft ရက်အတွင်း ကုန်ဆုံးပါမည်။ Admin ကို ဆက်သွယ်ပါ။';
    }
    notifyListeners();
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

  Future<void> register(String email, String password) async {
    if (_busy) return;
    final String trimmed = email.trim();
    if (!_looksLikeEmail(trimmed)) {
      _error = 'အီးမေးလ် လိပ်စာ မှန်ကန်စွာ ထည့်ပါ။';
      notifyListeners();
      return;
    }
    if (password.length < 6) {
      _error = 'Password သည် အနည်းဆုံး ၆ လုံး ဖြစ်ရမည်။';
      notifyListeners();
      return;
    }
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();

    final ApiResult result = await _api.register(
      email: trimmed,
      password: password,
      deviceId: _deviceId,
    );
    _busy = false;
    _email = trimmed;
    if (result.ok && result.license != null) {
      _userId = result.userId;
      await _applyActivation(result);
      return;
    }
    if (result.ok && result.code != null) {
      _userId = result.userId;
      _notice = result.message;
      await verify(result.code!);
      return;
    }
    if (result.ok) {
      _userId = result.userId;
      _stage = ActivationStage.awaitingCode;
      _notice = result.message ??
          'မှတ်ပုံတင်မှု ရောက်ပါပြီ။ Code 6 လုံးကို Admin ထံမှ ရယူပါ။';
    } else if (result.status == 'already_registered') {
      _error = result.message ??
          'ဤ Gmail ဖြင့် မှတ်ပုံတင်ပြီးဖြစ်သည်။ Password ဖြင့် ဝင်ပါ။';
    } else if (result.status == 'pending' || result.status == 'approved') {
      _userId = result.userId;
      _stage = ActivationStage.awaitingCode;
      _notice = 'ဤအီးမေးလ်ဖြင့် မှတ်ပုံတင်ထားပြီးဖြစ်ပါသည်။ Code ထည့်ပါ။';
    } else if (result.status == 'device_used' ||
        result.status == 'device_pending' ||
        result.status == 'locked') {
      _deviceLocked = result.status != 'device_pending';
      _stage = ActivationStage.inactive;
      _error = result.message ??
          'ဤစက်တွင် အသုံးပြုပြီးဖြစ်သည်။ Admin ကို ဆက်သွယ်ပါ။';
    } else {
      _error = result.message ?? 'မှတ်ပုံတင်မှု မအောင်မြင်ပါ။ ပြန်ကြိုးစားပါ။';
    }
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    if (_busy) return;
    final String trimmed = email.trim();
    if (!_looksLikeEmail(trimmed)) {
      _error = 'အီးမေးလ် လိပ်စာ မှန်ကန်စွာ ထည့်ပါ။';
      notifyListeners();
      return;
    }
    if (password.isEmpty) {
      _error = 'Password ထည့်ပါ။';
      notifyListeners();
      return;
    }
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();

    final ApiResult result = await _api.login(
      email: trimmed,
      password: password,
      deviceId: _deviceId,
    );
    _busy = false;
    _email = trimmed;
    if (result.ok && result.license != null) {
      _userId = result.userId;
      await _applyActivation(result);
      return;
    }
    if (result.status == 'not_activated') {
      _userId = result.userId ?? _userId;
      _stage = ActivationStage.awaitingCode;
      _notice = result.message ??
          'Code 6 လုံးကို ရရှိရန် Admin ကို ဆက်သွယ်ပါ။';
      notifyListeners();
      return;
    }
    if (result.status == 'device_used' || result.status == 'device_pending') {
      _deviceLocked = result.status == 'device_used';
    }
    _error = result.message ?? 'ဝင်ရောက်မှု မအောင်မြင်ပါ။';
    notifyListeners();
  }

  /// Asks the admin to approve a new password for this Gmail.
  Future<void> requestPasswordReset(String email, String newPassword) async {
    if (_busy) return;
    final String trimmed = email.trim();
    if (!_looksLikeEmail(trimmed)) {
      _error = 'အီးမေးလ် လိပ်စာ မှန်ကန်စွာ ထည့်ပါ။';
      notifyListeners();
      return;
    }
    if (newPassword.length < 6) {
      _error = 'Password သည် အနည်းဆုံး ၆ လုံး ဖြစ်ရမည်။';
      notifyListeners();
      return;
    }
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();
    final ApiResult result = await _api.requestPasswordReset(
      email: trimmed,
      newPassword: newPassword,
    );
    _busy = false;
    if (result.ok) {
      _notice = result.message ??
          'Admin အတည်ပြုပြီးမှ Password အသစ် အသုံးဝင်ပါမည်။';
    } else {
      _error = result.message ?? 'Reset တောင်းဆိုမှု မအောင်မြင်ပါ။';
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
      await _applyActivation(result);
    } else {
      _error = result.message ?? 'Code မှားနေပါသည်။';
    }
    notifyListeners();
  }

  /// Stores a successful login/registration response and unlocks the app.
  Future<void> _applyActivation(ApiResult result) async {
    await _bridge.saveLicense(
      license: result.license!,
      email: result.email ?? _email,
      expiryDate: result.expiryDate,
      trialExpires: result.trialExpires,
      paymentStatus: result.paymentStatus,
      isAdmin: result.admin,
    );
    _license = result.license!;
    _userId = result.userId ?? _userId;
    _plan = result.plan;
    _expiryDate = result.expiryDate;
    _daysLeft = result.daysLeft;
    _subscriptionStatus = result.subscriptionStatus;
    _paymentStatus = result.paymentStatus;
    _trialExpires = result.trialExpires;
    _trialExpired = result.trialExpired;
    _amount = result.amount;
    _paymentToken = result.paymentToken;
    _isAdmin = result.admin;
    if (_daysLeft != null && _daysLeft! <= 3) {
      _expiryWarning =
          'သက်တမ်း $_daysLeft ရက်အတွင်း ကုန်ဆုံးပါမည်။ Admin ကို ဆက်သွယ်ပါ။';
    }
    _stage = ActivationStage.active;
    _deviceLocked = false;
    _scheduleExpiryCheck();
    _notice = result.message ?? 'ဝင်ရောက်ပြီးပါပြီ။';
    notifyListeners();
  }

  Future<bool> connectAdmin() => _bridge.openUrl(adminUrl);
  Future<bool> openBot() => _bridge.openUrl(botUrl);
  Future<bool> openLink(String url) => _bridge.openUrl(url);
  Future<AppUpdate> checkUpdate() => _api.fetchUpdate();

  Future<void> signOut() async {
    await _bridge.clearLicense();
    _stage = ActivationStage.inactive;
    _error = null;
    _notice = null;
    _license = null;
    _userId = null;
    _plan = null;
    _expiryDate = null;
    _daysLeft = null;
    _subscriptionStatus = null;
    _paymentStatus = null;
    _expiryWarning = null;
    _deviceLocked = false;
    _trialExpires = null;
    _trialExpired = false;
    _amount = null;
    _paymentToken = null;
    _isAdmin = false;
    notifyListeners();
  }

  void _scheduleExpiryCheck() {
    _expiryTimer?.cancel();
    final int now = DateTime.now().millisecondsSinceEpoch;
    final List<int> times = <int>[
      if (_trialExpires != null && _trialExpires! > now) _trialExpires!,
      if (_expiryDate != null && _expiryDate! > now) _expiryDate!,
    ];
    if (times.isEmpty) return;
    final int next = times.reduce((int a, int b) => a < b ? a : b);
    _expiryTimer = Timer(
      Duration(milliseconds: (next - now) + 1000),
      () => restore(),
    );
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  bool _looksLikeEmail(String value) {
    return RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$')
        .hasMatch(value);
  }
}
