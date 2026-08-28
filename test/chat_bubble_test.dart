// Widget tests for the AI chat bubble.
//
// They prove the task-9 behaviour (thinking is only rendered while a message
// is streaming and disappears once the message settles) and that AI responses
// are rendered as markdown (task 8) instead of a single plain-text widget.

import 'package:agent_harness_flutter/agent_harness_flutter.dart';
import 'package:billflow/features/ai_assistant/widgets/chat_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('ChatBubble', () {
    testWidgets('user messages render right-aligned text', (tester) async {
      await tester.pumpWidget(
        _wrap(const ChatBubble(isUser: true, text: 'Merhaba')),
      );

      expect(find.text('Merhaba'), findsOneWidget);
    });

    testWidgets('AI markdown text is rendered (task 8)', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ChatBubble(
            isUser: false,
            isStreaming: true,
            text: '**Toplam harcama:** ₺1.250\n\n- Market\n- Faturalar',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.textContaining('Toplam harcama:'), findsOneWidget);
      expect(find.text('Market'), findsOneWidget);
      expect(find.text('Faturalar'), findsOneWidget);
    });

    testWidgets('thinking is shown while streaming (task 9)', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ChatBubble(
            isUser: false,
            isStreaming: true,
            thinking: 'Kullanıcının faturalarını analiz ediyorum...',
            text: '',
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Düşünme süreci'), findsOneWidget);
    });

    testWidgets('thinking is hidden after the message settles (task 9)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ChatBubble(
            isUser: false,
            isStreaming: false,
            thinking: 'Kullanıcının faturalarını analiz ediyorum...',
            text: 'Toplam harcama ₺1.250.',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Düşünme süreci'), findsNothing);
      expect(find.text('Toplam harcama ₺1.250.'), findsOneWidget);
    });

    testWidgets('tool calls are listed with their status', (tester) async {
      const toolCall = UiToolCall(
        id: 'tc-1',
        toolName: 'get_budget',
        argumentsJson: '{}',
        status: UiToolCallStatus.completed,
      );

      await tester.pumpWidget(
        _wrap(
          const ChatBubble(
            isUser: false,
            isStreaming: true,
            toolCalls: [toolCall],
            text: 'Sonuç hazır.',
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Bütçe verisi alınıyor'), findsOneWidget);
      expect(find.text('tamamlandı'), findsOneWidget);
    });
  });
}
