import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nuevodia/main.dart';

void main() {
  testWidgets('la app abre en la pantalla de inicio de sesión', (
    WidgetTester tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'remembered_login_email': 'ana@correo.com',
      'remembered_login_password': 'no-deberia-usarse',
    });

    await tester.pumpWidget(const NuevoDiaApp());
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

    await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
    await tester.pumpAndSettle();

    expect(find.text('Crear cuenta'), findsOneWidget);
    expect(find.text('Nombre completo'), findsOneWidget);
  });
}
