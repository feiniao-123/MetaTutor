import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:metatutor/provider.dart';

// Run only with the Windows desktop runner and a throwaway configuration.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final tmp = Directory.systemTemp.createTempSync('metatutor_crypt');
  final file = File('${tmp.path}/test.dat');
  final c = ProviderConfig(
    'https://example.invalid/v1',
    'sample',
    'placeholder-${DateTime.now().microsecondsSinceEpoch}',
    responses: true,
  );
  int status = 1;
  try {
    await c.save(file);
    final saved = await ProviderConfig.load(file);
    if (saved?.key == c.key &&
        saved?.endpoint == c.endpoint &&
        !String.fromCharCodes(file.readAsBytesSync()).contains(c.key)) {
      status = 0;
    }
  } finally {
    if (file.existsSync()) file.deleteSync();
    tmp.deleteSync();
    exit(status);
  }
}
