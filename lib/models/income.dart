/// De dónde viene un ingreso.
enum IncomeType {
  active('Activo', 'Trabajas para ganarlo: sueldo, ventas, un servicio.'),
  passive('Pasivo', 'Llega sin trabajar: arriendo, intereses, dividendos.');

  const IncomeType(this.label, this.explanation);
  final String label;
  final String explanation;

  /// Tipo guardado con [name]; los ingresos anteriores a la versión 2 no
  /// tienen tipo y se tratan como activos.
  static IncomeType fromName(Object? name) =>
      name == passive.name ? passive : active;
}

class Income {
  const Income({
    required this.id,
    required this.date,
    required this.type,
    required this.description,
    required this.amount,
    this.wallet = '',
  });

  final int id;
  final DateTime date;
  final IncomeType type;
  final String description;
  final double amount;

  /// Tipo de dinero en que llegó (ver `Wallet`); vacío si no se indicó.
  final String wallet;

  /// Texto para mostrarlo en listas cuando no tiene descripción.
  String get title =>
      description.isEmpty ? 'Ingreso ${type.label.toLowerCase()}' : description;
}
