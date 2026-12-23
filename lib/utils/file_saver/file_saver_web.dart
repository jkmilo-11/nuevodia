import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;

import 'file_saver.dart';
import 'pick_text_file.dart';

Future<FileSaveResult> saveFile(
  String fileName,
  Uint8List bytes, {
  required String mimeType,
  required String subject,
}) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body!.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return FileSaveResult.downloaded;
}

Future<String?> pickTextFile({required int maxBytes}) async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'CSV', extensions: ['csv'], mimeTypes: ['text/csv']),
    ],
  );
  return file == null ? null : readTextFile(file, maxBytes: maxBytes);
}

/// En la web no quedan copias: la descarga la guarda el navegador.
Future<void> deleteTemporaryFiles() async {}
