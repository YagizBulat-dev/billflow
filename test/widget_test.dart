import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:billflow/app.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: BillFlowApp()));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ElevatedButton, 'Giriş Yap'), findsOneWidget);
  });
}
