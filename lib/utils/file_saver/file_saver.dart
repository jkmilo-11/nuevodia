import 'file_saver_stub.dart'
    if (dart.library.js_interop) 'file_saver_web.dart'
    as impl;

/// Resultado de entregar un archivo de texto al usuario.
enum FileSaveResult {
  /// Se descargó como archivo (web).
  downloaded,

  /// Se copió al portapapeles (plataformas sin descarga directa).
  copiedToClipboard,
}

/// Entrega [content] al usuario: en web lo descarga como [fileName]; en
/// las demás plataformas lo copia al portapapeles.
Future<FileSaveResult> saveTextFile(String fileName, String content) =>
    impl.saveTextFile(fileName, content);
