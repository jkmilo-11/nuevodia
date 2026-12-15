import 'package:material_ui/material_ui.dart';

/// Colores de la marca, en un solo lugar.
abstract final class AppColors {
  static const Color brand = Color(0xFF168B70);
  static const Color brandLight = Color(0xFFE2F2ED);
  static const Color sun = Color(0xFFE6A700);
  static const Color background = Color(0xFFF5F7FA);
  static const Color income = Color(0xFF168B70);
  static const Color expense = Color(0xFFE07B00);
  static const Color savings = Color(0xFF2F6FDE);

  /// Colores de las categorías en los gráficos.
  static const List<Color> chart = [
    Color(0xFF168B70),
    Color(0xFFE07B00),
    Color(0xFF2F6FDE),
    Color(0xFF8E44AD),
    Color(0xFFD64545),
    Color(0xFF3BA55C),
    Color(0xFFC9A000),
    Color(0xFFD9468F),
  ];
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.brand,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.brand,
      foregroundColor: Colors.white,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    // Los montos a la derecha de las listas se leen al mismo tamaño que el
    // texto (por defecto Material 3 los muestra muy pequeños).
    listTileTheme: ListTileThemeData(
      leadingAndTrailingTextStyle: TextStyle(
        fontSize: 15,
        color: scheme.onSurface,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(
      indicatorColor: AppColors.brandLight,
      backgroundColor: Colors.white,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
    ),
  );
}
