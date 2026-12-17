/// Usuario con sesión iniciada (sin hash ni sal de la contraseña).
class AppUser {
  const AppUser({required this.id, required this.name, required this.email});

  final int id;
  final String name;
  final String email;

  /// Primer nombre, para saludar.
  String get firstName => name.trim().split(RegExp(r'\s+')).first;
}
