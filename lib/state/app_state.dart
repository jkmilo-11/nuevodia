import 'package:material_ui/material_ui.dart';

import '../models/user.dart';
import '../services/crypto/data_vault.dart';
import '../utils/dates.dart';

/// Estado compartido por toda la app: usuario con sesión, mes que se está
/// viendo y un contador que cambia cada vez que se guardan datos, para que
/// todas las pantallas se actualicen solas.
class AppState extends ChangeNotifier {
  AppState({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    _currentMonth = startOfMonth(_clock());
    _month = _currentMonth;
  }

  /// Reloj inyectable para poder probar el cambio de mes.
  final DateTime Function() _clock;

  AppUser? _user;
  bool _locked = false;
  late DateTime _month;
  late DateTime _currentMonth;
  int _revision = 0;

  AppUser? get user => _user;
  AppUser get currentUser => _user!;

  /// La app está bloqueada: el usuario sigue siendo el mismo, pero su clave
  /// de datos no está en memoria (ver `SessionGuard`).
  bool get locked => _locked;
  DateTime get month => _month;
  int get revision => _revision;

  bool get isViewingCurrentMonth => _month == startOfMonth(_clock());

  void signIn(AppUser user) {
    _user = user;
    _locked = false;
    _currentMonth = startOfMonth(_clock());
    _month = _currentMonth;
    notifyListeners();
  }

  /// En el teléfono la app puede quedar abierta en segundo plano durante
  /// días. Si al volver ya empezó otro mes y se estaba viendo el mes en
  /// curso, se pasa al mes nuevo (si se estaba viendo un mes pasado, se
  /// respeta). Devuelve `true` si cambió el mes en curso.
  bool checkMonthChange() {
    final current = startOfMonth(_clock());
    if (current == _currentMonth) return false;
    if (_month == _currentMonth) _month = current;
    _currentMonth = current;
    notifyListeners();
    return true;
  }

  /// Bloquea la app y olvida la clave de datos, sin perder la pantalla en
  /// la que estaba el usuario.
  void lock() {
    final user = _user;
    if (user == null || _locked) return;
    DataVault.lock(user.id);
    _locked = true;
    notifyListeners();
  }

  /// Quita el bloqueo. La clave de datos debe estar abierta otra vez.
  void unlock() {
    if (!_locked) return;
    _locked = false;
    notifyListeners();
  }

  /// Cierra la sesión y olvida de la memoria la clave de datos.
  void signOut() {
    final user = _user;
    if (user != null) DataVault.lock(user.id);
    _user = null;
    _locked = false;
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

  /// Identifica la carga en curso (usuario, mes y revisión). Una carga que
  /// termina cuando ya empezó otra más nueva (por ejemplo, tras cambiar de
  /// mes) no debe pisar los datos: compara su clave con esta antes de usarlos.
  Object? get loadKey => _loadedKey;

  /// Carga los datos. Se llama la primera vez y en cada cambio.
  Future<void> reload();

  bool _loading = false;

  Future<void> _load(Object key) async {
    _loading = true;
    await reload();
    if (key == _loadedKey) _loading = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    // Bloqueada no se puede leer: se carga al desbloquear.
    if (app.locked) {
      // Una carga que el bloqueo dejó a medias falla: se repite al volver.
      if (_loading) _loadedKey = null;
      return;
    }
    final key = (app.user?.id, app.month, app.revision);
    if (key != _loadedKey && app.user != null) {
      _loadedKey = key;
      _load(key);
    }
  }
}
