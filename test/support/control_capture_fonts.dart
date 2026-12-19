import 'dart:io';

import 'package:flutter/services.dart';

/// Use Flutter's test asset even if a Windows release build is present.
Future<void> loadControlIcons() async {
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> loadWorkbenchPreviewFonts() async {
  await loadControlIcons();
  final text = File(r'C:\Windows\Fonts\msyh.ttc');
  if (Platform.isWindows && await text.exists()) {
    final font = FontLoader('Segoe UI')
      ..addFont(text.readAsBytes().then(ByteData.sublistView));
    await font.load();
  }
}
