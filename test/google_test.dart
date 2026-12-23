import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/config.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/main.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/crypto/data_vault.dart';
import 'package:nuevodia/services/google_account_service.dart';
import 'package:nuevodia/services/google_auth.dart';
import 'package:nuevodia/state/app_state.dart';
import 'package:nuevodia/utils/app_exception.dart';

import 'helpers/test_database.dart';

const ana = (id: 'g-ana', email: 'ana@correo.com', name: 'Ana');
const luis = (id: 'g-luis', email: 'luis@correo.com', name: 'Luis');

/// Google que siempre responde con [person] (`null`: canceló).
class _FakeGoogle extends GoogleAuth {
  GoogleIdentity? person = ana;

  @override
  bool get isAvailable => true;

  @override
  Future<GoogleIdentity?> signIn() async => person;
}

Future<void> settle(WidgetTester tester, {Finder? until}) async {
  for (var i = 0; i < 50; i++) {
    if (i >= 3 && (until == null || until.evaluate().isNotEmpty)) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    for (var j = 0; j < 10; j++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    AuthService.pbkdf2Iterations = 1000;
    FlutterSecureStorage.setMockInitialValues({});
    DataVault.lockAll();
    return useInMemoryDatabase();
  });

  final auth = AuthService();
  final accounts = GoogleAccountService();

  group('confirmar con Supabase', () {
    test('envía el token y usa los datos de la respuesta', () async {
      late http.Request sent;
      final person = await GoogleAuth.verify(
        'token',
        nonce: 'abc',
        client: MockClient((request) async {
          sent = request;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'access_token': 'x',
                'user': {
                  'id': 'g-1',
                  'email': 'Jose@Correo.com',
                  'user_metadata': {'full_name': 'José Pérez'},
                },
              }),
            ),
            200,
          );
        }),
      );
      expect(person, (id: 'g-1', email: 'jose@correo.com', name: 'José Pérez'));
      expect(
        sent.url.toString(),
        '${AppConfig.supabaseUrl}/auth/v1/token?grant_type=id_token',
      );
      expect(sent.headers['apikey'], AppConfig.supabasePublishableKey);
      expect(jsonDecode(sent.body), {
        'provider': 'google',
        'id_token': 'token',
        'nonce': 'abc',
      });
    });

    test('un rechazo o una respuesta extraña no identifican a nadie', () async {
      for (final response in [
        http.Response('{"error":"bad"}', 400),
        http.Response('{}', 200),
        http.Response('<html>', 200),
      ]) {
        await expectLater(
          GoogleAuth.verify(
            'token',
            nonce: 'abc',
            client: MockClient((_) async => response),
          ),
          throwsA(isA<AppException>()),
        );
      }
    });
  });

  test('una cuenta de Google se abre otra vez con los mismos datos', () async {
    expect(await accounts.open(ana), isNull);
    final user = await accounts.create(ana);
    final key = DataVault.cipherFor(user.id).keyBytes;
    DataVault.lockAll();

    final again = await accounts.open(ana);
    expect(again?.id, user.id);
    expect(again?.name, 'Ana');
    expect(DataVault.cipherFor(user.id).keyBytes, key);

    // Sin contraseña no se entra con el correo.
    expect(await auth.hasPassword(user.id), isFalse);
    expect(await auth.login(email: ana.email, password: ''), isNull);
    expect(await auth.login(email: ana.email, password: 'nuevodia1'), isNull);
    expect(await auth.checkPassword(userId: user.id, password: ''), isFalse);
  });

  test(
    'crear una contraseña conserva Google y la siguiente la exige',
    () async {
      final user = await accounts.create(ana);
      await auth.changePassword(userId: user.id, newPassword: 'nuevodia2026');
      DataVault.lockAll();

      expect(
        (await auth.login(email: ana.email, password: 'nuevodia2026'))?.id,
        user.id,
      );
      expect((await accounts.open(ana))?.id, user.id);
      await expectLater(
        auth.changePassword(userId: user.id, newPassword: 'otraclave2026'),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        auth.deleteAccount(userId: user.id),
        throwsA(isA<AppException>()),
      );
    },
  );

  test('conectar Google a una cuenta con contraseña', () async {
    final id = await auth.register(
      name: 'Ana',
      email: ana.email,
      password: 'nuevodia2026',
    );
    expect(await accounts.open(ana), isNull);
    expect(await accounts.emailHasAccount(ana.email), isTrue);
    await accounts.link(id, ana);
    DataVault.lockAll();
    expect((await accounts.open(ana))?.id, id);

    // Una cuenta de Google abre una sola cuenta de la app.
    final other = await accounts.create(luis);
    await expectLater(
      accounts.link(other.id, ana),
      throwsA(isA<AppException>()),
    );
  });

  test('si el teléfono pierde el secreto, no se abren los datos', () async {
    final withPassword = await auth.register(
      name: 'Ana',
      email: ana.email,
      password: 'nuevodia2026',
    );
    await accounts.link(withPassword, ana);
    await accounts.create(luis);
    FlutterSecureStorage.setMockInitialValues({});
    DataVault.lockAll();

    // Con contraseña, se vuelve a conectar escribiéndola.
    expect(await accounts.open(ana), isNull);
    await auth.login(email: ana.email, password: 'nuevodia2026');
    await accounts.link(withPassword, ana);
    DataVault.lockAll();
    expect((await accounts.open(ana))?.id, withPassword);
    await expectLater(accounts.open(luis), throwsA(isA<AppException>()));
  });

  test('volver a conectar, incluso a la vez, no pierde la clave', () async {
    final user = await accounts.create(ana);
    await Future.wait([
      accounts.link(user.id, ana),
      accounts.link(user.id, ana),
      accounts.link(user.id, luis),
    ]);
    DataVault.lockAll();
    expect((await accounts.open(luis))?.id, user.id);
    expect(await accounts.open(ana), isNull);
  });

  test(
    'un registro a medias no deja una cuenta que nadie puede abrir',
    () async {
      await expectLater(
        auth.registerWithoutPassword(
          name: 'Ana',
          email: ana.email,
          saveAccess: (_, _, _) => throw StateError('almacén'),
        ),
        throwsStateError,
      );
      expect(await accounts.emailHasAccount(ana.email), isFalse);
    },
  );

  test('borrar la cuenta quita la conexión con Google', () async {
    final user = await accounts.create(ana);
    await auth.deleteAccount(userId: user.id);
    await accounts.forget(user.id);

    expect(await accounts.open(ana), isNull);
    expect(await accounts.emailHasAccount(ana.email), isFalse);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
    final db = await DatabaseHelper.instance.database;
    expect(await db.query('google_links'), isEmpty);
  });

  group('en la app', () {
    late _FakeGoogle google;
    late AppState app;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      google = _FakeGoogle();
      GoogleAuth.instance = google;
      addTearDown(() => GoogleAuth.instance = const GoogleAuth());
      app = AppState();
      await tester.pumpWidget(NuevoDiaApp(state: app));
      await settle(tester);
    }

    Future<void> tapGoogle(WidgetTester tester, {Finder? until}) async {
      await tester.ensureVisible(find.text('Continuar con Google'));
      await tester.tap(find.text('Continuar con Google'));
      await settle(tester, until: until);
    }

    // Un solo recorrido: la base abierta en la zona de una prueba de widgets
    // no se puede cerrar desde la siguiente.
    testWidgets('conectar una cuenta con contraseña; entrar, desbloquear y '
        'borrar una sin contraseña', (tester) async {
      await open(tester);
      // Se registra desde la pantalla para que la base quede en la misma zona
      // de la prueba.
      await tester.tap(find.text('¿No tienes cuenta? Regístrate'));
      await settle(tester);
      for (final (label, text) in [
        ('Nombre', 'Ana'),
        ('Correo electrónico', ana.email),
        ('Contraseña', 'nuevodia2026'),
        ('Repite la contraseña', 'nuevodia2026'),
      ]) {
        await tester.enterText(find.widgetWithText(TextFormField, label), text);
      }
      await tester.ensureVisible(find.text('Crear cuenta'));
      await tester.tap(find.text('Crear cuenta'));
      await settle(tester, until: find.text('¡Hola, Ana!'));
      await settle(tester);
      app.signOut();
      await settle(tester);

      final field = find.widgetWithText(TextField, 'Contraseña de NuevoDia');
      await tapGoogle(tester, until: field);
      await tester.enterText(field, 'equivocada1');
      await tester.tap(find.text('Conectar'));
      await settle(tester);
      expect(find.text('La contraseña no es correcta.'), findsOneWidget);
      expect(app.user, isNull);

      await tapGoogle(tester, until: field);
      await tester.enterText(field, 'nuevodia2026');
      await tester.tap(find.text('Conectar'));
      await settle(tester, until: find.text('¡Hola, Ana!'));
      expect(app.user, isNotNull);
      // Deja terminar las consultas del inicio.
      await settle(tester);
      app.signOut();
      await settle(tester);

      // Cuenta nueva, solo con Google.

      google.person = null;
      await tapGoogle(tester);
      expect(app.user, isNull);

      google.person = luis;
      await tapGoogle(tester, until: find.text('¡Hola, Luis!'));
      expect(app.user?.email, luis.email);

      app.lock();
      await settle(tester, until: find.text('Continuar con Google'));
      expect(find.text('Entrar con contraseña'), findsNothing);
      google.person = ana;
      await tapGoogle(tester);
      expect(app.locked, isTrue);
      expect(find.textContaining('Esa no es la cuenta'), findsOneWidget);
      google.person = luis;
      await tapGoogle(tester);
      expect(app.locked, isFalse);

      await tester.tap(find.byTooltip('Mi perfil'));
      await settle(tester);
      await tester.scrollUntilVisible(
        find.text('Google conectado'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Crear contraseña'), findsOneWidget);
      expect(find.text('Google conectado'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Borrar mi cuenta y mis datos'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Borrar mi cuenta y mis datos'));
      await settle(tester);
      google.person = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Borrar todo'));
      await settle(tester);
      expect(app.user, isNotNull);

      google.person = luis;
      await tester.tap(find.text('Borrar mi cuenta y mis datos'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Borrar todo'));
      await settle(tester);
      expect(app.user, isNull);
      // Queda solo el secreto de la otra cuenta.
      final secrets = await const FlutterSecureStorage().readAll();
      expect(
        secrets.keys.where((k) => k.startsWith('nuevodia_google_')),
        hasLength(1),
      );
    });
  });
}
