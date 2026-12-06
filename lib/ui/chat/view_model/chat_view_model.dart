import 'package:flutter/foundation.dart';

import '../../../data/models/chat_message.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/services/chat_service.dart';

/// Estado da tela de chat de psicoeducação.
///
/// Mantém o histórico de mensagens, o estado de envio e o saldo diário. Toda
/// a lógica de segurança (guardrails, recusas, protocolo de crise) vive no
/// **system prompt do backend**, não aqui.
class ChatViewModel extends ChangeNotifier {
  ChatViewModel(this._repository, {this.resultContext}) {
    _messages.add(const ChatMessage(
      role: ChatRole.assistant,
      text:
          'Oi! Posso explicar o que o teste mede e tirar dúvidas sobre TDAH. '
          'Sobre o que você quer saber?',
    ));
  }

  final ChatRepository _repository;

  /// Resumo anônimo do resultado do teste (sem PII), usado como contexto.
  final String? resultContext;

  final List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  bool _isSending = false;
  bool get isSending => _isSending;

  int? _dailyRemaining;
  int? get dailyRemaining => _dailyRemaining;

  bool _limitReached = false;
  bool get limitReached => _limitReached;

  String? _error;
  String? get error => _error;

  /// Só deixa enviar se houver texto e nenhum envio em andamento.
  bool get canSend => !_isSending && !_limitReached;

  /// Envia uma mensagem do usuário e busca a resposta do assistente.
  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !canSend) return;

    _error = null;
    _messages.add(ChatMessage(role: ChatRole.user, text: trimmed));
    _isSending = true;
    notifyListeners();

    try {
      final reply = await _repository.send(
        history: _messages,
        resultContext: resultContext,
      );
      _messages.add(ChatMessage(role: ChatRole.assistant, text: reply.text));
      _dailyRemaining = reply.dailyRemaining;
    } on ChatException catch (e) {
      _error = e.message;
      _limitReached = e.limitReached;
    } catch (_) {
      _error = 'Algo deu errado. Tente novamente.';
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }
}
