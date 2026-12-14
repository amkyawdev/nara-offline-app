/// Talks to the Nara activation API (Cloudflare Worker + D1).
///
/// The backend validates the e-mail domain (MX lookup), forwards the request to
/// the admin's Telegram bot, and hands back a license token once the admin's
/// 6-digit code is entered.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One API answer, success or not, flattened into something the UI can show.
class ApiResult {
  const ApiResult({
    required this.ok,
    required this.status,
    this.message,
    this.email,
    this.license,
    this.userId,
    this.requestId,
    this.plan,
    this.expiryDate,
    this.daysLeft,
    this.subscriptionStatus,
    this.paymentStatus,
    this.code,
    this.trialExpires,
    this.trialExpired = false,
    this.amount,
    this.paymentToken,
    this.admin = false,
  });

  final bool ok;

  /// Machine status: `pending`, `active`, `approved`, `wrong_code`,
  /// `fake_email`, `offline`, `expired`, ...
  final String status;
  final String? message;
  final String? email;
  final String? license;
  final int? userId;
  final String? requestId;
  final String? plan;
  final int? expiryDate;
  final int? daysLeft;
  final String? subscriptionStatus;
  final String? paymentStatus;
  final String? code;
  final int? trialExpires;
  final bool trialExpired;
  final int? amount;
  final String? paymentToken;
  final bool admin;

  bool get expired =>
      status == 'expired' || subscriptionStatus == 'expired' || trialExpired;

  factory ApiResult.fromMap(Map<String, Object?> map, {required bool ok}) {
    final Object? rawUserId = map['userId'];
    return ApiResult(
      ok: ok,
      status: '${map['status'] ?? map['error'] ?? (ok ? 'ok' : 'error')}',
      message: map['message'] == null ? null : '${map['message']}',
      email: map['email'] == null ? null : '${map['email']}',
      license: map['license'] == null ? null : '${map['license']}',
      userId: rawUserId is num ? rawUserId.toInt() : int.tryParse('$rawUserId'),
      requestId: map['requestId'] == null ? null : '${map['requestId']}',
      plan: map['plan'] == null ? null : '${map['plan']}',
      expiryDate: (map['expiryDate'] as num?)?.toInt(),
      daysLeft: (map['daysLeft'] as num?)?.toInt(),
      subscriptionStatus: map['subscriptionStatus'] == null
          ? null
          : '${map['subscriptionStatus']}',
      paymentStatus:
          map['paymentStatus'] == null ? null : '${map['paymentStatus']}',
      code: map['code'] == null ? null : '${map['code']}',
      trialExpires: (map['trialExpires'] as num?)?.toInt(),
      trialExpired: map['trialExpired'] == true,
      amount: (map['amount'] as num?)?.toInt(),
      paymentToken: map['paymentToken'] == null
          ? null
          : '${map['paymentToken']}',
      admin: map['admin'] == true,
    );
  }

  factory ApiResult.offline() => const ApiResult(
        ok: false,
        status: 'offline',
        message: 'အင်တာနက် ချိတ်ဆက်မှု မရပါ။ ချိတ်ဆက်ပြီး ပြန်ကြိုးစားပါ။',
      );

  factory ApiResult.busy() => const ApiResult(
        ok: false,
        status: 'busy',
        message: 'လုပ်ဆောင်နေပါသည်။ ခဏစောင့်ပါ။',
      );
}

class AppUpdate {
  const AppUpdate({
    required this.enabled,
    this.url = '',
    this.message = '',
    this.version = '',
  });

  static const AppUpdate none = AppUpdate(enabled: false);

  final bool enabled;
  final String url;
  final String message;
  final String version;
}

class ActivationApi {
  ActivationApi({String? baseUrl}) : _baseUrl = _clean(baseUrl ?? defaultBaseUrl);

  /// Override at build time with
  /// `--dart-define=NARA_API_BASE=https://your-worker.example.com`.
  static const String defaultBaseUrl = String.fromEnvironment(
    'NARA_API_BASE',
    defaultValue: 'https://nara.amkyaw-dev.workers.dev',
  );

  final String _baseUrl;

  static String _clean(String value) =>
      value.endsWith('/') ? value.substring(0, value.length - 1) : value;

  Future<ApiResult> register({
    required String email,
    required String password,
    required String deviceId,
  }) =>
      _post('/api/register', <String, Object?>{
        'email': email,
        'password': password,
        'deviceId': deviceId,
      });

  Future<ApiResult> requestPasswordReset({
    required String email,
    required String newPassword,
  }) =>
      _post('/api/reset-request', <String, Object?>{
        'email': email,
        'newPassword': newPassword,
      });

  Future<ApiResult> login({
    required String email,
    required String password,
    required String deviceId,
  }) =>
      _post('/api/login', <String, Object?>{
        'email': email,
        'password': password,
        'deviceId': deviceId,
      });

  Future<ApiResult> verify({
    required String email,
    required int userId,
    required String code,
    required String deviceId,
  }) =>
      _post('/api/verify', <String, Object?>{
        'email': email,
        'userId': userId,
        'code': code,
        'deviceId': deviceId,
      });

  Future<ApiResult> status({
    required String email,
    String? license,
  }) =>
      _post('/api/status', <String, Object?>{
        'email': email,
        if (license != null && license.isNotEmpty) 'license': license,
      });

  /// Whether this device already used an activation (anti-reinstall lock).
  Future<ApiResult> deviceStatus({required String deviceId}) =>
      _post('/api/device', <String, Object?>{'deviceId': deviceId});

  /// Global update link set by the admin. Offline/errors mean "no update".
  Future<AppUpdate> fetchUpdate() async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final HttpClientRequest request =
          await client.getUrl(Uri.parse('$_baseUrl/api/update'));
      final HttpClientResponse response = await request.close();
      final String payload = await response.transform(utf8.decoder).join();
      client.close(force: true);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AppUpdate.none;
      }
      final Object? decoded = payload.isEmpty ? null : jsonDecode(payload);
      if (decoded is! Map) return AppUpdate.none;
      final Map<String, Object?> map = decoded.cast<String, Object?>();
      return AppUpdate(
        enabled: map['enabled'] == true,
        url: '${map['url'] ?? ''}',
        message: '${map['message'] ?? ''}',
        version: '${map['version'] ?? ''}',
      );
    } catch (_) {
      client.close(force: true);
      return AppUpdate.none;
    }
  }

  Future<ApiResult> _post(String path, Map<String, Object?> body) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final HttpClientRequest request =
          await client.postUrl(Uri.parse('$_baseUrl$path'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
      final HttpClientResponse response = await request.close();
      final String payload =
          await response.transform(utf8.decoder).join();
      client.close(force: true);
      Map<String, Object?> map = const <String, Object?>{};
      if (payload.isNotEmpty) {
        final Object? decoded = jsonDecode(payload);
        if (decoded is Map) map = decoded.cast<String, Object?>();
      }
      return ApiResult.fromMap(
        map,
        ok: response.statusCode >= 200 && response.statusCode < 300,
      );
    } on SocketException {
      client.close(force: true);
      return ApiResult.offline();
    } on TimeoutException {
      client.close(force: true);
      return ApiResult.offline();
    } on HttpException {
      client.close(force: true);
      return ApiResult.offline();
    } on FormatException {
      client.close(force: true);
      return const ApiResult(
        ok: false,
        status: 'server_error',
        message: 'ဆာဗာ တုံ့ပြန်မှု မမှန်ပါ။ ပြန်ကြိုးစားပါ။',
      );
    }
  }
}
