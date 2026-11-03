import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/rider/delivery_pod_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/services/upload_service.dart';
import 'package:renier_express/services/pod_draft_store.dart';
import 'package:renier_express/services/pod_outbox.dart';

const _draftKey = 'pod.draft.v1.stop-1';
const _photoBase64 =
    '/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=';
final _captureTime = DateTime.utc(2026, 10, 3, 1, 2, 3);

Map<String, Object> _seedDraft() => {
  _draftKey: jsonEncode({
    'photo': _photoBase64,
    'capturedAt': _captureTime.toIso8601String(),
  }),
};

class _StubRepository extends BackendRepository {
  _StubRepository({this.status = 'out_for_delivery', this.amount = 0})
    : super(ApiClient());

  String status;
  double amount;
  Object? submitError;
  int submissions = 0;

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async => BookingDetail(
    id: bookingId,
    referenceCode: 'RE-2026-0042',
    recipientName: 'Liza Mendoza',
    recipientContact: '09170000001',
    pickupAddress: 'Makati',
    pickupLatitude: 14.56,
    pickupLongitude: 121.02,
    dropoffAddress: 'Marilao',
    dropoffLatitude: 14.75,
    dropoffLongitude: 120.94,
    pickupDate: '2026-10-03',
    deliveryDate: '2026-10-03',
    status: status,
    itemDescription: 'Parcel',
    history: const [],
    totalCollectionAmount: amount,
    paymentStatus: 'paid',
  );

  @override
  Future<void> submitPod(
    String accessToken,
    String orderId, {
    required String stopId,
    required String photoPath,
    required String signaturePath,
    required String paymentStatus,
    double? amountCollected,
    String? collectionShortfallReason,
    String? remarks,
    double? latitude,
    double? longitude,
  }) async {
    submissions++;
    if (submitError != null) throw submitError!;
  }
}

class _StubUploadService extends UploadService {
  _StubUploadService() : super(ApiClient());
  Uint8List? uploadedPhoto;

  @override
  Future<String> uploadImage({
    required String accessToken,
    required String bucket,
    required XFile file,
    String? orderId,
    String? stopId,
  }) async {
    uploadedPhoto = await file.readAsBytes();
    return 'photo.jpg';
  }

  @override
  Future<String> uploadSignature({
    required String accessToken,
    required Uint8List pngBytes,
    String? orderId,
    String? stopId,
  }) async => 'signature.png';
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(super.repo, super.ref) {
    state = const SessionUser(
      id: 'rider-1',
      email: 'rider@renierexpress.local',
      fullName: 'Dino Rider',
      role: UserRole.rider,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
    );
  }
}

class _ControlledDraftStore extends PodDraftStore {
  final started = Completer<void>();
  final release = Completer<void>();
  bool fail = false;

  @override
  Future<void> save(String stopId, PodDraft draft) async {
    started.complete();
    await release.future;
    if (fail) throw StateError('Device storage unavailable');
    await super.save(stopId, draft);
  }
}

class _FakeCamera extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    expect(source, ImageSource.camera);
    return XFile.fromData(base64Decode(_photoBase64), name: 'camera.jpg');
  }
}

class _FailingOutbox extends PodOutbox {
  @override
  Future<void> enqueue(PendingPod entry) async {
    throw StateError('Device storage unavailable');
  }
}

class _Harness {
  _Harness({required this.repo, this.drafts, this.outbox}) {
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await context.push<bool>('/pod');
                exits++;
              },
              child: const Text('Open POD'),
            ),
          ),
        ),
        GoRoute(
          path: '/pod',
          builder: (context, state) =>
              const DeliveryPodScreen(orderId: 'order-1', stopId: 'stop-1'),
        ),
      ],
    );
  }

  final _StubRepository repo;
  final PodDraftStore? drafts;
  final PodOutbox? outbox;
  final uploads = _StubUploadService();
  late final GoRouter router;
  bool? result;
  int exits = 0;

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendRepositoryProvider.overrideWithValue(repo),
          if (drafts != null) podDraftStoreProvider.overrideWithValue(drafts!),
          if (outbox != null) podOutboxProvider.overrideWithValue(outbox!),
          uploadServiceProvider.overrideWithValue(uploads),
          sessionProvider.overrideWith(
            (ref) => _FakeSessionNotifier(repo, ref),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await open(tester);
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Open POD'));
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester, {required bool system}) async {
  if (system) {
    await tester.binding.handlePopRoute();
  } else {
    await tester.tap(find.byIcon(LucideIcons.chevronLeft));
  }
  await tester.pumpAndSettle();
}

Future<void> _complete(WidgetTester tester) async {
  // Supply a photo on the unfixed screen so cleanup tests reach submit.
  if (find.byKey(TestKeys.podUseTestPhoto).evaluate().isNotEmpty) {
    await _tap(tester, find.byKey(TestKeys.podUseTestPhoto));
  }
  await _tap(tester, find.byKey(TestKeys.podUseTestSignature));
  await _tap(tester, find.byKey(TestKeys.podSubmit));
  await _tap(tester, find.byKey(const ValueKey('dialog.confirm')));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'ENV=test');
  });

  test('drafts for two stopIds do not overwrite each other', () async {
    final store = PodDraftStore();
    final first = PodDraft(
      photoBytes: base64Decode(_photoBase64),
      capturedAt: _captureTime,
    );
    final second = PodDraft(
      photoBytes: Uint8List.fromList([4, 5, 6]),
      capturedAt: _captureTime.add(const Duration(minutes: 1)),
    );
    await Future.wait([
      store.save('stop-1', first),
      store.save('stop-2', second),
    ]);
    final restartedStore = PodDraftStore();
    expect((await restartedStore.load('stop-1'))!.photoBytes, first.photoBytes);
    expect(
      (await restartedStore.load('stop-2'))!.capturedAt,
      second.capturedAt,
    );
    await restartedStore.remove('stop-1');
    expect(await restartedStore.load('stop-1'), isNull);
    expect(
      (await restartedStore.load('stop-2'))!.photoBytes,
      second.photoBytes,
    );
  });

  testWidgets('captured photo survives leaving and reopening the POD screen', (
    tester,
  ) async {
    final harness = _Harness(repo: _StubRepository());
    await harness.pump(tester);
    await _tap(tester, find.byKey(TestKeys.podUseTestPhoto));
    final photo = tester.widget<Image>(find.byType(Image)).image as MemoryImage;
    final saved = (await SharedPreferences.getInstance()).getString(_draftKey);
    // Persistence must finish while the captured photo is still on screen.
    expect(saved, isNotNull);
    final draft = jsonDecode(saved!) as Map<String, dynamic>;
    expect(base64Decode(draft['photo'] as String), photo.bytes);
    expect(DateTime.parse(draft['capturedAt'] as String), isA<DateTime>());
    await _back(tester, system: false);
    expect(harness.exits, 1);
    expect(harness.result, isNull);
    expect(find.byKey(const ValueKey('dialog.confirm')), findsNothing);
    await harness.open(tester);
    expect(find.text('Delivery photo ready'), findsOneWidget);
    expect(
      (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes,
      photo.bytes,
    );
    await _back(tester, system: true);
  });

  for (final system in [false, true]) {
    final action = system ? 'system back' : 'AppBar arrow';
    testWidgets(
      'back with no unsaved fields leaves without a prompt ($action)',
      (tester) async {
        final harness = _Harness(repo: _StubRepository(amount: 100));
        await harness.pump(tester);
        await _back(tester, system: system);
        // A prefilled amount is not rider input and must not cause a prompt.
        expect(harness.exits, 1);
        expect(harness.result, isNull);
        expect(find.byKey(const ValueKey('dialog.confirm')), findsNothing);
      },
    );

    testWidgets(
      'back after signing shows a discard confirmation; cancel stays on screen ($action)',
      (tester) async {
        final harness = _Harness(repo: _StubRepository());
        await harness.pump(tester);
        await _tap(tester, find.byKey(TestKeys.podUseTestSignature));
        await _back(tester, system: system);
        expect(find.byKey(const ValueKey('dialog.confirm')), findsOneWidget);
        expect(harness.exits, 0);
        await _tap(tester, find.byKey(const ValueKey('dialog.cancel')));
        expect(find.byType(DeliveryPodScreen), findsOneWidget);
        expect(harness.exits, 0);
        await _back(tester, system: system);
        await _tap(tester, find.byKey(const ValueKey('dialog.confirm')));
        expect(harness.exits, 1);
        expect(harness.result, isNull);
      },
    );
  }

  testWidgets('successful submit clears the draft', (tester) async {
    SharedPreferences.setMockInitialValues(_seedDraft());
    final harness = _Harness(repo: _StubRepository());
    await harness.pump(tester);
    await _complete(tester);
    expect(harness.repo.submissions, 1);
    expect(harness.result, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getString(_draftKey),
      isNull,
    );
    await harness.open(tester);
    expect(find.text('Delivery photo ready'), findsNothing);
    await _back(tester, system: false);
  });

  testWidgets('draft for a stop no longer out_for_delivery is discarded', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_seedDraft());
    final harness = _Harness(repo: _StubRepository(status: 'delivered'));
    await harness.pump(tester);
    expect(find.text('Delivery photo ready'), findsNothing);
    expect(
      (await SharedPreferences.getInstance()).getString(_draftKey),
      isNull,
    );
    await _back(tester, system: false);
  });

  testWidgets('camera capture persists bytes before leaving', (tester) async {
    final originalCamera = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _FakeCamera();
    addTearDown(() => ImagePickerPlatform.instance = originalCamera);
    final store = PodDraftStore();
    final harness = _Harness(repo: _StubRepository(), drafts: store);
    await harness.pump(tester);
    await _tap(tester, find.byKey(TestKeys.podCameraButton));
    await tester.pumpAndSettle();
    final draft = (await store.load('stop-1'))!;
    expect(draft.photoBytes, base64Decode(_photoBase64));
    await _back(tester, system: true);
    await harness.open(tester);
    expect(find.text('Delivery photo ready'), findsOneWidget);
    expect(
      (await PodDraftStore().load('stop-1'))!.capturedAt,
      draft.capturedAt,
    );
    await _back(tester, system: false);
  });

  testWidgets('back waits until a captured photo is persisted', (tester) async {
    final store = _ControlledDraftStore();
    final harness = _Harness(repo: _StubRepository(), drafts: store);
    await harness.pump(tester);
    await tester.tap(find.byKey(TestKeys.podUseTestPhoto));
    await tester.pump();
    expect(store.started.isCompleted, isTrue);
    await _back(tester, system: false);
    await _back(tester, system: true);
    expect(harness.exits, 0);
    expect(await PodDraftStore().load('stop-1'), isNull);
    store.release.complete();
    await tester.pumpAndSettle();
    expect(await PodDraftStore().load('stop-1'), isNotNull);
    await _back(tester, system: true);
    expect(harness.exits, 1);
    expect(find.byKey(const ValueKey('dialog.confirm')), findsNothing);
  });

  testWidgets(
    'a failed photo save warns before discarding the captured photo',
    (tester) async {
      final store = _ControlledDraftStore()..fail = true;
      store.release.complete();
      final harness = _Harness(repo: _StubRepository(), drafts: store);
      await harness.pump(tester);
      await _tap(tester, find.byKey(TestKeys.podUseTestPhoto));
      expect(await PodDraftStore().load('stop-1'), isNull);
      expect(find.text('Delivery photo ready'), findsOneWidget);
      await _back(tester, system: true);
      expect(find.byKey(const ValueKey('dialog.confirm')), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('dialog.cancel')));
      expect(harness.exits, 0);
      await _back(tester, system: false);
      await _tap(tester, find.byKey(const ValueKey('dialog.confirm')));
      expect(harness.exits, 1);
    },
  );

  testWidgets(
    'drawn signature prompts and leaving anyway preserves only the photo',
    (tester) async {
      SharedPreferences.setMockInitialValues(_seedDraft());
      final harness = _Harness(repo: _StubRepository());
      await harness.pump(tester);
      await tester.dragFrom(
        tester.getTopLeft(find.byKey(TestKeys.podSignaturePad)) +
            const Offset(30, 30),
        const Offset(100, 30),
      );
      await tester.pumpAndSettle();
      await _back(tester, system: true);
      expect(find.byKey(const ValueKey('dialog.confirm')), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('dialog.cancel')));
      expect(harness.exits, 0);
      await _back(tester, system: false);
      await _tap(tester, find.byKey(const ValueKey('dialog.confirm')));
      await harness.open(tester);
      expect(find.text('Delivery photo ready'), findsOneWidget);
      expect(find.text('Sign here'), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(find.byKey(TestKeys.podSubmit)).onPressed,
        isNull,
      );
      await _back(tester, system: false);
      expect(harness.exits, 2);
    },
  );

  for (final field in ['received by', 'remarks', 'amount', 'shortfall']) {
    testWidgets('back warns about entered $field', (tester) async {
      final harness = _Harness(repo: _StubRepository(amount: 100));
      await harness.pump(tester);
      Finder finder;
      if (field == 'received by') {
        finder = find.byKey(TestKeys.podReceivedBy);
      } else if (field == 'remarks') {
        finder = find.byKey(TestKeys.podRemarks);
      } else {
        finder = find.widgetWithText(TextField, 'Amount Collected');
      }
      await tester.enterText(
        finder,
        field == 'amount' || field == 'shortfall' ? '50' : 'Liza',
      );
      await tester.pumpAndSettle();
      if (field == 'shortfall') {
        await tester.enterText(
          find.widgetWithText(TextField, 'Reason for short payment'),
          'Recipient short on cash',
        );
        // Revert the amount so this isolates the retained reason field.
        await tester.enterText(finder, '100.00');
        await tester.pumpAndSettle();
      }
      await _back(tester, system: false);
      expect(find.byKey(const ValueKey('dialog.confirm')), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('dialog.cancel')));
      expect(harness.exits, 0);
      await _back(tester, system: true);
      await _tap(tester, find.byKey(const ValueKey('dialog.confirm')));
      expect(harness.result, isNull);
    });
  }

  testWidgets('successful offline queue clears the draft', (tester) async {
    SharedPreferences.setMockInitialValues(_seedDraft());
    final harness = _Harness(
      repo: _StubRepository()..submitError = TimeoutException('No connection'),
    );
    await harness.pump(tester);
    await _complete(tester);
    expect(harness.result, isTrue);
    expect(await PodDraftStore().load('stop-1'), isNull);
    final pending = await PodOutbox().pending();
    expect(pending, hasLength(1));
    expect(pending.single.photoBytes, base64Decode(_photoBase64));
    expect(pending.single.stopId, 'stop-1');
  });

  for (final offline in [false, true]) {
    testWidgets(
      '${offline ? 'failed offline queue' : 'failed submit'} keeps the draft',
      (tester) async {
        SharedPreferences.setMockInitialValues(_seedDraft());
        final harness = _Harness(
          repo: _StubRepository()
            ..submitError = offline
                ? TimeoutException('No connection')
                : StateError('Rejected'),
          outbox: offline ? _FailingOutbox() : null,
        );
        await harness.pump(tester);
        await _complete(tester);
        expect(harness.exits, 0);
        expect(
          (await PodDraftStore().load('stop-1'))!.photoBytes,
          base64Decode(_photoBase64),
        );
        await _back(tester, system: true);
        await _tap(tester, find.byKey(const ValueKey('dialog.confirm')));
      },
    );
  }
}
