import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import 'package:billflow/features/ai_assistant/widgets/chat_input_bar.dart';

void main() {
  Future<TextEditingController> pumpBar(
    WidgetTester tester, {
    required bool isProcessing,
    int queuedCount = 0,
    required VoidCallback onSend,
    required VoidCallback onCancel,
  }) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      shadcn.ShadcnApp(
        home: Scaffold(
          body: ChatInputBar(
            isProcessing: isProcessing,
            queuedCount: queuedCount,
            controller: controller,
            onSend: onSend,
            onCancel: onCancel,
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('input stays usable while a run is processing', (tester) async {
    var sent = 0;
    final controller = await pumpBar(
      tester,
      isProcessing: true,
      onSend: () => sent++,
      onCancel: () {},
    );

    final field = find.byType(shadcn.TextField);
    expect(field, findsOneWidget);

    // Typing is allowed and the send action is forwarded to onSend
    // (the message is queued by the provider, not dropped).
    await tester.enterText(field, 'Yeni bir soru');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    expect(sent, 1);

    controller.dispose();
  });

  testWidgets('processing shows a working stop button, not the send button', (
    tester,
  ) async {
    var cancelled = 0;
    var sent = 0;
    await pumpBar(
      tester,
      isProcessing: true,
      onSend: () => sent++,
      onCancel: () => cancelled++,
    );

    final stop = find.byIcon(Icons.stop_rounded);
    expect(stop, findsOneWidget);
    expect(find.byIcon(Icons.send), findsNothing);

    await tester.tap(stop);
    expect(cancelled, 1);
    expect(sent, 0);
  });

  testWidgets('queued message count is surfaced while processing', (
    tester,
  ) async {
    await pumpBar(
      tester,
      isProcessing: true,
      queuedCount: 2,
      onSend: () {},
      onCancel: () {},
    );

    expect(find.textContaining('2 mesaj sırada'), findsOneWidget);
  });
}
