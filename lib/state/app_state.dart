import 'package:material_ui/material_ui.dart';

import '../models/user.dart';
import '../utils/dates.dart';

/// Estado compartido por toda la app: usuario con sesión, mes que se está
/// viendo y un contador que cambia cada vez que se guardan datos, para que
/// todas las pantallas se actualicen solas.
class AppState extends ChangeNotifier {
  AppUser? _user;
  DateTime _month = startOfMonth(DateTime.now());
  int _revision = 0;

  AppUser? get user => _user;
  AppUser get currentUser => _user!;
  DateTime get month => _month;
  int get revision => _revision;

  bool get isViewingCurrentMonth => _month == startOfMonth(DateTime.now());

  void signIn(AppUser user) {
    _user = user;
    _month = startOfMonth(DateTime.now());
    notifyListeners();
  }

  void signOut() {
    _user = null;
    notifyListeners();
  }

  void setMonth(DateTime month) {
    final start = startOfMonth(month);
    if (start == _month) return;
    _month = start;
    notifyListeners();
  }

  /// Avisa que se guardó, editó o borró algo.
  void dataChanged() {
    _revision++;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Estado, y la pantalla se reconstruye cuando cambia.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Estado sin suscribirse a sus cambios (para usar en callbacks).
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Mezcla para pantallas que cargan datos del mes: vuelve a cargar cuando
/// cambia el usuario, el mes o se guardan datos.
mixin ReloadOnAppChange<T extends StatefulWidget> on State<T> {
  Object? _loadedKey;

  /// Carga los datos. Se llama la primera vez y en cada cambio.
  Future<void> reload();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    final key = (app.user?.id, app.month, app.revision);
    if (key != _loadedKey && app.user != null) {
      _loadedKey = key;
      reload();
    }
  }
}
