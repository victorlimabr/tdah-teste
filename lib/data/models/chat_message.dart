/// Papel de quem enviou a mensagem no chat de psicoeducação.
enum ChatRole { user, assistant }

/// Uma mensagem do chat (texto puro). Nenhum dado pessoal é guardado aqui.
class ChatMessage {
  const ChatMessage({required this.role, required this.text});

  final ChatRole role;
  final String text;

  bool get isUser => role == ChatRole.user;
}
