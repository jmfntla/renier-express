import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Supply local app fonts through the asset channel so paint assertions use
/// real glyph metrics and never depend on Google Fonts network requests.
Future<void> installFormTestFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final fonts = <String, ByteData>{};
  for (final family in ['BeVietnamPro', 'PlusJakartaSans']) {
    final filename = family == 'BeVietnamPro'
        ? 'BeVietnamPro-Regular.ttf'
        : 'PlusJakartaSans.ttf';
    final bytes = await File('test/fixtures/fonts/$filename').readAsBytes();
    fonts[family] = ByteData.sublistView(bytes);
  }
  const variants = [
    'Thin',
    'ExtraLight',
    'Light',
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
    'Black',
  ];
  final assets = <String, ByteData>{
    for (final family in fonts.keys)
      for (final variant in variants)
        'test-fonts/$family-$variant.ttf': fonts[family]!,
  };
  final manifest = const StandardMessageCodec().encodeMessage({
    for (final asset in assets.keys)
      asset: [
        {'asset': asset},
      ],
  });
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final name = const StringCodec().decodeMessage(message);
        if (name == 'AssetManifest.bin') return manifest;
        return assets[name];
      });
}
