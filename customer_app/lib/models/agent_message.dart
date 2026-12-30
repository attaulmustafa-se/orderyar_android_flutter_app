/// Chat turn model mirroring FastAPI `AgentMessageEntry`.
class AgentMessage {
  const AgentMessage({
    required this.role,
    required this.text,
    required this.createdAt,
    this.toolsUsed = const <String>[],
  });

  final String role;
  final String text;
  final DateTime createdAt;
  final List<String> toolsUsed;

  bool get isUser => role == 'user';

  factory AgentMessage.fromJson(Map<String, dynamic> json) {
    return AgentMessage(
      role: json['role'] as String? ?? 'assistant',
      text: json['text'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      toolsUsed: (json['tools_used'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e is Map<String, dynamic> ? (e['tool_name']?.toString() ?? '') : e.toString())
          .where((name) => name.isNotEmpty)
          .toList(),
    );
  }
}
