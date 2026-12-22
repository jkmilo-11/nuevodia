import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/main.dart';
import 'package:nuevodia/state/app_state.dart';

import 'helpers/test_database.dart';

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

    await tester.pumpWidget(NuevoDiaApp(state: AppState()));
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
    // Sin esta casilla la sesión no se recuerda al recargar.
    await tester.ensureVisible(
      find.text('Mantener la sesión iniciada (30 días)'),
    );
    await tester.tap(find.text('Mantener la sesión iniciada (30 días)'));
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
    await tester.tap(find.text('Guardar ingreso'));
    await settle(tester, until: find.text('Nuevo gasto'));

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
    expect(find.text('Mercado'), findsOneWidget);
    await tester.tap(find.byTooltip('Opciones del gasto'));
    await settle(tester);
    await tester.tap(find.text('Eliminar'));
    await settle(tester);
    expect(find.text('Mercado'), findsNothing);
    await tester.tap(find.text('Deshacer'));
    await settle(tester);
    expect(find.text('Mercado'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Ingresos'));
    await settle(tester);
    expect(find.text('Ingreso pasivo'), findsWidgets);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pasivos'));
    await settle(tester);
    expect(find.text('1 ingreso'), findsOneWidget);

    // El botón atrás del teléfono vuelve a Inicio en vez de cerrar la app.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byTooltip('Agregar'), findsOneWidget);

    await tester.runAsync(DatabaseHelper.reset);
  });
}
