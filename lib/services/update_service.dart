import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Versión publicada más nueva que la instalada.
typedef AppUpdate = ({String version, Uri apk});

/// Busca versiones nuevas del APK en GitHub. Solo pregunta cuál es la última:
/// no envía ningún dato del usuario.
class UpdateService {
  UpdateService({this._client, this._installedVersion});

  static const String _repository = 'jkmilo-11/nuevodia';

  final http.Client? _client;
  final String? _installedVersion;

  /// La web se actualiza sola y en iPhone no se instalan APK.
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// `2.1.0` es mayor que `2.0.9`. Un número que no se entiende no cuenta
  /// como nuevo.
  static bool isNewer(String candidate, String installed) {
    List<int>? parse(String version) {
      final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$')
          .firstMatch(version.split('+').first.trim());
      return match == null
          ? null
          : [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
    }

    final a = parse(candidate);
    final b = parse(installed);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  /// Actualización disponible, o `null` si no hay. Lanza un error si no se
  /// pudo consultar (por ejemplo, sin internet).
  Future<AppUpdate?> check() async {
    final client = _client ?? http.Client();
    try {
      final installed =
          _installedVersion ?? (await PackageInfo.fromPlatform()).version;
      final response = await client
          .get(
            Uri.https('api.github.com', '/repos/$_repository/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 8));
      // Todavía no se ha publicado ninguna versión.
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw http.ClientException('GitHub: ${response.statusCode}');
      }
      final release = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      final version = release['tag_name'] as String;
      if (!isNewer(version, installed)) return null;
      // Una versión sin APK todavía no se puede instalar.
      for (final asset in release['assets'] as List) {
        final url = Uri.parse((asset as Map)['browser_download_url'] as String);
        if (url.scheme == 'https' &&
            url.host == 'github.com' &&
            url.path.startsWith('/$_repository/releases/download/') &&
            url.path.endsWith('.apk')) {
          return (version: version.replaceFirst('v', ''), apk: url);
        }
      }
      return null;
    } finally {
      if (_client == null) client.close();
    }
  }
}
