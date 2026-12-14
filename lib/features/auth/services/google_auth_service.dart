/// Google account sign-in for the Get Started / Register flow.
///
/// The OAuth client ID comes from the Cloud Console project
/// `seoul-city-69a96`. The client secret is never shipped in the app.
library;

import 'package:google_sign_in/google_sign_in.dart';

/// A sign-in problem with a message that can be shown to the user as-is.
class GoogleSignInFailure implements Exception {
  const GoogleSignInFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class GoogleAuthService {
  GoogleAuthService();

  static const String clientId =
      '559569351636-ndvbpspqallutmv1be83vu42nc4bn0d9.apps.googleusercontent.com';

  /// Web OAuth client ID. google_sign_in 7 needs it on Android for
  /// `authenticate()`; pass it with
  /// `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`.
  static const String _serverClientId =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID', defaultValue: '');

  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    // Android resolves the Android OAuth client from the package name and the
    // signing SHA-1; the server client ID is only needed for a signed token.
    await GoogleSignIn.instance.initialize(
      serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
    );
    _initialized = true;
  }

  /// Returns the verified Gmail address.
  ///
  /// Lightweight authentication needs no server client ID, so it works on a
  /// device that already has a Google session. The interactive flow is only
  /// used when a Web client ID has been configured.
  Future<String?> signInEmail() async {
    await _ensureInitialized();
    try {
      final Future<GoogleSignInAccount?>? quiet =
          GoogleSignIn.instance.attemptLightweightAuthentication();
      final GoogleSignInAccount? account = quiet == null ? null : await quiet;
      if (account != null) return account.email;

      if (_serverClientId.isEmpty) {
        throw const GoogleSignInFailure(
          'Google Sign-In အတွက် Web client ID မသတ်မှတ်ရသေးပါ။ '
          'Admin ကို ဆက်သွယ်ပါ။',
        );
      }
      final GoogleSignInAccount signed =
          await GoogleSignIn.instance.authenticate(
        scopeHint: <String>['email'],
      );
      return signed.email;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.clientConfigurationError) {
        throw const GoogleSignInFailure(
          'Google Sign-In မရပါ — Web client ID သို့မဟုတ် SHA-1 မှတ်ပုံတင်မှု '
          'မမှန်ပါ။ Admin ကို ဆက်သွယ်ပါ။',
        );
      }
      rethrow;
    }
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    await GoogleSignIn.instance.signOut();
  }
}
