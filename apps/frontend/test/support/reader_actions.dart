import 'package:flutter_test/flutter_test.dart';

Future<void> showMessageActions(WidgetTester tester) async {
  final menu = find.text('Действия письма');
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
}
