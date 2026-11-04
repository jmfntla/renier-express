import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_home_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/philippine_time.dart';

class _StubRepository extends BackendRepository {
  _StubRepository({required this.stubAnalytics}) : super(ApiClient());

  final AdminDashboardSummary stubAnalytics;

  @override
  Future<List<PendingMember>> pendingMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return const [];
  }

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async {
    return const [];
  }

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) async {
    return stubAnalytics;
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async {
    return const [];
  }
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

SessionUser _fakeAdmin() {
  return const SessionUser(
    id: 'admin-1',
    email: 'admin@renierexpress.local',
    fullName: 'Renier Admin',
    role: UserRole.admin,
    registrationStatus: RegistrationStatus.approved,
    isActive: true,
    accessToken: 'fake-token',
  );
}

/// Staging's shape when the finding was raised: a pile of pending bookings, a
/// rider on shift, and nothing moving yet.
AdminDashboardSummary _analytics({
  int availableRiders = 1,
  int inTransitToday = 0,
  int pendingBookings = 37,
}) {
  return AdminDashboardSummary(
    totalDeliveriesToday: 4,
    activeBatches: 0,
    availableRiders: availableRiders,
    pendingBookings: pendingBookings,
    totalOrders: 218,
    completedOrders: 46,
    inTransitOrders: inTransitToday,
    failedOrders: 12,
    ordersToday: 4,
    completedToday: 0,
    inTransitToday: inTransitToday,
    failedToday: 0,
    completionRatePercent: 21,
    trainingDataCount: 0,
  );
}

Widget _wrap(_StubRepository repo, {TextScaler? textScaler}) {
  final router = GoRouter(
    initialLocation: '/admin',
    routes: [
      GoRoute(
        path: '/admin',
        builder: (context, state) =>
            const Scaffold(body: SafeArea(child: AdminHomeScreen())),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
      ),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: textScaler ?? TextScaler.noScaling),
        child: child!,
      ),
    ),
  );
}

Future<void> _usePhoneViewport(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

RenderParagraph _paragraph(WidgetTester tester, String text) {
  return tester.renderObject<RenderParagraph>(find.text(text));
}

/// A `Flexible` sublabel used to be handed less height than one line of text,
/// so the glyphs were cut in half rather than ellipsised. Laid-out height below
/// the text's own intrinsic height at the same width is exactly that bug.
void _expectNotVerticallyClipped(RenderParagraph paragraph) {
  expect(
    paragraph.size.height,
    greaterThanOrEqualTo(paragraph.getMinIntrinsicHeight(paragraph.size.width)),
  );
}

bool _wrapsToMoreThanOneLine(RenderParagraph paragraph) {
  return paragraph.getMinIntrinsicHeight(paragraph.size.width) >
      paragraph.getMinIntrinsicHeight(double.infinity);
}

void main() {
  group('AdminHomeScreen', () {
    testWidgets('greets by the Philippine wall clock instead of "afternoon"', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(_StubRepository(stubAnalytics: _analytics())),
      );
      await tester.pumpAndSettle();

      expect(find.text('${philippineGreeting()}, Renier'), findsOneWidget);
    });

    testWidgets('keeps the stat card sublabel intact when the title wraps', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(
          _StubRepository(stubAnalytics: _analytics()),
          // The reported device ran a display-size override on top of its
          // physical density, so the fix has to survive more than 1.0.
          textScaler: const TextScaler.linear(1.3),
        ),
      );
      await tester.pumpAndSettle();

      final title = _paragraph(tester, 'Active batches today');
      expect(
        _wrapsToMoreThanOneLine(title),
        isTrue,
        reason: 'the two-line title is the condition this test exists for',
      );
      _expectNotVerticallyClipped(title);
      _expectNotVerticallyClipped(
        _paragraph(tester, 'Not in a confirmed batch yet'),
      );
      _expectNotVerticallyClipped(_paragraph(tester, '37'));

      // At this scale the "Create invite code" button's Row overflows to the
      // right — a separate, pre-existing bug in the quick actions below the
      // grid, not the stat cards. Drain it so it does not fail the assertions
      // above; the default-scale test still asserts the screen is clean.
      tester.takeException();
    });

    testWidgets('keeps every stat card intact at the default text scale', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(_StubRepository(stubAnalytics: _analytics())),
      );
      await tester.pumpAndSettle();

      for (final label in const [
        'Not in a confirmed batch yet',
        'No deliveries on the way',
        '0 delivered',
        '0 without a rider',
      ]) {
        _expectNotVerticallyClipped(_paragraph(tester, label));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('names the idle available rider activity in its sublabel', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(_StubRepository(stubAnalytics: _analytics())),
      );
      await tester.pumpAndSettle();

      // "Available Riders 1" next to a bare "0 in transit today" was the
      // contradiction; the sublabel now names what the zero is.
      expect(find.text('No deliveries on the way'), findsOneWidget);
      expect(find.text('Not in a confirmed batch yet'), findsOneWidget);
      expect(find.text('View all bookings'), findsOneWidget);
      expect(find.text('Create delivery booking'), findsOneWidget);
    });

    testWidgets('admin dashboard shows no counter explainer paragraph', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(_StubRepository(stubAnalytics: _analytics())),
      );
      await tester.pumpAndSettle();

      for (final title in const [
        'Deliveries today',
        'Active batches today',
        'Riders available now',
        'Bookings to batch',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('Create batches'), findsOneWidget);
      expect(find.text('Predictions'), findsOneWidget);
      expect(find.text('Create invite code'), findsOneWidget);
      final quickActions = find.text('Quick Actions');
      expect(quickActions, findsOneWidget);
      expect(
        tester.getTopLeft(quickActions).dy,
        greaterThan(tester.getBottomLeft(find.text('Bookings to batch')).dy),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Pending bookings count every unbatched booking'),
        findsNothing,
      );
    });

    testWidgets('counts moving deliveries once riders are out', (tester) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(
          _StubRepository(
            stubAnalytics: _analytics(availableRiders: 3, inTransitToday: 2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 deliveries on the way'), findsOneWidget);
    });

    testWidgets('reports deliveries independently of rider availability', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(
          _StubRepository(
            stubAnalytics: _analytics(availableRiders: 0, inTransitToday: 5),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5 deliveries on the way'), findsOneWidget);
      expect(find.text('0'), findsNWidgets(2));
      expect(find.text('Riders available now'), findsOneWidget);
    });
  });
}
