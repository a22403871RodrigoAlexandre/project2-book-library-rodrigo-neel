/// Validações reutilizadas nos formulários de autenticação.
/// Cada método devolve null se o valor é válido, ou a mensagem de erro.
class Validators {
  Validators._(); // só tem métodos estáticos, não se cria instâncias

  static final RegExp _emailRegex = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Please enter your email';
    if (!_emailRegex.hasMatch(text)) return 'Enter a valid email address';
    return null;
  }

  /// Usado no registo: o Firebase exige pelo menos 6 caracteres.
  static String? newPassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Please enter a password';
    if (text.length < 6) return 'Use at least 6 characters';
    return null;
  }

  /// Usado no login: só verifica que não está vazio.
  static String? existingPassword(String? value) {
    if ((value ?? '').isEmpty) return 'Please enter your password';
    return null;
  }

  static String? name(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Please enter your name';
    if (text.length < 2) return 'Name is too short';
    if (text.length > 50) return 'Name is too long (max 50)';
    return null;
  }

  /// Devolve um validador que compara com a password escrita no outro campo.
  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) {
      if ((value ?? '').isEmpty) return 'Please confirm your password';
      if (value != original()) return 'Passwords do not match';
      return null;
    };
  }
}