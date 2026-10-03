import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/widgets/rider_location_broadcaster.dart';

RiderDeliveryHistory _history({
  String batchDate = '2020-01-01',
  String stopType = 'delivery',
  String status = 'out_for_delivery',
  bool isCompleted = false,
}) => RiderDeliveryHistory.fromJson({
  'deliveries': [
    {
      'orderId': 'order',
      'stopId': 'stop',
      'batchId': 'batch',
      'batchDate': batchDate,
      'stopType': stopType,
      'status': status,
      'isCompleted': isCompleted,
    },
  ],
});

class _Repository extends BackendRepository {
  _Repository(this.history) : super(ApiClient());

  RiderDeliveryHistory history;
  int recordings = 0;
  int todayRouteReads = 0;
  final refreshes = <bool>[];

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    todayRouteReads++;
    return [];
  }

  @override
  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    refreshes.add(forceRefresh);
    return history;
  }

  @override
  Future<void> recordRiderLocation(
    String accessToken, {
    required double latitude,
    required double longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? recordedAt,
  }) async {
    recordings++;
  }
}

class _Session extends SessionNotifier {
  _Session(super.repository, super.ref) {
    state = const SessionUser(
      id: 'rider',
      email: 'rider@example.com',
      fullName: 'Rider',
      role: UserRole.rider,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'activates for an open DELIVERY stop whose order is out_for_delivery regardless of batch date',
    () {
      for (final date in ['2020-01-01', '2099-12-31']) {
        expect(
          hasActiveOutForDelivery(_history(batchDate: date).deliveries),
          isTrue,
        );
      }
    },
  );

  test('stays idle for pickup stops and out_for_pickup orders', () {
    expect(
      hasActiveOutForDelivery(_history(stopType: 'pickup').deliveries),
      isFalse,
    );
    expect(
      hasActiveOutForDelivery(_history(status: 'out_for_pickup').deliveries),
      isFalse,
    );
  });

  test('stays idle for completed stops and empty history', () {
    expect(
      hasActiveOutForDelivery(_history(isCompleted: true).deliveries),
      isFalse,
    );
    expect(hasActiveOutForDelivery([]), isFalse);
  });

  testWidgets('broadcasts for a late delivery absent from today route', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    var positionRequests = 0;
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission':
          return 3; // LocationPermission.always
        case 'getCurrentPosition':
          positionRequests++;
          return {
            'latitude': 14.55,
            'longitude': 121.02,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          };
        default:
          throw StateError('Unexpected location call: ${call.method}');
      }
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    });
    final repository = _Repository(_history());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendRepositoryProvider.overrideWithValue(repository),
          sessionProvider.overrideWith((ref) => _Session(repository, ref)),
        ],
        child: const MaterialApp(home: RiderLocationBroadcaster()),
      ),
    );
    await tester.pump(RiderLocationBroadcaster.broadcastInterval);
    await tester.pumpAndSettle();

    expect(repository.recordings, 1);
    expect(positionRequests, 1);
    expect(repository.todayRouteReads, 0);
    expect(repository.refreshes, [true]);

    // A fresh history read must stop broadcasting when delivery ends.
    repository.history = _history(isCompleted: true);
    await tester.pump(RiderLocationBroadcaster.broadcastInterval);
    await tester.pumpAndSettle();
    expect(repository.refreshes, [true, true]);
    expect(repository.recordings, 1);
    expect(positionRequests, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
