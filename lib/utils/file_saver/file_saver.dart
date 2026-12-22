import 'file_saver_stub.dart'
    if (dart.library.js_interop) 'file_saver_web.dart'
    as impl;

/// Resultado de entregar un archivo de texto al usuario.
enum FileSaveResult {
  /// Se descargó como archivo (web).
  downloaded,

  /// Se abrió el menú para enviarlo por correo o guardarlo (teléfono).
  shared,

  /// El usuario cerró el menú sin enviarlo.
  cancelled,
}

/// Entrega [content] al usuario: en web lo descarga como [fileName]; en el
/// teléfono abre el menú para enviarlo por correo, con [subject] de asunto.
Future<FileSaveResult> saveTextFile(
  String fileName,
  String content, {
  required String subject,
}) => impl.saveTextFile(fileName, content, subject: subject);

/// Contenido del archivo que elija el usuario, o `null` si cancela. Lanza
/// una `AppException` si pesa más de [maxBytes] o no es texto.
Future<String?> pickTextFile({required int maxBytes}) =>
    impl.pickTextFile(maxBytes: maxBytes);

/// Borra las copias sin cifrar que quedan al enviar o abrir un respaldo.
Future<void> deleteTemporaryFiles() => impl.deleteTemporaryFiles();
