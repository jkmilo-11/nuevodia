import 'dart:convert';
import 'dart:typed_data';

import '../external_activity.dart';
import 'file_saver_stub.dart'
    if (dart.library.js_interop) 'file_saver_web.dart'
    as impl;

/// Todo pasa por [ExternalActivity]: enviar o elegir un archivo abre otra
/// app y no debe bloquear esta.

/// Resultado de entregar un archivo de texto al usuario.
enum FileSaveResult {
  /// Se descargó como archivo (web).
  downloaded,

  /// Se abrió el menú para enviarlo por correo o guardarlo (teléfono).
  shared,

  /// El usuario cerró el menú sin enviarlo.
  cancelled,
}

/// Entrega un archivo al usuario: en web lo descarga como [fileName]; en el
/// teléfono abre el menú para enviarlo por correo, con [subject] de asunto.
Future<FileSaveResult> saveFile(
  String fileName,
  Uint8List bytes, {
  required String mimeType,
  required String subject,
}) => ExternalActivity.run(
  () => impl.saveFile(fileName, bytes, mimeType: mimeType, subject: subject),
);

/// Entrega un CSV. El BOM hace que Excel lo abra con tildes y eñes
/// correctas.
Future<FileSaveResult> saveCsvFile(
  String fileName,
  String content, {
  required String subject,
}) => saveFile(
  fileName,
  utf8.encode('\uFEFF$content'),
  mimeType: 'text/csv',
  subject: subject,
);

/// Contenido del archivo que elija el usuario, o `null` si cancela. Lanza
/// una `AppException` si pesa más de [maxBytes] o no es texto.
Future<String?> pickTextFile({required int maxBytes}) =>
    ExternalActivity.run(() => impl.pickTextFile(maxBytes: maxBytes));

/// Borra las copias sin cifrar que quedan al enviar o abrir un respaldo.
Future<void> deleteTemporaryFiles() => impl.deleteTemporaryFiles();
