import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:renier_express/app.dart';

void main() {
  testWidgets('app boots to login shell', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: RenierExpressApp()));
    expect(find.text('Renier Express'), findsOneWidget);
  });
}
