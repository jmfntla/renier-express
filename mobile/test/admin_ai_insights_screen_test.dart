import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_ai_insights_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/form_test_fonts.dart';

class _StubRepository extends BackendRepository {
  _StubRepository({
    this.prophetPhase = 'active',
    this.stubForecast,
    this.retrainResult,
    this.missingMetrics = false,
    this.failRetrain = false,
  }) : super(ApiClient());

  final String prophetPhase;
  final bool missingMetrics;
  final bool failRetrain;
  final ForecastSummary? stubForecast;
  final Completer<Map<String, dynamic>>? retrainResult;
  int retrainCalls = 0;
  final statusRefreshes = <bool>[];
  final forecastRefreshes = <bool>[];

  @override
  Future<AiStatusSummary> aiStatus(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    statusRefreshes.add(forceRefresh);
    return AiStatusSummary(
      trainingDataCount: 6806,
      daysCollected: 90,
      forecastStatus: prophetPhase,
      prophetEnabled: true,
      prophetPhase: prophetPhase,
      prophetDaysCollected: 90,
      prophetLastRetrain: '2026-10-02T08:00:00Z',
      prophetMae: missingMetrics ? null : 2.5,
      prophetMape: missingMetrics ? null : 0.12,
      xgboostEnabled: true,
      xgboostPhase: 'active',
      xgboostDeliveriesCollected: 6806,
      xgboostLastRetrain: '2026-10-02T08:00:00Z',
      xgboostMae: missingMetrics ? null : 8.5,
      xgboostWithin30: missingMetrics ? null : 0.94,
    );
  }

  @override
  Future<ForecastSummary> forecast(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    forecastRefreshes.add(forceRefresh);
    return stubForecast ??
        ForecastSummary(
          available: true,
          // Exercise cached data too: cache metadata must not reach the UI.
          stale: true,
          days: List.generate(
            14,
            (i) => ForecastDay(
              date: '2026-10-${(i + 3).toString().padLeft(2, '0')}',
              predictedBookings: 20 + i.toDouble(),
              lower: 15 + i.toDouble(),
              upper: 30 + i.toDouble(),
            ),
          ),
        );
  }

  @override
  Future<Map<String, dynamic>> retrainModels(
    String accessToken, {
    String target = 'all',
  }) async {
    retrainCalls++;
    if (failRetrain) throw Exception('');
    return retrainResult?.future ?? <String, dynamic>{};
  }
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      email: 'admin@renierexpress.local',
      fullName: 'Renier Admin',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
    );
  }
}

Future<void> _pumpInsights(
  WidgetTester tester,
  _StubRepository repo, {
  double width = 600,
}) async {
  // Keep the entire 14-day chart and old body action in the viewport so the
  // absence checks also cover content below the first phone-sized screen.
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _FakeSessionNotifier(repo, ref)),
      ],
      child: const MaterialApp(home: AdminAiInsightsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

// Check substrings across all rendered text: engineering details can hide
// inside longer labels, so exact text matching would miss regressions.
bool _containsEngineeringDetail(Widget widget) {
  final text = widget is Text ? widget.data ?? '' : '';
  return const [
    'Prophet',
    'XGBoost',
    'MAE',
    'Trained on',
    'Last retrained',
    '(cached)',
    'Expected deliveries',
  ].any(text.contains);
}

Future<void> _selectRetrain(WidgetTester tester) async {
  final menu = find.byTooltip('More options');
  expect(
    find.ancestor(of: menu, matching: find.byType(AppBar)),
    findsOneWidget,
  );
  await tester.tap(menu);
  await tester.pumpAndSettle();
  expect(find.text('Update predictions'), findsOneWidget);
  await tester.tap(find.text('Update predictions'));
}

void main() {
  setUpAll(installFormTestFonts);
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('AdminAiInsightsScreen', () {
    testWidgets('hides model names and internals', (tester) async {
      await _pumpInsights(tester, _StubRepository());

      expect(find.byWidgetPredicate(_containsEngineeringDetail), findsNothing);
    });

    testWidgets('names an in-progress prediction update plainly', (tester) async {
      await _pumpInsights(tester, _StubRepository(prophetPhase: 'training'));
      expect(find.text('Updating...'), findsOneWidget);
    });

    testWidgets('shows plain insights', (tester) async {
      await _pumpInsights(tester, _StubRepository(), width: 412);

      expect(find.text('Booking predictions'), findsOneWidget);
      expect(find.text('Predictions'), findsOneWidget);
      expect(find.text('Estimated delivery time'), findsOneWidget);
      expect(find.text('Ready'), findsNWidgets(2));
      expect(find.text('Typical miss'), findsNWidgets(2));
      expect(find.text('2.5 bookings/day'), findsOneWidget);
      expect(find.textContaining('12%'), findsOneWidget);
      expect(find.text('8.5 min'), findsOneWidget);
      expect(find.text('94%'), findsOneWidget);
      expect(find.text('Predicted bookings, next 14 days'), findsOneWidget);
      expect(
        find.text(
          'Predictions learn from past bookings. Update them after a busy period.',
        ),
        findsOneWidget,
      );
      expect(find.text('Typical miss (%)'), findsOneWidget);
      expect(find.text('Within 30 minutes'), findsOneWidget);
      expect(
        find.text(
          'Average difference between estimated and actual delivery time.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Share of estimates that were 30 minutes or less off.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Average difference between predicted and actual bookings per day.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          "The same difference as a share of that day's bookings, on days that had bookings.",
        ),
        findsOneWidget,
      );
      expect(find.text('Bar: predicted bookings'), findsOneWidget);
      expect(
        find.text('Pale bar: upper end of the predicted range'),
        findsOneWidget,
      );
      // Every day retains its demand bar and upper capacity band.
      expect(find.byType(FractionallySizedBox), findsNWidgets(28));
      expect(find.text('Oct 3'), findsOneWidget);
      expect(find.text('Oct 16'), findsOneWidget);
    });

    testWidgets('inactive model shows pill only', (tester) async {
      await _pumpInsights(tester, _StubRepository(prophetPhase: 'unavailable'));

      expect(find.text('Not available'), findsOneWidget);
      expect(
        find.text('Not available yet - update predictions to calculate it.'),
        findsOneWidget,
      );
      expect(find.textContaining('standard estimate'), findsNothing);
      // Even retained accuracy data must not imply an inactive prediction
      // is live. The card has its status and placeholders only.
      expect(find.text('2.5 bookings/day'), findsNothing);
      expect(find.textContaining('12%'), findsNothing);
      expect(find.text(String.fromCharCode(0x2014)), findsNWidgets(2));
      expect(find.text('8.5 min'), findsOneWidget);
    });

    testWidgets('retrain lives in the app-bar menu', (tester) async {
      final repo = _StubRepository();
      await _pumpInsights(tester, repo);

      expect(find.text('Retrain Models'), findsNothing);
      expect(find.text('Update predictions'), findsNothing);
      await _selectRetrain(tester);
      await tester.pumpAndSettle();

      expect(repo.retrainCalls, 1);
      expect(repo.statusRefreshes, [false, true]);
      expect(repo.forecastRefreshes, [false, true]);
      expect(
        find.text('Predictions updated with the latest bookings.'),
        findsOneWidget,
      );
    });

    testWidgets('shows progress while retraining', (tester) async {
      final result = Completer<Map<String, dynamic>>();
      final repo = _StubRepository(retrainResult: result);
      await _pumpInsights(tester, repo);

      await _selectRetrain(tester);
      // A pending request keeps the spinner running; do not pumpAndSettle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(repo.retrainCalls, 1);
      expect(
        find.text('Updating predictions. This can take a few minutes.'),
        findsOneWidget,
      );
      expect(find.byTooltip('More options'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );

      result.complete({});
      await tester.pumpAndSettle();
      expect(find.byTooltip('More options'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('missing metrics explain each card once', (tester) async {
      await _pumpInsights(tester, _StubRepository(missingMetrics: true));
      expect(
        find.text('Not available yet - update predictions to calculate it.'),
        findsNWidgets(2),
      );
      expect(find.text(String.fromCharCode(0x2014)), findsNWidgets(4));
    });

    testWidgets('active available metrics do not show missing notice', (
      tester,
    ) async {
      await _pumpInsights(tester, _StubRepository());
      expect(
        find.text('Not available yet - update predictions to calculate it.'),
        findsNothing,
      );
    });

    testWidgets('failed update uses the predictions fallback', (tester) async {
      await _pumpInsights(tester, _StubRepository(failRetrain: true));
      await _selectRetrain(tester);
      await tester.pumpAndSettle();
      expect(
        find.text("We couldn't update predictions. Try again later."),
        findsOneWidget,
      );
      expect(
        find.text('Predictions updated with the latest bookings.'),
        findsNothing,
      );
      expect(
        find.text('Updating predictions. This can take a few minutes.'),
        findsNothing,
      );
    });

    testWidgets('uses plain forecast empty-state copy', (tester) async {
      await _pumpInsights(
        tester,
        _StubRepository(
          stubForecast: const ForecastSummary(available: false, days: []),
        ),
      );

      expect(find.text('Predictions not ready yet'), findsOneWidget);
      expect(find.text('Pull down to refresh.'), findsOneWidget);
      expect(find.textContaining('demand model'), findsNothing);
      expect(find.byType(FractionallySizedBox), findsNothing);
    });
  });
}
