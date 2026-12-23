import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/main.dart';
import 'package:nuevodia/services/device_auth.dart';
import 'package:nuevodia/state/app_state.dart';

import 'helpers/test_database.dart';

/// Teléfono con huella: [accepts] dice si se reconoce.
class _FakeDeviceAuth extends DeviceAuth {
  bool accepts = true;
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> authenticate() async {
    prompts++;
    return accepts;
  }
}

/// Deja correr el trabajo real (hash de la contraseña, base de datos) y
/// luego dibuja el resultado.
Future<void> settle(WidgetTester tester, {Finder? until}) async {
  for (var i = 0; i < 50; i++) {
    if (i >= 3 && (until == null || until.evaluate().isNotEmpty)) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    // No se usa pumpAndSettle: los indicadores de carga giran sin parar.
    for (var j = 0; j < 10; j++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    AuthService.pbkdf2Iterations = 1000;
    return useInMemoryDatabase();
  });

  testWidgets('registrarse, guardar un ingreso y un gasto y verlos en el '
      'inicio', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);

    final phone = _FakeDeviceAuth();
    DeviceAuth.instance = phone;
    addTearDown(() => DeviceAuth.instance = const DeviceAuth());
    final app = AppState();
    await tester.pumpWidget(NuevoDiaApp(state: app));
    await settle(tester);
    // Registro.
    await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Ana');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Correo electrónico'),
      'ana@correo.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Contraseña'),
      'nuevodia2026',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Repite la contraseña'),
      'nuevodia2026',
    );
    expect(find.text('Entrar con huella o PIN la próxima vez'), findsOneWidget);
    await tester.ensureVisible(find.text('Crear cuenta'));
    await settle(tester);
    await tester.tap(find.text('Crear cuenta'));
    await settle(tester, until: find.text('¡Hola, Ana!'));

    expect(find.text('¡Hola, Ana!'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(key: 'nuevodia_session'),
      isNotNull,
    );
    // Sin ingresos ni saldo inicial, el gasto pide primero un ingreso.
    await tester.tap(find.byTooltip('Agregar'));
    await settle(tester);
    await tester.tap(find.byTooltip('Agregar gasto'));
    await settle(tester);
    expect(find.text('Primero, ¿de dónde sale el dinero?'), findsOneWidget);
    await tester.tap(find.text('Registrar ingreso'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Valor'), '1000');
    await tester.tap(find.text('Pasivo'));
    // Hay que decir dónde se recibió.
    await tester.tap(find.text('Guardar ingreso'));
    await settle(tester);
    expect(find.text('Elige el tipo de dinero.'), findsOneWidget);
    await tester.ensureVisible(find.text('Otro banco'));
    await tester.tap(find.text('Otro banco'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextField, '¿Cuál banco?'),
      'Davivienda',
    );
    await tester.tap(find.text('Guardar ingreso'));
    await settle(tester, until: find.text('Nuevo gasto'));

    // Propone el último tipo de dinero usado.
    await settle(tester);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Davivienda'))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Nequi'))
          .selected,
      isFalse,
    );
    await tester.tap(find.text('Nequi'));

    // El gasto supera el saldo: avisa y deja cancelar.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Valor'),
      '50000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Descripción'),
      'Mercado',
    );
    await tester.tap(find.text('Guardar gasto'));
    await settle(tester);
    expect(find.text('Este gasto supera tu saldo'), findsOneWidget);
    expect(find.textContaining('te faltan \$ 49.000'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    // El formulario sigue abierto con lo escrito.
    expect(find.text('Mercado'), findsOneWidget);
    await tester.tap(find.text('Guardar gasto'));
    await settle(tester);
    await tester.tap(find.text('Guardar igual'));
    await settle(tester);
    expect(find.text('-\$ 49.000'), findsWidgets);
    expect(find.text('Poner saldo inicial'), findsOneWidget);

    // Otro ingreso desde Inicio. El botón atrás cierra primero el menú +.
    await tester.tap(find.byTooltip('Agregar'));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byTooltip('Agregar ingreso'), findsNothing);
    await tester.tap(find.byTooltip('Agregar'));
    await settle(tester);
    await tester.tap(find.byTooltip('Agregar ingreso'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Valor'),
      '1999000',
    );
    await tester.tap(find.text('Guardar ingreso'));
    await settle(tester);
    expect(find.text('\$ 1.950.000'), findsWidgets); // Saldo disponible.
    expect(find.textContaining('Hoy: entró \$ 2.000.000'), findsOneWidget);

    // Tocar un movimiento reciente lo abre para editarlo.
    await tester.scrollUntilVisible(
      find.text('Mercado'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Mercado'));
    await settle(tester);
    expect(find.text('Editar gasto'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);

    // El historial solo permite corregir o eliminar.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Gastos'));
    await settle(tester);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Alimentación · Nequi'), findsOneWidget);
    expect(find.text('Mercado'), findsOneWidget);
    await tester.tap(find.byTooltip('Opciones del gasto'));
    await settle(tester);
    await tester.tap(find.text('Eliminar'));
    await settle(tester);
    expect(find.text('Mercado'), findsNothing);
    await tester.tap(find.text('Deshacer'));
    await settle(tester);
    expect(find.text('Mercado'), findsOneWidget);
    expect(find.text('Alimentación · Nequi'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Ingresos'));
    await settle(tester);
    // Se recibió en dos bancos: también se puede filtrar por ellos.
    expect(find.widgetWithText(ChoiceChip, 'Davivienda'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pasivos'));
    await settle(tester);
    expect(find.text('Ingreso pasivo'), findsOneWidget);
    expect(find.text('1 ingreso'), findsOneWidget);

    // El botón atrás del teléfono vuelve a Inicio en vez de cerrar la app.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byTooltip('Agregar'), findsOneWidget);

    // Análisis e informe del mes.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Análisis'));
    await settle(tester);
    expect(find.text('Puedes gastar hoy'), findsOneWidget);
    expect(find.text('Este mes'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Informe de'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.textContaining('Informe de'));
    await settle(tester, until: find.text('Ganaste'));
    expect(find.text('Te sobró'), findsOneWidget);
    expect(find.text('Mercado'), findsOneWidget); // Gasto más grande.

    // Al salir de la app se bloquea; la huella devuelve a la misma pantalla.
    void leaveAndReturn() {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    phone.accepts = false;
    leaveAndReturn();
    await settle(tester, until: find.text('Entrar con huella o PIN'));
    expect(app.locked, isTrue);
    expect(phone.prompts, 1);
    expect(find.text('Ganaste'), findsNothing);

    // Con una contraseña equivocada sigue bloqueada.
    await tester.enterText(find.byType(TextField), 'otra-clave-1');
    await tester.tap(find.text('Entrar con contraseña'));
    await settle(tester, until: find.text('La contraseña no es correcta.'));
    expect(app.locked, isTrue);

    phone.accepts = true;
    await tester.tap(find.text('Entrar con huella o PIN'));
    await settle(tester, until: find.text('Ganaste'));
    expect(app.locked, isFalse);
    expect(find.text('Ganaste'), findsOneWidget);

    // Al abrir la app de nuevo basta la huella.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(NuevoDiaApp(state: AppState()));
    await settle(tester, until: find.byTooltip('Agregar'));
    expect(find.byTooltip('Agregar'), findsOneWidget);
    expect(phone.prompts, 3);

    await tester.runAsync(DatabaseHelper.reset);
  });
}
