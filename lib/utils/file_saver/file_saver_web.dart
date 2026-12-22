import 'dart:convert';
import 'dart:js_interop';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;

import 'file_saver.dart';
import 'pick_text_file.dart';

Future<FileSaveResult> saveTextFile(
  String fileName,
  String content, {
  required String subject,
}) async {
  // El BOM hace que Excel abra el CSV con tildes y eñes correctas.
  final bytes = utf8.encode('﻿$content');
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
  );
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
