import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pickup test photo decodes to a non-empty JPEG', () async {
    // Read the private production constant so the test exercises the exact
    // payload used by the button without exposing a test-only public API.
    final source = File(
      'lib/screens/rider/pickup_proof_screen.dart',
    ).readAsStringSync();
    final match = RegExp(
      r"const _testPhotoJpegBase64\s*=\s*'([^']+)';",
    ).firstMatch(source);
    expect(match, isNotNull);
    final bytes = base64Decode(match!.group(1)!);
    expect(bytes.length, lessThanOrEqualTo(3072));
    expect(bytes.take(2), [0xff, 0xd8]);
    expect(bytes.skip(bytes.length - 2), [0xff, 0xd9]);

    final codec = await ui.instantiateImageCodec(bytes);
    addTearDown(codec.dispose);
    final frame = await codec.getNextFrame();
    addTearDown(frame.image.dispose);
    expect(frame.image.width, greaterThan(0));
    expect(frame.image.height, greaterThan(0));
  });
}
