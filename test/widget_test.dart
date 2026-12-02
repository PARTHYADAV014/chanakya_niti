// "100 Chanakya Niti" app ka basic smoke test.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:chanakya_niti/main.dart';

void main() {
  testWidgets('Ghar ke parde par app ka shirshak dikhta hai',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ChanakyaNitiApp());
    await tester.pumpAndSettle();

    expect(find.text('100 Chanakya Niti'), findsOneWidget);
  });
}
