import 'package:flutter/foundation.dart';

import 'pbkdf2.dart';

Future<List<int>> pbkdf2Sha256(String password, String salt, int iterations) =>
    compute(_run, (password, salt, iterations));

List<int> _run((String, String, int) args) =>
    pbkdf2Sha256Dart(args.$1, args.$2, args.$3);
