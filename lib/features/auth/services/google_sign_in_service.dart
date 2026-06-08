import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/google_sign_in_config.dart';

class GoogleSignInService {
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    final serverClientId = GoogleSignInConfig.serverClientId.trim();

    if (serverClientId.isEmpty) {
      await _googleSignIn.initialize();
    } else {
      await _googleSignIn.initialize(serverClientId: serverClientId);
    }

    _initialized = true;
  }

  Future<GoogleSignInAccount?> getGoogleAccount() async {
    await initialize();

    try {
      return await _googleSignIn.authenticate();
    } catch (e) {
      if (e.toString().toLowerCase().contains('cancel')) {
        debugPrint('Google Sign-In: usuario canceló el inicio de sesión.');
        return null;
      }
      debugPrint('Google Sign-In Error: $e');
      rethrow;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
  }
}
