import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:nuevodia/main.dart';
import 'package:nuevodia/state/app_state.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('la app abre en la pantalla de inicio de sesión', (
    WidgetTester tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'remembered_login_email': 'ana@correo.com',
      'remembered_login_password': 'no-deberia-usarse',
    });

    await tester.pumpWidget(NuevoDiaApp(state: AppState()));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Correo electrónico'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);

    // Solo se recuerda el correo; la contraseña antigua no se rellena.
    expect(find.text('ana@correo.com'), findsOneWidget);
    expect(find.text('no-deberia-usarse'), findsNothing);
    expect(
      await const FlutterSecureStorage().read(key: 'remembered_login_password'),
      isNull,
    );

    await tester.ensureVisible(find.text('¿No tienes cuenta? Regístrate'));
    await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
    await tester.pumpAndSettle();

    expect(find.text('Crear cuenta'), findsOneWidget);
    expect(find.text('Nombre'), findsOneWidget);
    expect(find.text('Repite la contraseña'), findsOneWidget);
  });

  testWidgets('valida el formulario antes de intentar entrar', (
    WidgetTester tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});

    await tester.pumpWidget(NuevoDiaApp(state: AppState()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Iniciar sesión'));
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(find.text('Escribe tu correo.'), findsOneWidget);
    expect(find.text('Escribe tu contraseña.'), findsOneWidget);
  });
}
