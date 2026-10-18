import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/account_status_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

Widget _wrap(SessionUser user) {
  final repo = BackendRepository(ApiClient());
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(user, repo, ref),
      ),
    ],
    child: const MaterialApp(home: AccountStatusScreen(mode: 'rejected')),
  );
}

SessionUser _rejectedMember({String? rejectionReason}) {
  return SessionUser(
    id: 'member-1',
    email: 'rejected@renierexpress.local',
    fullName: 'Rejected Member',
    role: UserRole.member,
    registrationStatus: RegistrationStatus.rejected,
    isActive: true,
    accessToken: 'fake-token',
    rejectionReason: rejectionReason,
  );
}

void main() {
  testWidgets('the rejected screen shows the admin reason', (tester) async {
    await tester.pumpWidget(
      _wrap(_rejectedMember(rejectionReason: 'ID photo is blurry')),
    );
    await tester.pumpAndSettle();

    expect(find.text('ID photo is blurry'), findsOneWidget);
  });
}
