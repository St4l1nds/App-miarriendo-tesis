import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/security/auth_security_policy.dart';
import 'access_control_service.dart';
import 'google_sign_in_service.dart';

class AuthFlowCancelledException implements Exception {
  const AuthFlowCancelledException();
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final AccessControlService _accessControlService = AccessControlService();
  final GoogleSignInService _googleSignInService = GoogleSignInService();

  Stream<User?> get authStateChanges =>
      _auth.authStateChanges().asyncMap(_authorizeActiveSession);

  Future<User?> login(String email, String password) async {
    final normalizedEmail = _normalizeEmail(email);
    await _assertEmailAccess(normalizedEmail);

    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );

      final user = result.user;
      if (user == null) throw 'No se pudo iniciar sesión.';

      await _accessControlService.ensureAuthorizedUser(user);
      return _auth.currentUser;
    } on UnauthorizedAccessException {
      await _rollbackAuthState();
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthError(e, fallback: 'Error de autenticación');
    } catch (e) {
      await _rollbackAuthState();
      throw 'Error de conexión: $e';
    }
  }

  Future<User?> register(String email, String password, String name) async {
    final normalizedEmail = _normalizeEmail(email);
    final normalizedPassword = password.trim();
    final passwordValidation = AuthSecurityPolicy.validatePassword(
      normalizedPassword,
    );

    if (passwordValidation != null) throw passwordValidation;

    await _assertEmailAccess(normalizedEmail);

    try {
      final result = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: normalizedPassword,
      );

      final user = result.user;
      if (user == null) throw 'No se pudo completar el registro.';

      final trimmedName = name.trim();
      if (trimmedName.isNotEmpty) {
        await user.updateDisplayName(trimmedName);
        await user.reload();
      }

      final refreshedUser = _auth.currentUser;
      if (refreshedUser == null) {
        throw 'La sesión se perdió durante el registro.';
      }

      await _accessControlService.ensureAuthorizedUser(refreshedUser);
      return refreshedUser;
    } on UnauthorizedAccessException {
      await _rollbackAuthState();
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthError(e, fallback: 'Error al registrarse');
    } catch (e) {
      await _rollbackAuthState();
      throw 'Error desconocido al registrar: $e';
    }
  }

  Future<User?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? account = await _googleSignInService
          .getGoogleAccount();
      if (account == null) throw const AuthFlowCancelledException();

      // Nota: en google_sign_in 7.x, `account.authentication` es un getter
      // SÍNCRONO que devuelve directamente GoogleSignInAuthentication. No usar
      // `await` aquí — generaría una advertencia `await_only_futures` y no
      // tiene efecto sobre el valor obtenido.
      final authentication = account.authentication;
      final idToken = authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        await _rollbackAuthState();
        throw 'Google no devolvió un token válido.';
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final result = await _auth.signInWithCredential(credential);
      final user = result.user;

      if (user == null) throw 'No se pudo completar el acceso con Google.';

      await _accessControlService.ensureAuthorizedUser(user);
      return _auth.currentUser;
    } on AuthFlowCancelledException {
      rethrow;
    } on UnauthorizedAccessException {
      await _rollbackAuthState();
      rethrow;
    } on GoogleSignInException catch (e) {
      await _rollbackAuthState();
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthFlowCancelledException();
      }
      throw _mapGoogleSignInError(e);
    } on FirebaseAuthException catch (e) {
      await _rollbackAuthState();
      throw _mapFirebaseAuthError(
        e,
        fallback: 'No se pudo iniciar sesión con Google.',
      );
    } catch (e) {
      await _rollbackAuthState();
      throw 'Error al iniciar sesión con Google: $e';
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    try {
      await _auth.sendPasswordResetEmail(email: normalizedEmail);
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthError(
        e,
        fallback: 'Error al enviar el correo de recuperación.',
      );
    }
  }

  Future<void> logout() async {
    try {
      await _googleSignInService.signOut();
    } catch (_) {}

    await _auth.signOut();
  }

  Future<User?> _authorizeActiveSession(User? user) async {
    if (user == null) return null;

    try {
      await _accessControlService.ensureAuthorizedUser(user);
      return _auth.currentUser;
    } on UnauthorizedAccessException {
      await _rollbackAuthState();
      return null;
    } on FirebaseException catch (e) {
      // permission-denied means the access check itself was blocked — treat as
      // unauthorized. Other Firebase errors (network, etc.) give benefit of the doubt.
      if (e.code == 'permission-denied') {
        await _rollbackAuthState();
        return null;
      }
      return user;
    } catch (_) {
      // Network/unknown errors: allow the session to continue (offline tolerance).
      return user;
    }
  }

  Future<void> _assertEmailAccess(String normalizedEmail) async {
    final canAccess = await _accessControlService.canEmailAccess(
      normalizedEmail,
    );
    if (!canAccess) {
      throw UnauthorizedAccessException(
        'La cuenta $normalizedEmail no está autorizada todavía.\n\n'
        'Pídele al administrador principal (owner) que la agregue desde '
        'Perfil → Cuentas autorizadas → Agregar correo autorizado.',
      );
    }
  }

  Future<void> _rollbackAuthState() async {
    try {
      await _googleSignInService.signOut();
    } catch (_) {}

    if (_auth.currentUser != null) await _auth.signOut();
  }

  String _normalizeEmail(String email) => email.trim().toLowerCase();

  String _mapFirebaseAuthError(
    FirebaseAuthException e, {
    required String fallback,
  }) {
    switch (e.code) {
      case 'user-not-found':
        return 'No existe una cuenta con ese correo.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Las credenciales ingresadas no son válidas.';
      case 'invalid-email':
        return 'El correo electrónico no es válido.';
      case 'email-already-in-use':
        return 'Ese correo ya está registrado.';
      case 'weak-password':
        return 'La contraseña debe tener al menos 8 caracteres e incluir letras y números.';
      case 'network-request-failed':
        return 'No hay conexión con Firebase. Revisa tu red.';
      case 'too-many-requests':
        return 'Se bloquearon temporalmente los intentos. Intenta de nuevo más tarde.';
      default:
        return e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : fallback;
    }
  }

  String _mapGoogleSignInError(GoogleSignInException e) {
    switch (e.code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Google Sign-In no está configurado correctamente.';
      default:
        return e.description?.trim().isNotEmpty == true
            ? e.description!.trim()
            : 'Ocurrió un error al autenticar con Google.';
    }
  }
}
