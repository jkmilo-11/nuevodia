/// Usuario con sesión iniciada (sin hash ni sal de la contraseña).
class AppUser {
  const AppUser({required this.id, required this.name, required this.email});

  final int id;
  final String name;
  final String email;

  factory AppUser.fromMap(Map<String, Object?> map) => AppUser(
    id: map['id'] as int,
    name: map['name'] as String,
    email: map['email'] as String,
  );

  /// Primer nombre, para saludar.
  String get firstName => name.trim().split(RegExp(r'\s+')).first;
}
