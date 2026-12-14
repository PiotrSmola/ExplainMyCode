import 'dart:io';

import 'package:flutter/services.dart';

/// Loads Roboto, the font of the theme on Android, for tests that measure
/// text. Without it every glyph is a square of the test font, much wider
/// than real text.
Future<void> loadRoboto() async {
  final fonts =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final name in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf']) {
    final bytes = File('$fonts/$name').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
