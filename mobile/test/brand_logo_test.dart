import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/design_tokens.dart';
import 'package:renier_express/services/push_notifications.dart';
import 'package:renier_express/widgets/app_ui.dart';

import 'support/form_test_fonts.dart';
import 'support/text_fit.dart';

const _manifestPath = 'android/app/src/main/AndroidManifest.xml';
const _pushServicePath = 'lib/services/push_notifications.dart';

/// Width and height from a PNG's IHDR chunk.
(int, int) _pngSize(File file) {
  final header = ByteData.sublistView(file.readAsBytesSync());
  return (header.getUint32(16), header.getUint32(20));
}

Widget _host(Widget child, {double textScale = 1}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(393, 852),
        textScaler: TextScaler.linear(textScale),
      ),
      // A real constraint: the test surface itself is 800 wide.
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 393, child: child),
        ),
      ),
    ),
  );
}

void main() {
  setUp(installFormTestFonts);

  testWidgets('wordmark uses the pin asset', (tester) async {
    await tester.pumpWidget(_host(const WordmarkLogo()));

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, BrandPin.asset);
    expect(image.excludeFromSemantics, isTrue);
    expect(find.byIcon(Icons.electric_moped_rounded), findsNothing);
  });

  testWidgets('greeting header pin fits at 1.3 text scale', (tester) async {
    await tester.pumpWidget(
      _host(
        const GreetingHeader(
          eyebrow: 'Renier Express',
          greeting: 'Good morning, Justinn',
          name: 'Justinn Fontanilla',
        ),
        textScale: 1.3,
      ),
    );
    await settleWithFonts(tester);

    expect(tester.takeException(), isNull);
    final pin = tester.getRect(find.byType(BrandPin));
    final eyebrow = tester.getRect(find.text('Renier Express'));
    final greeting = tester.getRect(find.text('Good morning, Justinn'));

    expect(pin.height, 18);
    expect(pin.center.dy, closeTo(eyebrow.center.dy, 0.5));
    // At this scale the two lines of text alone pass the 44pt avatar. The pin
    // has to stay inside what they already need, or inside the avatar row when
    // the text is smaller.
    final textHeight = eyebrow.height + greeting.height;
    final blockHeight = greeting.bottom - math.min(pin.top, eyebrow.top);
    expect(blockHeight, lessThanOrEqualTo(math.max(44, textHeight)));
  });

  testWidgets('top bar leading keeps left alignment', (tester) async {
    await tester.pumpWidget(
      _host(
        const AppTopBar(
          leading: SizedBox(key: Key('leading'), width: 26, height: 36),
          title: 'Short',
          subtitle: 'A much longer subtitle underneath',
        ),
      ),
    );

    final textStart =
        tester.getTopRight(find.byKey(const Key('leading'))).dx + AppSpacing.sm;
    expect(tester.getTopLeft(find.text('Short')).dx, textStart);
    expect(
      tester.getTopLeft(find.text('A much longer subtitle underneath')).dx,
      textStart,
    );
  });

  testWidgets('top bar title survives a logo and an action at 1.3', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const AppTopBar(
          leading: BrandPin(height: 36),
          title: 'Account Suspended',
          subtitle: 'Justinn Fontanilla',
          // Sign Out's width at this text scale.
          actions: [SizedBox(width: 110, height: 40)],
        ),
        textScale: 1.3,
      ),
    );
    await settleWithFonts(tester);

    final title = find.text('Account Suspended');
    expect(tester.takeException(), isNull);
    // Two full lines of 20pt at 1.3: wrapped, not cut off with an ellipsis.
    expect(tester.getSize(title).height, closeTo(2 * 20 * 1.3 * 1.2, 1));
  });

  test('brand assets exist at every density', () {
    for (final name in ['logo_pin.png', 'logo_full.png']) {
      final base = _pngSize(File('assets/brand/$name'));
      for (final (dir, scale) in [('2.0x', 2), ('3.0x', 3)]) {
        final (width, height) = _pngSize(File('assets/brand/$dir/$name'));
        expect(width, closeTo(base.$1 * scale, scale), reason: '$dir/$name');
        expect(height, closeTo(base.$2 * scale, scale), reason: '$dir/$name');
      }
    }

    const iconSizes = {
      'mdpi': 24,
      'hdpi': 36,
      'xhdpi': 48,
      'xxhdpi': 72,
      'xxxhdpi': 96,
    };
    iconSizes.forEach((density, size) {
      final icon = File(
        'android/app/src/main/res/drawable-$density/ic_notification.png',
      );
      expect(_pngSize(icon), (size, size), reason: density);
    });
  });

  test('notification icon is the silhouette everywhere', () {
    expect(PushNotifications.notificationIcon, '@drawable/ic_notification');

    final service = File(_pushServicePath).readAsStringSync();
    expect(service, isNot(contains('ic_launcher')));
    expect(
      RegExp(
        r'AndroidInitializationSettings\(notificationIcon\)',
      ).hasMatch(service),
      isTrue,
    );
    expect(RegExp(r'icon: notificationIcon,').hasMatch(service), isTrue);
    // The manifest accent only reaches background messages.
    expect(service, contains('color: AppColors.primary'));

    expect(
      RegExp(
        r'default_notification_icon"\s+android:resource="@drawable/ic_notification"',
      ).hasMatch(File(_manifestPath).readAsStringSync()),
      isTrue,
    );
  });
}
