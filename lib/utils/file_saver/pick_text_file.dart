import 'dart:convert';

import 'package:file_selector/file_selector.dart';

import '../app_exception.dart';

/// Texto de [file]. Excel puede guardar el CSV en Latin-1 en vez de UTF-8.
Future<String> readTextFile(XFile file, {required int maxBytes}) async {
  if (await file.length() > maxBytes) {
    throw const AppException('El archivo es demasiado grande.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.contains(0)) {
    throw const AppException('El archivo no es un CSV.');
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}
