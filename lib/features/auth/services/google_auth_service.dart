/// Google account sign-in for the Get Started / Register flow.
///
/// The OAuth client ID comes from the Cloud Console project
/// `seoul-city-69a96`. The client secret is never shipped in the app.
library;

import 'package:google_sign_in/google_sign_in.dart';

class GoogleAuthService {
  GoogleAuthService();

  static const String clientId =
      '559569351636-ndvbpspqallutmv1be83vu42nc4bn0d9.apps.googleusercontent.com';

  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    // Android resolves the OAuth client from the app package + signing SHA-1.
    // Do not pass the installed/desktop client as a server client ID.
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  /// Opens the Google account picker and returns the verified Gmail address.
  Future<String?> signInEmail() async {
    await _ensureInitialized();
    final GoogleSignInAccount account =
        await GoogleSignIn.instance.authenticate(scopeHint: <String>['email']);
    return account.email;
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    await GoogleSignIn.instance.signOut();
  }
}
