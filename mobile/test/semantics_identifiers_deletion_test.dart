import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/utils/api_exception.dart';
import 'package:renier_express/screens/common/account_deletion_screen.dart';
import 'package:renier_express/screens/admin/admin_deletion_requests_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'support/semantics_assertions.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());
  AccountDeletionRequest? latest;
  List<AccountDeletionRequest> queue = [];
  bool fail = false;
  bool conflict = false;
  final submissions = <(String, String?)>[];
  int cancellations = 0;
  final approvals = <String>[];
  final rejections = <(String, String)>[];
  @override
  Future<AccountDeletionRequest?> deletionRequest(String token) async {
    if (fail) throw Exception('offline');
    return latest;
  }

  @override
  Future<void> requestDeletion(
    String token, {
    required String currentPassword,
    String? reason,
  }) async {
    submissions.add((currentPassword, reason));
    latest = _request();
  }

  @override
  Future<void> cancelDeletionRequest(String token) async {
    cancellations++;
    latest = _request(status: 'cancelled');
  }

  @override
  Future<List<AccountDeletionRequest>> adminDeletionRequests(
    String token, {
    String status = 'pending',
    bool forceRefresh = false,
  }) async {
    if (fail) throw Exception('offline');
    return queue;
  }

  @override
  Future<void> approveDeletionRequest(String token, String id) async {
    if (conflict) {
      throw const ApiException(
        'This account cannot be deleted yet.',
        statusCode: 409,
      );
    }
    approvals.add(id);
    queue = [];
  }

  @override
  Future<void> rejectDeletionRequest(
    String token,
    String id, {
    required String reason,
  }) async {
    rejections.add((id, reason));
    queue = [];
  }
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin',
      fullName: 'Admin',
      email: 'admin@example.test',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

AccountDeletionRequest _request({
  String id = 'request-1',
  String status = 'pending',
  String profileId = 'member',
  List<DeletionBlocker> blockers = const [],
}) => AccountDeletionRequest(
  id: id,
  profileId: profileId,
  status: status,
  requestedAt: DateTime(2026, 11, 1),
  fullName: 'Alice Member',
  email: 'alice@example.test',
  role: 'member',
  reason: 'Leaving town',
  decisionNote: status == 'rejected' ? 'Settle the cash first' : null,
  daysWaiting: 6,
  blockers: blockers,
);
Future<void> _mount(
  WidgetTester tester,
  _Repository repo,
  Widget screen,
) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        effectiveDeveloperModeProvider.overrideWithValue(false),
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void _clean(WidgetTester tester) {
  expectEveryRenderedKeyPublished(tester);
  expectNoDuplicateIdentifiers(tester);
}

void main() {
  setUp(
    () => dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test'),
  );
  testWidgets(
    'requests deletion only after confirmation with password and trimmed reason',
    (tester) async {
      final repo = _Repository();
      await _mount(tester, repo, const AccountDeletionScreen());
      _clean(tester);
      expectPublished(tester, TestKeys.accountDeleteBack);
      expectPublished(tester, TestKeys.accountDeleteVisibility);
      await tester.enterText(
        find.byKey(TestKeys.accountDeletePassword),
        'secret',
      );
      await tester.enterText(
        find.byKey(TestKeys.accountDeleteReason),
        '  Moving away  ',
      );
      await tester.tap(find.byKey(TestKeys.accountDeleteSubmit));
      await tester.pumpAndSettle();
      expect(find.text('Request account deletion?'), findsOneWidget);
      expect(repo.submissions, isEmpty);
      await tester.tap(find.text('Send request'));
      await tester.pumpAndSettle();
      expect(repo.submissions, [('secret', 'Moving away')]);
      expect(find.textContaining('Deletion requested on'), findsOneWidget);
      _clean(tester);
    },
  );
  testWidgets('pending request can be cancelled with confirmation', (
    tester,
  ) async {
    final repo = _Repository()..latest = _request();
    await _mount(tester, repo, const AccountDeletionScreen());
    _clean(tester);
    await tester.tap(find.byKey(TestKeys.accountDeleteCancel));
    await tester.pumpAndSettle();
    expect(find.text('Cancel your deletion request?'), findsOneWidget);
    expect(repo.cancellations, 0);
    await tester.tap(find.byKey(const ValueKey('dialog.confirm')));
    await tester.pumpAndSettle();
    expect(repo.cancellations, 1);
    expect(find.byKey(TestKeys.accountDeleteSubmit), findsOneWidget);
    _clean(tester);
  });
  testWidgets(
    'rejected request explains the previous decision and allows resubmission',
    (tester) async {
      final repo = _Repository()..latest = _request(status: 'rejected');
      await _mount(tester, repo, const AccountDeletionScreen());
      expect(
        find.text('Your last request was not approved: Settle the cash first'),
        findsOneWidget,
      );
      _clean(tester);
    },
  );
  testWidgets('account load failure publishes retry and recovers', (
    tester,
  ) async {
    final repo = _Repository()..fail = true;
    await _mount(tester, repo, const AccountDeletionScreen());
    expectPublished(tester, TestKeys.accountDeleteRetry);
    _clean(tester);
    repo.fail = false;
    await tester.tap(find.byKey(TestKeys.accountDeleteRetry));
    await tester.pumpAndSettle();
    expect(find.byKey(TestKeys.accountDeleteSubmit), findsOneWidget);
  });
  testWidgets(
    'queue shows blockers and disables approval independently for each request',
    (tester) async {
      final repo = _Repository()
        ..queue = [
          _request(
            blockers: [
              const DeletionBlocker(
                code: 'cod_unsettled',
                message: 'Settle COD.',
              ),
            ],
          ),
          _request(id: 'request-2'),
        ];
      await _mount(tester, repo, const AdminDeletionRequestsScreen());
      _clean(tester);
      expect(find.text('Cannot delete yet'), findsOneWidget);
      expect(find.text('Settle COD.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(TestKeys.adminDeletionRequestsApprove('request-1')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(TestKeys.adminDeletionRequestsApprove('request-2')),
            )
            .onPressed,
        isNotNull,
      );
    },
  );
  testWidgets('reject requires a nonblank reason then sends it', (
    tester,
  ) async {
    final repo = _Repository()..queue = [_request()];
    await _mount(tester, repo, const AdminDeletionRequestsScreen());
    await tester.tap(
      find.byKey(TestKeys.adminDeletionRequestsReject('request-1')),
    );
    await tester.pumpAndSettle();
    // The modal barrier intentionally hides the queue's semantics.
    expectNoDuplicateIdentifiers(tester);
    expectPublished(tester, TestKeys.adminDeletionRequestsRejectConfirm);
    expectPublished(tester, TestKeys.adminDeletionRequestsReason);
    expectPublished(tester, TestKeys.adminDeletionRequestsRejectCancel);
    await tester.tap(find.byKey(TestKeys.adminDeletionRequestsRejectConfirm));
    await tester.pumpAndSettle();
    expect(find.text('Enter a reason.'), findsOneWidget);
    expect(repo.rejections, isEmpty);
    await tester.enterText(
      find.byKey(TestKeys.adminDeletionRequestsReason),
      '  Settle cash  ',
    );
    await tester.tap(find.byKey(TestKeys.adminDeletionRequestsRejectConfirm));
    await tester.pumpAndSettle();
    expect(repo.rejections, [('request-1', 'Settle cash')]);
    expect(find.text('No deletion requests waiting.'), findsOneWidget);
    _clean(tester);
  });
  testWidgets(
    'approve asks for irreversible deletion confirmation then calls repository',
    (tester) async {
      final repo = _Repository()..queue = [_request()];
      await _mount(tester, repo, const AdminDeletionRequestsScreen());
      _clean(tester);
      await tester.tap(
        find.byKey(TestKeys.adminDeletionRequestsApprove('request-1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete this account?'), findsOneWidget);
      expect(repo.approvals, isEmpty);
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      expect(repo.approvals, ['request-1']);
      _clean(tester);
    },
  );
  testWidgets('approval conflict displays the server message', (tester) async {
    final repo = _Repository()
      ..queue = [_request()]
      ..conflict = true;
    await _mount(tester, repo, const AdminDeletionRequestsScreen());
    await tester.tap(
      find.byKey(TestKeys.adminDeletionRequestsApprove('request-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.text('This account cannot be deleted yet.'), findsOneWidget);
    expect(repo.approvals, isEmpty);
    _clean(tester);
  });
  testWidgets('admin cannot decide their own deletion request', (tester) async {
    final repo = _Repository()..queue = [_request(profileId: 'admin')];
    await _mount(tester, repo, const AdminDeletionRequestsScreen());
    expect(
      find.text('Another administrator must handle your own request.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(TestKeys.adminDeletionRequestsApprove('request-1')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(TestKeys.adminDeletionRequestsReject('request-1')),
          )
          .onPressed,
      isNull,
    );
    expect(repo.approvals, isEmpty);
    expect(repo.rejections, isEmpty);
    _clean(tester);
  });
  testWidgets('queue failure publishes retry and recovers', (tester) async {
    final repo = _Repository()..fail = true;
    await _mount(tester, repo, const AdminDeletionRequestsScreen());
    expectPublished(tester, TestKeys.adminDeletionRequestsBack);
    expectPublished(tester, TestKeys.adminDeletionRequestsRetry);
    _clean(tester);
    repo.fail = false;
    await tester.tap(find.byKey(TestKeys.adminDeletionRequestsRetry));
    await tester.pumpAndSettle();
    expect(find.text('No deletion requests waiting.'), findsOneWidget);
  });
}
