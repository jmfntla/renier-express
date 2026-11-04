import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Supply local app fonts through the asset channel so paint assertions use
/// real glyph metrics and never depend on Google Fonts network requests.
///
/// This handler replaces the one `flutter test` installs, so anything it does
/// not answer fails to load. The brand images are served from their real files
/// for that reason: a screen with the logo has to render here as it does in the
/// app.
Future<void> installFormTestFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final fonts = <String, ByteData>{};
  final bytes = await File('test/fixtures/fonts/Geist.ttf').readAsBytes();
  fonts['Geist'] = ByteData.sublistView(bytes);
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
  final brandAssets = await _readBrandAssets();
  assets.addAll(brandAssets);
  final manifest = const StandardMessageCodec().encodeMessage({
    for (final asset in assets.keys)
      if (!brandAssets.containsKey(asset))
        asset: [
          {'asset': asset},
        ],
    ..._brandManifest(brandAssets.keys),
  });
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final name = const StringCodec().decodeMessage(message);
        if (name == 'AssetManifest.bin') return manifest;
        return assets[name];
      });
}

const _brandDir = 'assets/brand';

Future<Map<String, ByteData>> _readBrandAssets() async {
  return {
    await for (final entity in Directory(_brandDir).list(recursive: true))
      if (entity is File)
        entity.path: ByteData.sublistView(await entity.readAsBytes()),
  };
}

/// Groups `2.0x/` and `3.0x/` files under their 1x name, the way the real
/// manifest does, so `Image.asset` picks a variant by device pixel ratio.
Map<String, List<Map<String, Object>>> _brandManifest(Iterable<String> paths) {
  final density = RegExp('^$_brandDir/(\\d\\.\\d)x/(.+)\$');
  final manifest = <String, List<Map<String, Object>>>{};
  for (final path in paths) {
    final variant = density.firstMatch(path);
    final main = variant == null ? path : '$_brandDir/${variant.group(2)}';
    manifest.putIfAbsent(main, () => []).add({
      'asset': path,
      if (variant != null) 'dpr': double.parse(variant.group(1)!),
    });
  }
  return manifest;
}
