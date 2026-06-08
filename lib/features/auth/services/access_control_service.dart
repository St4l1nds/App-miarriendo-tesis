import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;

import '../types/shared_access_config.dart';

class UnauthorizedAccessException implements Exception {
  final String message;

  const UnauthorizedAccessException(this.message);

  @override
  String toString() => message;
}

class AccessControlService {
  static const String _securityCollection = 'app_security';
  static const String _securityDocument = 'access';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _configRef =>
      _db.collection(_securityCollection).doc(_securityDocument);

  Future<SharedAccessConfig?> getConfig() async {
    try {
      final snapshot = await _configRef.get();
      if (!snapshot.exists) return null;
      return SharedAccessConfig.fromFirestore(snapshot);
    } on FirebaseException catch (e) {
      // permission-denied here means the document exists but the current caller
      // (possibly unauthenticated) cannot read it. Treat as "no config" so that
      // pre-login email checks don't fail with a cryptic connectivity error.
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  Future<bool> canEmailAccess(String email) async {
    final normalizedEmail = _normalizeEmail(email);
    if (normalizedEmail == null) return false;

    final config = await getConfig();
    if (config == null) return true;

    return config.isAuthorizedEmail(normalizedEmail);
  }

  Future<SharedAccessConfig> ensureAuthorizedUser(User user) async {
    final normalizedEmail = _normalizeEmail(user.email);
    if (normalizedEmail == null) {
      throw const UnauthorizedAccessException(
        'La cuenta autenticada no tiene un correo válido.',
      );
    }

    final DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await _configRef.get(const GetOptions(source: Source.server));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        // The access document exists and this user is not in the authorized list.
        throw UnauthorizedAccessException(
          'La cuenta $normalizedEmail no tiene acceso a esta aplicación. '
          'Usa la cuenta del administrador principal.',
        );
      }
      rethrow;
    }

    if (!snapshot.exists) {
      await _configRef.set({
        'ownerUid': user.uid,
        'ownerEmail': normalizedEmail,
        'authorizedEmails': [normalizedEmail],
        'authorizedUids': [user.uid],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await _upsertUserProfile(user, isOwner: true, isAuthorized: true);

      final bootstrapped = await _configRef.get();
      return SharedAccessConfig.fromFirestore(bootstrapped);
    }

    final config = SharedAccessConfig.fromFirestore(snapshot);

    if (!config.isAuthorizedEmail(normalizedEmail) &&
        !config.isAuthorizedUid(user.uid)) {
      throw UnauthorizedAccessException(
        'La cuenta $normalizedEmail no está autorizada para entrar a esta aplicación.',
      );
    }

    await _upsertUserProfile(
      user,
      isOwner: config.isOwner(user.uid),
      isAuthorized: true,
    );

    return config;
  }

  Future<void> _upsertUserProfile(
    User user, {
    required bool isOwner,
    required bool isAuthorized,
  }) async {
    final normalizedEmail = _normalizeEmail(user.email);
    if (normalizedEmail == null) return;

    final userRef = _db.collection('users').doc(user.uid);
    final userSnapshot = await userRef.get();

    final payload = <String, dynamic>{
      'uid': user.uid,
      'email': normalizedEmail,
      'name': user.displayName?.trim().isNotEmpty == true
          ? user.displayName!.trim()
          : normalizedEmail.split('@').first,
      'photoUrl': user.photoURL,
      'role': isOwner ? 'owner' : 'collaborator',
      'isAuthorized': isAuthorized,
      'providers': user.providerData
          .map((provider) => provider.providerId)
          .where((providerId) => providerId.trim().isNotEmpty)
          .toSet()
          .toList(),
      'lastSignInAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (!userSnapshot.exists) {
      payload['createdAt'] = user.metadata.creationTime ?? DateTime.now();
    }

    await userRef.set(payload, SetOptions(merge: true));
  }

  // ─── Gestión de emails autorizados (solo owner) ────────────────────────────

  /// Agrega un email a la lista de cuentas autorizadas. Solo el owner
  /// puede ejecutar esta operación (validado por las reglas de Firestore).
  Future<SharedAccessConfig> addAuthorizedEmail(String email) async {
    final normalized = _normalizeEmail(email);
    if (normalized == null) {
      throw const UnauthorizedAccessException(
        'El correo electrónico no es válido.',
      );
    }

    final snapshot = await _configRef.get();
    if (!snapshot.exists) {
      throw const UnauthorizedAccessException(
        'No existe la configuración de acceso. Inicia sesión primero.',
      );
    }

    final config = SharedAccessConfig.fromFirestore(snapshot);
    if (config.isAuthorizedEmail(normalized)) {
      // Ya está autorizado, no hace falta cambio.
      return config;
    }

    if (config.accountCount >= SharedAccessConfig.maxAuthorizedAccounts) {
      throw UnauthorizedAccessException(
        'Se alcanzó el máximo de ${SharedAccessConfig.maxAuthorizedAccounts} '
        'cuentas autorizadas. Elimina alguna antes de agregar una nueva.',
      );
    }

    await _configRef.update({
      'authorizedEmails': FieldValue.arrayUnion([normalized]),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final refreshed = await _configRef.get();
    return SharedAccessConfig.fromFirestore(refreshed);
  }

  /// Quita un email de la lista de autorizados. No se puede quitar al owner.
  Future<SharedAccessConfig> removeAuthorizedEmail(String email) async {
    final normalized = _normalizeEmail(email);
    if (normalized == null) {
      throw const UnauthorizedAccessException(
        'El correo electrónico no es válido.',
      );
    }

    final snapshot = await _configRef.get();
    if (!snapshot.exists) {
      throw const UnauthorizedAccessException(
        'No existe la configuración de acceso.',
      );
    }

    final config = SharedAccessConfig.fromFirestore(snapshot);
    if (normalized == config.ownerEmail) {
      throw const UnauthorizedAccessException(
        'No se puede eliminar al propietario principal de la app.',
      );
    }

    await _configRef.update({
      'authorizedEmails': FieldValue.arrayRemove([normalized]),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final refreshed = await _configRef.get();
    return SharedAccessConfig.fromFirestore(refreshed);
  }

  String? _normalizeEmail(String? email) {
    final normalized = email?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty || !normalized.contains('@')) {
      return null;
    }
    return normalized;
  }
}
