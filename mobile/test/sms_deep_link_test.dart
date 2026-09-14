import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:renier_express/utils/launcher_utils.dart';
import 'package:renier_express/utils/sms_templates.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// RX-O5-TC-09 — the SMS deep link.
///
/// This is a user-initiated compose, not a notification the system sends: the
/// tap hands the handset's own messaging app a recipient and a prefilled body,
/// and a person presses send. So what is worth pinning is the handover — the
/// `sms:` scheme, the number, and a body that survives encoding intact — since
/// a message that arrives mangled is the failure a rider would actually hit.

class _RecordingLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  final List<String> launched = <String>[];

  /// What the platform reports back: false stands for a handset with nothing
  /// registered for `sms:`.
  bool result = true;

  /// Set to throw instead of returning, the way a MissingPluginException does.
  Object? error;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  late _RecordingLauncher launcher;
  late UrlLauncherPlatform original;

  setUp(() {
    original = UrlLauncherPlatform.instance;
    launcher = _RecordingLauncher();
    UrlLauncherPlatform.instance = launcher;
  });

  tearDown(() => UrlLauncherPlatform.instance = original);

  group('buildSmsUri', () {
    test('uses the sms scheme and keeps the PH number as dialled', () {
      expect(
        buildSmsUri('+63 917 123 4567').toString(),
        'sms:+639171234567',
      );
      expect(buildSmsUri('0917 123 4567').toString(), 'sms:09171234567');
    });

    test('carries the body as a query parameter', () {
      final uri = buildSmsUri('+639171234567', body: 'Parcel RX-0001');
      expect(uri.scheme, 'sms');
      expect(uri.path, '+639171234567');
      expect(uri.queryParameters['body'], 'Parcel RX-0001');
    });

    test('omits the query entirely when there is no body', () {
      final uri = buildSmsUri('+639171234567');
      expect(uri.hasQuery, isFalse);
      expect(uri.toString(), isNot(contains('?')));
    });

    test('percent-escapes a body that needs it, without form encoding', () {
      const body =
          'Hi Ana, your parcel RX-0001 & RX-0002 is on its way.\n'
          'Please prepare PHP 1,250.00 – Renier Express';

      final uri = buildSmsUri('+639171234567', body: body);

      // The characters the compose box would otherwise mangle.
      expect(uri.query, contains('%2C')); // comma
      expect(uri.query, contains('%26')); // ampersand
      expect(uri.query, contains('%0A')); // newline
      expect(uri.query, contains('%20')); // space

      // A space must not become "+". Uri(queryParameters:) form-encodes it that
      // way, but an sms: URI is not a form and RFC 5724 readers show the plus
      // literally, so the rider's message would read "Hi+Ana,+your+parcel".
      expect(uri.query.contains('+'), isFalse);

      // The country code's own "+" still belongs to the number.
      expect(uri.path, '+639171234567');

      // And the whole thing round-trips back to the text we meant to send.
      expect(uri.queryParameters['body'], body);
      expect(Uri.parse(uri.toString()).queryParameters['body'], body);
    });
  });

  group('launchSms', () {
    test('hands the platform exactly the URI it built', () async {
      const body = 'Hi Ana, parcel RX-0001 & change for PHP 1,250.00';

      await launchSms('+63 917 123 4567', body: body);

      expect(launcher.launched, hasLength(1));
      expect(
        launcher.launched.single,
        buildSmsUri('+63 917 123 4567', body: body).toString(),
      );
      expect(launcher.launched.single, startsWith('sms:+639171234567?body='));
    });

    test('reports false when no app can handle sms:', () async {
      launcher.result = false;
      expect(await launchSms('+639171234567', body: 'Hi'), isFalse);
    });

    test('reports false rather than throwing when the platform throws',
        () async {
      launcher.error = MissingPluginException('no url_launcher here');
      expect(await launchSms('+639171234567', body: 'Hi'), isFalse);
    });

    test('reports true when the messaging app opened', () async {
      expect(await launchSms('+639171234567', body: 'Hi'), isTrue);
    });
  });

  group('buildRiderSmsBody', () {
    test('a pickup names the rider, the parcel and where it is', () {
      final body = buildRiderSmsBody(
        title: 'Pickup',
        personName: 'Ana Cruz',
        riderName: 'Jun Reyes',
        referenceCode: 'RX-0001',
        address: '12 Kalayaan Ave, Quezon City',
      );

      expect(body, contains('Ana Cruz'));
      expect(body, contains('Jun Reyes'));
      expect(body, contains('RX-0001'));
      expect(body, contains('12 Kalayaan Ave, Quezon City'));
      expect(body, contains('pick up'));
      expect(body, contains('Renier Express'));
    });

    test('a delivery names the parcel and the sender', () {
      final body = buildRiderSmsBody(
        title: 'Delivery',
        personName: 'Ana Cruz',
        riderName: 'Jun Reyes',
        referenceCode: 'RX-0001',
        address: '12 Kalayaan Ave, Quezon City',
        senderName: 'Marco Dizon',
      );

      expect(body, contains('RX-0001'));
      expect(body, contains('from Marco Dizon'));
      expect(body, contains('on its way'));
    });

    test('a COD delivery states the peso amount to prepare', () {
      final body = buildRiderSmsBody(
        title: 'Delivery',
        personName: 'Ana Cruz',
        riderName: 'Jun Reyes',
        referenceCode: 'RX-0001',
        address: '12 Kalayaan Ave, Quezon City',
        codAmount: 1250.5,
      );

      expect(body, contains('PHP 1250.50'));
      expect(body, contains('cash on delivery'));
    });

    test('a prepaid delivery says nothing about cash', () {
      final body = buildRiderSmsBody(
        title: 'Delivery',
        personName: 'Ana Cruz',
        riderName: 'Jun Reyes',
        referenceCode: 'RX-0001',
        address: '12 Kalayaan Ave, Quezon City',
        codAmount: 0,
      );

      expect(body, isNot(contains('cash on delivery')));
      expect(body, isNot(contains('PHP')));
    });

    test('the built body survives the URI round trip unchanged', () {
      final body = buildRiderSmsBody(
        title: 'Delivery',
        personName: 'Ana Cruz',
        riderName: 'Jun Reyes',
        referenceCode: 'RX-0001',
        address: '12 Kalayaan Ave, Quezon City',
        senderName: 'Marco Dizon',
        codAmount: 1250.5,
      );

      final uri = buildSmsUri('+63 917 123 4567', body: body);
      expect(Uri.parse(uri.toString()).queryParameters['body'], body);
    });
  });
}
