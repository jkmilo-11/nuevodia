import 'package:material_ui/material_ui.dart';

import '../utils/text.dart';

/// Tipo de dinero de un movimiento: efectivo, Nequi, un banco... Se guarda
/// por su nombre; vacío significa "sin indicar" (movimientos anteriores a
/// la versión 2.2).
abstract final class Wallet {
  static const String cash = 'Efectivo';

  /// Los que ofrece la app. El usuario puede escribir el nombre de otro.
  static const List<String> common = [cash, 'Nequi', 'Bancolombia', 'Nu'];

  /// Unifica cómo se escribe: "nequi " y "Nequi" son el mismo.
  /// Con [known] también se comparan los nombres que ya escribió el usuario.
  static String canonical(String name, [List<String> known = const []]) {
    final key = normalizeText(name);
    for (final wallet in [...common, ...known]) {
      if (normalizeText(wallet) == key) return wallet;
    }
    return name.trim();
  }

  static String label(String name) => name.isEmpty ? 'Sin indicar' : name;

  static IconData icon(String name) => switch (name) {
    '' => Icons.help_outline,
    cash => Icons.payments_outlined,
    'Nequi' => Icons.smartphone,
    _ => Icons.account_balance_outlined,
  };

  /// Los de la app primero y en su orden; luego los demás, y al final los
  /// movimientos sin indicar. Sin repetidos.
  static List<String> sorted(Iterable<String> names) {
    final used = {for (final name in names) name};
    return [
      ...common.where(used.contains),
      ...used.where((n) => n.isNotEmpty && !common.contains(n)).toList()
        ..sort((a, b) => normalizeText(a).compareTo(normalizeText(b))),
      if (used.contains('')) '',
    ];
  }
}

/// Lo que entró y salió con un tipo de dinero.
class WalletTotals {
  const WalletTotals({
    required this.wallet,
    required this.income,
    required this.spent,
  });

  final String wallet;
  final double income;
  final double spent;
}
