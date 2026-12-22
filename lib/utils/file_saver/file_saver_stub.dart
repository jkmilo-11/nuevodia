import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'file_saver.dart';
import 'pick_text_file.dart';

const String _folder = 'respaldo';

Future<FileSaveResult> saveTextFile(
  String fileName,
  String content, {
  required String subject,
}) async {
  final folder = Directory('${(await getTemporaryDirectory()).path}/$_folder');
  await folder.create(recursive: true);
  final file = File('${folder.path}/$fileName');
  // El BOM hace que Excel abra el CSV con tildes y eñes correctas.
  await file.writeAsString('\uFEFF$content', flush: true);
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'text/csv')],
      subject: subject,
      title: subject,
    ),
  );
  return result.status == ShareResultStatus.dismissed
      ? FileSaveResult.cancelled
      : FileSaveResult.shared;
}

Future<String?> pickTextFile({required int maxBytes}) async {
  // Sin filtro por tipo: muchas apps de correo guardan el CSV con un tipo
  // genérico y el selector no dejaría elegirlo.
  final file = await openFile();
  if (file == null) return null;
  try {
    return await readTextFile(file, maxBytes: maxBytes);
  } finally {
    // En Android el selector entrega una copia en la carpeta temporal.
    final temporary = (await getTemporaryDirectory()).path;
    if (file.path.startsWith('$temporary/')) {
      try {
        await File(file.path).delete();
      } catch (_) {}
    }
  }
}

Future<void> deleteTemporaryFiles() async {
  try {
    final temporary = (await getTemporaryDirectory()).path;
    // `share_plus` guarda su propia copia en una carpeta con su nombre.
    for (final name in [_folder, 'share_plus']) {
      final folder = Directory('$temporary/$name');
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  } catch (_) {
    // Se vuelve a intentar la próxima vez que se abra la app.
  }
}
