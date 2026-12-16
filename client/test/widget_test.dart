import 'package:flutter_test/flutter_test.dart';

import 'package:kookbox_client/main.dart';

void main() {
  testWidgets('hello page shows the app name', (tester) async {
    await tester.pumpWidget(const KookboxApp());

    expect(find.text('kookbox'), findsOneWidget);
    expect(find.text('social jukebox'), findsOneWidget);
  });
}
