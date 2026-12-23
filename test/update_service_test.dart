import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nuevodia/services/update_service.dart';

void main() {
  const apk =
      'https://github.com/jkmilo-11/nuevodia/releases/download/v2.2.0/app.apk';

  Future<AppUpdate?> check({
    String tag = 'v2.2.0',
    List<String> files = const [apk],
    int status = 200,
  }) => UpdateService(
    installedVersion: '2.1.0',
    client: MockClient(
      (_) async => http.Response(
        jsonEncode({
          'tag_name': tag,
          'assets': [
            for (final file in files) {'browser_download_url': file},
          ],
        }),
        status,
      ),
    ),
  ).check();

  test('compara versiones por número, no por texto', () {
    expect(UpdateService.isNewer('v2.10.0', '2.9.0'), isTrue);
    expect(UpdateService.isNewer('2.1.0', '2.1.0'), isFalse);
    expect(UpdateService.isNewer('2.0.9', '2.1.0'), isFalse);
    expect(UpdateService.isNewer('beta', '2.1.0'), isFalse);
  });

  test('avisa solo si hay un APK más nuevo en el repositorio', () async {
    final update = await check();
    expect(update?.version, '2.2.0');
    expect(update?.apk.toString(), apk);

    expect(await check(tag: 'v2.1.0'), isNull);
    expect(await check(files: []), isNull);
    expect(await check(files: ['https://otro.com/app.apk']), isNull);
  });

  test('distingue no tener versiones de no poder consultar', () async {
    expect(await check(status: 404), isNull);
    expect(check(status: 403), throwsA(anything));
    final offline = UpdateService(
      installedVersion: '2.1.0',
      client: MockClient((_) => throw http.ClientException('sin red')),
    );
    expect(offline.check(), throwsA(anything));
  });
}
