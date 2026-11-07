import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
// ignore: lines_longer_than_80_chars
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:renier_express/config/legal.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/common/terms_update_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/form_test_fonts.dart';
import 'support/semantics_assertions.dart';

class _Session extends SessionNotifier {
  _Session(String version, super.repo, super.ref) {
    state = SessionUser(
      id: 'test-id', fullName: 'Test User', email: 'test@example.test',
      role: UserRole.member, registrationStatus: RegistrationStatus.pending,
      isActive: true, termsAcceptanceRequired: true,
      currentTermsVersion: version,
    );
  }
}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  _Launcher({this.result = true});
  final bool result;
  String? launched;
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched = url;
    return result;
  }
}

Future<void> _mount(
  WidgetTester tester,
  String version, {
  double scale = 1,
}) async {
  final repo = BackendRepository(ApiClient());
  await tester.pumpWidget(ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith((ref) => _Session(version, repo, ref)),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: const TermsUpdateScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(installFormTestFonts);
  setUp(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final needsUpdate in [false, true]) {
    final version = needsUpdate ? '2026-12-01' : kCurrentTermsVersion;
    testWidgets('terms publishes ids in update mode $needsUpdate', (
      tester,
    ) async {
      await _mount(tester, version);
      expectPublished(tester, TestKeys.termsUpdateSignOut);
      if (needsUpdate) {
        expectPublished(tester, TestKeys.termsUpdateDownload);
        expect(find.text('I accept'), findsNothing);
        expect(find.text(
          'A newer version of the app is needed to review the updated terms.',
        ), findsOneWidget);
      } else {
        expectPublished(tester, TestKeys.termsUpdateAccept);
        expectPublished(tester, TestKeys.termsUpdateTerms);
        expectPublished(tester, TestKeys.termsUpdatePrivacy);
        expect(find.text('Get the update'), findsNothing);
      }
      expectNoDuplicateIdentifiers(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('terms buttons remain reachable at 2x in mode $needsUpdate', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await _mount(tester, version, scale: 2);
      for (final key in [
        needsUpdate ? TestKeys.termsUpdateDownload : TestKeys.termsUpdateAccept,
        TestKeys.termsUpdateSignOut,
      ]) {
        final button = find.byKey(key);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Get the update opens the existing Android download page', (
    tester,
  ) async {
    final original = UrlLauncherPlatform.instance;
    final launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = original);
    await _mount(tester, '2026-12-01');
    await tester.tap(find.byKey(TestKeys.termsUpdateDownload));
    await tester.pumpAndSettle();
    expect(launcher.launched, kAppDownloadUrl);
  });

  testWidgets('Get the update explains when the page cannot open', (
    tester,
  ) async {
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = _Launcher(result: false);
    addTearDown(() => UrlLauncherPlatform.instance = original);
    await _mount(tester, '2026-12-01');
    await tester.tap(find.byKey(TestKeys.termsUpdateDownload));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not open the download page. Visit $kAppDownloadUrl'),
      findsOneWidget,
    );
  });
}
