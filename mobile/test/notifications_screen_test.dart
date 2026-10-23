import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:renier_express/config/design_tokens.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/common/notifications_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/simulated_clock.dart';
import 'package:renier_express/widgets/app_ui.dart';

class _FakeApiClient extends ApiClient {
  List<Map<String, dynamic>> items = [];
  List<Map<String, dynamic>> bookings = [_booking()];
  final List<String> gets = [];
  final List<String> patches = [];
  final List<String> deletes = [];
  final List<int> offsets = [];
  bool failBookings = false;

  @override
  Future<dynamic> get(
    String path, {
    String? accessToken,
    Map<String, dynamic>? queryParameters,
  }) async {
    gets.add(path);
    if (path == '/bookings') {
      if (failBookings) throw StateError('Bookings unavailable');
      return {'items': bookings};
    }
    if (path == '/notifications') {
      final offset = int.parse(queryParameters?['offset'] as String? ?? '0');
      offsets.add(offset);
      final limit = int.parse(queryParameters?['limit'] as String? ?? '20');
      return items.skip(offset).take(limit).toList();
    }
    throw StateError('Unexpected GET $path');
  }

  @override
  Future<dynamic> patch(
    String path, {
    Object? data,
    String? accessToken,
  }) async {
    patches.add(path);
    return {};
  }

  @override
  Future<dynamic> delete(
    String path, {
    Object? data,
    String? accessToken,
  }) async {
    deletes.add(path);
    return {};
  }
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(super.repository, super.ref, UserRole role) {
    state = SessionUser(
      id: 'member-1',
      email: 'member@example.test',
      fullName: 'Alice Member',
      role: role,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
    );
  }
}

Map<String, dynamic> _booking({String recipient = 'Liza Mendoza'}) => {
  'id': 'order-1',
  'referenceCode': 'RE-2025-0042',
  'recipientName': recipient,
  'preferredPickupDate': '2025-10-02',
  'preferredDeliveryDate': '2025-10-03',
  'currentStatus': 'confirmed',
};

Map<String, dynamic> _notification({
  String id = 'notification-1',
  String title = 'Booking confirmed',
  bool isRead = false,
  Map<String, dynamic>? data = const {'orderId': 'order-1'},
  DateTime? createdAt,
}) => {
  'id': id,
  'title': title,
  'body': 'Your booking RE-2025-0042 is confirmed.',
  'isRead': isRead,
  'createdAt': (createdAt ?? DateTime(2025, 10, 3, 10, 12))
      .toUtc()
      .toIso8601String(),
  'data': data,
};

Widget _wrap(
  BackendRepository repository, {
  UserRole role = UserRole.member,
  Widget? app,
}) => ProviderScope(
  overrides: [
    backendRepositoryProvider.overrideWithValue(repository),
    sessionProvider.overrideWith(
      (ref) => _FakeSessionNotifier(repository, ref, role),
    ),
  ],
  child:
      app ??
      const MaterialApp(
        home: Scaffold(
          body: NotificationsScreen(
            title: 'Notifications',
            embeddedInShell: true,
            markAllReadLabel: 'Mark all as read',
          ),
        ),
      ),
);

Finder _card(String id) => find.byKey(TestKeys.notificationItem(id));

void _expectPresentation(
  WidgetTester tester, {
  String id = 'notification-1',
  required IconData icon,
  required Color background,
  required Color foreground,
}) {
  final iconFinder = find.descendant(
    of: _card(id),
    matching: find.byIcon(icon),
  );
  expect(iconFinder, findsOneWidget);
  expect(tester.widget<Icon>(iconFinder).color, foreground);
  final container = tester.widget<Container>(
    find.ancestor(
      of: iconFinder,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
      ),
    ),
  );
  expect((container.decoration! as BoxDecoration).color, background);
}

void main() {
  setUp(() {
    SimulatedClock.adopt(DateTime(2025, 10, 3, 12).difference(DateTime.now()));
  });
  tearDown(SimulatedClock.reset);

  testWidgets(
    'leads with cached recipients and shows references only as secondary text',
    (tester) async {
      final api = _FakeApiClient()
        ..items = [
          _notification(),
          _notification(id: 'notification-2', isRead: true),
        ];
      final repository = BackendRepository(api);
      // Member home preloads this exact cache entry before opening notifications.
      await repository.memberBookings('fake-token');
      await tester.pumpWidget(_wrap(repository));
      await tester.pumpAndSettle();

      expect(find.text('Liza Mendoza'), findsNWidgets(2));
      expect(find.text('Booking confirmed'), findsNothing);
      expect(find.text('Your booking is confirmed.'), findsNWidgets(2));
      expect(find.text('Order RE-2025-0042'), findsNWidgets(2));
      final reference = tester.widget<Text>(
        find.text('Order RE-2025-0042').first,
      );
      final title = tester.widget<Text>(find.text('Liza Mendoza').first);
      expect(reference.style!.fontSize, lessThan(title.style!.fontSize!));
      expect(api.gets.where((path) => path == '/bookings'), hasLength(1));
      expect(api.gets.any((path) => path.startsWith('/bookings/')), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('falls back to the original title without a matching recipient', (
    tester,
  ) async {
    final api = _FakeApiClient()
      ..bookings = [_booking(recipient: '  ')]
      ..items = [
        _notification(title: 'No recipient'),
        _notification(
          id: 'missing',
          title: 'Missing booking',
          data: {'orderId': 'missing'},
        ),
        _notification(id: 'account', title: 'Account approved', data: null),
      ];
    await tester.pumpWidget(_wrap(BackendRepository(api)));
    await tester.pumpAndSettle();
    expect(find.text('No recipient'), findsOneWidget);
    expect(find.text('Missing booking'), findsOneWidget);
    expect(find.text('Account approved'), findsOneWidget);
  });

  testWidgets('still loads notifications when the booking list fails', (
    tester,
  ) async {
    final api = _FakeApiClient()
      ..failBookings = true
      ..items = [_notification()];
    await tester.pumpWidget(_wrap(BackendRepository(api)));
    await tester.pumpAndSettle();
    expect(find.text('Booking confirmed'), findsOneWidget);
    expect(find.text('Failed to load notifications'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final role in UserRole.values) {
    group(role.name, () {
      testWidgets(
        'uses relative timestamps and keeps day, week and month sections',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final api = _FakeApiClient()
            ..items = [
              _notification(),
              _notification(
                id: 'yesterday',
                createdAt: DateTime(2025, 10, 2, 11, 5),
              ),
              _notification(
                id: 'week',
                createdAt: DateTime(2025, 10, 1, 16, 10),
              ),
              _notification(id: 'month', createdAt: DateTime(2025, 9, 1, 9)),
            ];
          await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
          await tester.pumpAndSettle();
          for (final label in [
            'Today',
            'Yesterday',
            'This Week',
            'September 2025',
          ]) {
            expect(find.text(label), findsOneWidget);
          }
          for (final label in [
            'Today, 10:12 AM',
            'Yesterday, 11:05 AM',
            'Oct 1, 4:10 PM',
            'Sep 1, 9:00 AM',
          ]) {
            expect(find.text(label), findsOneWidget);
          }
        },
      );

      testWidgets(
        'unread titles are bold with a dot and mark all read is secondary',
        (tester) async {
          final api = _FakeApiClient()
            ..items = [
              _notification(),
              _notification(id: 'read', isRead: true),
            ];
          await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
          await tester.pumpAndSettle();
          Finder title(String id) => find.descendant(
            of: _card(id),
            matching: find.text(
              role == UserRole.member ? 'Liza Mendoza' : 'Booking confirmed',
            ),
          );
          Finder dot(String id) => find.descendant(
            of: _card(id),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container && widget.constraints?.maxWidth == 8,
            ),
          );
          expect(
            tester.widget<Text>(title('notification-1')).style!.fontWeight,
            FontWeight.w700,
          );
          expect(
            tester.widget<Text>(title('read')).style!.fontWeight,
            FontWeight.w400,
          );
          expect(dot('notification-1'), findsOneWidget);
          expect(dot('read'), findsNothing);
          SurfaceCard surface(String id) => tester.widget<SurfaceCard>(
            find.descendant(of: _card(id), matching: find.byType(SurfaceCard)),
          );
          expect(surface('notification-1').tint, const Color(0xFFFFF3F4));
          expect(surface('read').tint, isNull);
          final container = ProviderScope.containerOf(
            tester.element(find.byType(NotificationsScreen)),
          );
          expect(container.read(unreadNotificationsProvider), isTrue);
          final markAll = find.byKey(TestKeys.notificationsMarkAllRead);
          final button = tester.widget<TextButton>(markAll);
          expect(
            button.style!.foregroundColor!.resolve({}),
            AppColors.textSecondary,
          );
          await tester.tap(markAll);
          await tester.pumpAndSettle();
          expect(api.patches, ['/notifications/read/all']);
          expect(
            tester.widget<Text>(title('notification-1')).style!.fontWeight,
            FontWeight.w400,
          );
          expect(dot('notification-1'), findsNothing);
          expect(surface('notification-1').tint, isNull);
          expect(container.read(unreadNotificationsProvider), isFalse);
          expect(markAll, findsNothing);
        },
      );

      testWidgets(
        'clear confirmation and swipe background use the destructive color',
        (tester) async {
          final api = _FakeApiClient()..items = [_notification()];
          await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
          await tester.pumpAndSettle();
          final clear = tester.widget<TextButton>(
            find.byKey(TestKeys.notificationsClearAll),
          );
          expect(
            clear.style!.foregroundColor!.resolve({}),
            AppStatusColors.error,
          );
          final dismissible = tester.widget<Dismissible>(
            find.byType(Dismissible),
          );
          await tester.drag(find.byType(Dismissible), const Offset(-70, 0));
          await tester.pump(const Duration(milliseconds: 50));
          final background = find.descendant(
            of: find.byWidget(dismissible.background!),
            matching: find.byType(Container),
          );
          final container = tester.widget<Container>(background);
          expect(
            (container.decoration! as BoxDecoration).color,
            AppStatusColors.error,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(TestKeys.notificationsClearAll));
          await tester.pumpAndSettle();
          final confirm = find.byKey(TestKeys.notificationsClearAllConfirm);
          final button = tester.widget<TextButton>(confirm);
          expect(
            button.style!.foregroundColor!.resolve({}),
            AppStatusColors.error,
          );
          expect(api.deletes, isEmpty);
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(api.deletes, ['/notifications']);
          expect(find.byKey(TestKeys.memberNotificationsEmpty), findsOneWidget);
        },
      );

      testWidgets(
        'recognized types take priority over status and structural keys',
        (tester) async {
          final api = _FakeApiClient()
            ..items = [
              _notification(
                title: 'Delivered',
                data: {
                  'type': 'intraday_insertion',
                  'status': 'delivered',
                  'podId': 'pod-1',
                  'batchId': 'batch-1',
                },
              ),
            ];
          await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
          await tester.pumpAndSettle();
          _expectPresentation(
            tester,
            icon: Icons.local_shipping_outlined,
            background: AppColors.surfaceAlt,
            foreground: AppColors.textSecondary,
          );
        },
      );

      // All statuses emitted by backend/src/modules/status/status.service.ts.
      for (final (status, icon, background, foreground) in const [
        (
          'order_placed',
          Icons.assignment_outlined,
          AppColors.surfaceAlt,
          AppColors.textSecondary,
        ),
        (
          'confirmed',
          Icons.assignment_outlined,
          AppColors.surfaceAlt,
          AppColors.textSecondary,
        ),
        (
          'batched',
          Icons.assignment_outlined,
          AppColors.surfaceAlt,
          AppColors.textSecondary,
        ),
        (
          'assigned',
          Icons.assignment_outlined,
          AppColors.surfaceAlt,
          AppColors.textSecondary,
        ),
        (
          'out_for_pickup',
          Icons.local_shipping_outlined,
          AppColors.surfaceAlt,
          AppColors.textSecondary,
        ),
        (
          'picked_up',
          Icons.inventory_2_outlined,
          AppStatusColors.inProgressTint,
          AppStatusColors.inProgress,
        ),
        (
          'in_transit',
          Icons.inventory_2_outlined,
          AppStatusColors.inProgressTint,
          AppStatusColors.inProgress,
        ),
        (
          'arrived_at_hub',
          Icons.inventory_2_outlined,
          AppStatusColors.inProgressTint,
          AppStatusColors.inProgress,
        ),
        (
          'out_for_delivery',
          Icons.local_shipping_outlined,
          AppColors.surfaceAlt,
          AppColors.textSecondary,
        ),
        (
          'delivered',
          Icons.check_circle_outline_rounded,
          AppStatusColors.successTint,
          AppStatusColors.success,
        ),
        (
          'failed_attempt',
          Icons.warning_amber_rounded,
          AppStatusColors.warningTint,
          AppStatusColors.warning,
        ),
        (
          'rescheduled',
          Icons.local_shipping_outlined,
          AppStatusColors.warningTint,
          AppStatusColors.warning,
        ),
        (
          'returned_to_sender',
          Icons.warning_amber_rounded,
          AppStatusColors.errorTint,
          AppStatusColors.error,
        ),
        (
          'cancelled',
          Icons.cancel_outlined,
          AppStatusColors.neutralTint,
          AppStatusColors.neutral,
        ),
      ]) {
        testWidgets(
          '$status uses its status icon and colors before structural keys',
          (tester) async {
            final api = _FakeApiClient()
              ..items = [
                _notification(
                  title: 'Unrelated account update',
                  data: {
                    'orderId': 'order-1',
                    'status': status,
                    'podId': 'pod-1',
                    'batchId': 'batch-1',
                  },
                ),
              ];
            await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
            await tester.pumpAndSettle();
            _expectPresentation(
              tester,
              icon: icon,
              background: background,
              foreground: foreground,
            );
          },
        );
      }

      testWidgets('unknown types fall through to status', (tester) async {
        final api = _FakeApiClient()
          ..items = [
            _notification(data: {'type': 'future_type', 'status': 'delivered'}),
          ];
        await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
        await tester.pumpAndSettle();
        _expectPresentation(
          tester,
          icon: Icons.check_circle_outline_rounded,
          background: AppStatusColors.successTint,
          foreground: AppStatusColors.success,
        );
      });

      for (final hasPod in [true, false]) {
        testWidgets(
          hasPod
              ? 'podId shows delivery success before batchId'
              : 'batchId shows the rider icon when type and status are unknown',
          (tester) async {
            final api = _FakeApiClient()
              ..items = [
                _notification(
                  title: 'Unrelated account update',
                  data: {
                    'type': 'future_type',
                    'status': 'future_status',
                    if (hasPod) 'podId': 'pod-1',
                    'batchId': 'batch-1',
                  },
                ),
              ];
            await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
            await tester.pumpAndSettle();
            _expectPresentation(
              tester,
              icon: hasPod
                  ? Icons.check_circle_outline_rounded
                  : Icons.local_shipping_outlined,
              background: hasPod
                  ? AppStatusColors.successTint
                  : AppColors.surfaceAlt,
              foreground: hasPod
                  ? AppStatusColors.success
                  : AppColors.textSecondary,
            );
          },
        );
      }

      testWidgets('generic icons never guess from the title or orderId', (
        tester,
      ) async {
        final api = _FakeApiClient()
          ..items = [
            _notification(title: 'Delivered'),
            _notification(
              id: 'unknown',
              title: 'Booking failed',
              data: {'type': 'future_type', 'status': 'future_status'},
            ),
            _notification(id: 'legacy', title: 'Picked up', data: null),
          ];
        await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
        await tester.pumpAndSettle();
        for (final id in ['notification-1', 'unknown', 'legacy']) {
          _expectPresentation(
            tester,
            id: id,
            icon: Icons.notifications_none_rounded,
            background: AppColors.surfaceAlt,
            foreground: AppColors.textSecondary,
          );
        }
        expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
        expect(find.byIcon(Icons.check_circle_outline_rounded), findsNothing);
      });
    });
  }

  testWidgets('long recipient and timestamp fit a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _FakeApiClient()
      ..bookings = [_booking(recipient: 'Maria Isabella Dela Cruz Mendoza')]
      ..items = [_notification()];
    await tester.pumpWidget(_wrap(BackendRepository(api)));
    await tester.pumpAndSettle();
    expect(find.text('Maria Isabella Dela Cruz Mendoza'), findsOneWidget);
    expect(find.text('Today, 10:12 AM'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long reference and older timestamp fit a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const reference = 'RE-2025-0042-VERY-LONG-ORDER-REFERENCE-1234567890';
    final api = _FakeApiClient()
      ..bookings = [
        {
          ..._booking(recipient: 'Maria Isabella Dela Cruz Mendoza'),
          'referenceCode': reference,
        },
      ]
      ..items = [_notification(createdAt: DateTime(2025, 8, 31, 16, 10))];
    await tester.pumpWidget(_wrap(BackendRepository(api)));
    await tester.pumpAndSettle();
    expect(find.text('Order $reference'), findsOneWidget);
    expect(find.text('Aug 31, 4:10 PM'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(TestKeys.notificationsMarkAllRead));
    await tester.pumpAndSettle();
    expect(api.patches, ['/notifications/read/all']);
    expect(tester.takeException(), isNull);
  });

  for (final role in [UserRole.admin, UserRole.rider]) {
    testWidgets(
      '${role.name} leads with backend title without loading bookings',
      (tester) async {
        final api = _FakeApiClient()..items = [_notification()];
        await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
        await tester.pumpAndSettle();
        expect(find.text('Booking confirmed'), findsOneWidget);
        expect(find.text('Liza Mendoza'), findsNothing);
        expect(
          find.text('Your booking RE-2025-0042 is confirmed.'),
          findsOneWidget,
        );
        expect(api.gets, ['/notifications']);
      },
    );
  }

  for (final role in UserRole.values) {
    testWidgets('${role.name} loads more without refetching bookings', (
      tester,
    ) async {
      final api = _FakeApiClient()
        ..items = List.generate(21, (index) => _notification(id: 'n-$index'));
      await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
      await tester.pumpAndSettle();
      final loadMore = find.byKey(TestKeys.notificationsLoadMore);
      await tester.scrollUntilVisible(loadMore, 500, maxScrolls: 30);
      await tester.tap(loadMore);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(_card('n-20'), 300);
      expect(_card('n-20'), findsOneWidget);
      expect(loadMore, findsNothing);
      expect(api.offsets, [0, 20]);
      expect(
        api.gets.where((path) => path == '/bookings'),
        hasLength(role == UserRole.member ? 1 : 0),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '${role.name} taps mark read, update the badge and open the order',
      (tester) async {
        final api = _FakeApiClient()
          ..items = [
            _notification(data: {'orderId': 'order-1', 'status': 'confirmed'}),
          ];
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(
                body: NotificationsScreen(
                  title: 'Notifications',
                  embeddedInShell: true,
                ),
              ),
            ),
            GoRoute(
              path: '/${role.name}/bookings/order-1',
              builder: (_, _) => const Scaffold(body: Text('Order detail')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          _wrap(
            BackendRepository(api),
            role: role,
            app: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(NotificationsScreen)),
        );
        expect(container.read(unreadNotificationsProvider), isTrue);
        await tester.tap(_card('notification-1'));
        await tester.pumpAndSettle();
        expect(api.patches, ['/notifications/notification-1/read']);
        expect(container.read(unreadNotificationsProvider), isFalse);
        expect(find.text('Order detail'), findsOneWidget);
        expect(
          router
              .routerDelegate
              .currentConfiguration
              .matches
              .last
              .matchedLocation,
          '/${role.name}/bookings/order-1',
        );
      },
    );

    testWidgets(
      '${role.name} swipe dismisses using the existing key and clears the badge',
      (tester) async {
        final api = _FakeApiClient()..items = [_notification()];
        await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(NotificationsScreen)),
        );
        expect(container.read(unreadNotificationsProvider), isTrue);
        await tester.drag(
          find.byKey(TestKeys.notificationDismiss('notification-1')),
          const Offset(-800, 0),
        );
        await tester.pumpAndSettle();
        expect(api.deletes, ['/notifications/notification-1']);
        expect(_card('notification-1'), findsNothing);
        expect(container.read(unreadNotificationsProvider), isFalse);
      },
    );

    testWidgets('${role.name} can cancel clearing notifications', (
      tester,
    ) async {
      final api = _FakeApiClient()..items = [_notification()];
      await tester.pumpWidget(_wrap(BackendRepository(api), role: role));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(TestKeys.notificationsClearAll));
      await tester.pumpAndSettle();
      for (final key in [
        TestKeys.notificationsClearAllCancel,
        TestKeys.notificationsClearAllConfirm,
      ]) {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.identifier == TestKeys.identifierFor(key),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(TestKeys.notificationsClearAllCancel));
      await tester.pumpAndSettle();
      expect(api.deletes, isEmpty);
      expect(_card('notification-1'), findsOneWidget);
    });
  }

  testWidgets(
    'standalone screen keeps back navigation and control identifiers',
    (tester) async {
      final api = _FakeApiClient()..items = [_notification()];
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrap(
            BackendRepository(api),
            app: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const NotificationsScreen(title: 'Updates'),
                      ),
                    ),
                    child: const Text('Open updates'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open updates'));
        await tester.pumpAndSettle();
        expect(find.text('Updates'), findsOneWidget);
        for (final id in [
          'notifications.back',
          'notifications.clear_all',
          'notifications.mark_all_read',
          'notifications.item.notification-1',
          'notification-dismiss-notification-1',
        ]) {
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.identifier == id,
            ),
            findsOneWidget,
          );
        }
        await tester.tap(find.byKey(TestKeys.notificationsBack));
        await tester.pumpAndSettle();
        expect(find.byType(NotificationsScreen), findsNothing);
        expect(find.text('Open updates'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    },
  );
}
