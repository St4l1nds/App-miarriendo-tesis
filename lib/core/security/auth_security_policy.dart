class AuthSecurityPolicy {
  static const int minPasswordLength = 8;

  static String? validatePassword(String password) {
    final normalized = password.trim();

    if (normalized.length < minPasswordLength) {
      return 'La contraseña debe tener al menos 8 caracteres.';
    }

    if (!RegExp(r'[A-Za-z]').hasMatch(normalized)) {
      return 'La contraseña debe incluir al menos una letra.';
    }

    if (!RegExp(r'\d').hasMatch(normalized)) {
      return 'La contraseña debe incluir al menos un número.';
    }

    return null;
  }
}
