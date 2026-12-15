import 'package:flutter/services.dart';

import 'file_saver.dart';

Future<FileSaveResult> saveTextFile(String fileName, String content) async {
  await Clipboard.setData(ClipboardData(text: content));
  return FileSaveResult.copiedToClipboard;
}
