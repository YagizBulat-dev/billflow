import 'package:agent_harness_flutter/agent_harness_flutter.dart';

class ChatMessageModel {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isStreaming;
  final String? errorMessage;
  final List<UiToolCall>? toolCalls;
  final String? thinking;

  ChatMessageModel({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isStreaming = false,
    this.errorMessage,
    this.toolCalls,
    this.thinking,
  });

  ChatMessageModel copyWith({
    String? text,
    bool? isUser,
    DateTime? timestamp,
    bool? isStreaming,
    String? errorMessage,
    List<UiToolCall>? toolCalls,
    String? thinking,
  }) {
    return ChatMessageModel(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      isStreaming: isStreaming ?? this.isStreaming,
      errorMessage: errorMessage,
      toolCalls: toolCalls ?? this.toolCalls,
      thinking: thinking ?? this.thinking,
    );
  }
}
