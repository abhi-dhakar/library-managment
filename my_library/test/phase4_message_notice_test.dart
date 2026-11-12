import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/features/messaging/presentation/messaging_page.dart';

void main() {
  testWidgets('WhatsApp handoff explicitly says messages are drafts, not sent', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: OwnerReviewNotice())));
    expect(find.textContaining('draft only'), findsOneWidget);
    expect(find.textContaining('nothing is sent automatically'), findsOneWidget);
  });
}
