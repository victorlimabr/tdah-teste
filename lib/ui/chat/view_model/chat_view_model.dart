import 'package:flutter/foundation.dart';

import '../../../data/models/chat_message.dart';
import '../../../data/models/chat_result_context.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/services/chat_service.dart';

/// Estado da tela de chat de psicoeducação.
///
/// Mantém o histórico de mensagens, o estado de envio e o saldo diário. Toda
/// a lógica de segurança (guardrails, recusas, protocolo de crise) vive no
/// **backend**, não aqui.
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

  /// Teste e faixa do resultado (sem PII), usados como contexto.
  final ChatResultContext? resultContext;

  final List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  bool _isSending = false;
  bool get isSending => _isSending;

  int? _dailyRemaining;
  int? get dailyRemaining => _dailyRemaining;

  int? _dailyLimit;
  int? get dailyLimit => _dailyLimit;

  bool _limitReached = false;
  bool get limitReached => _limitReached;

  String? _error;
  String? get error => _error;

  /// Só deixa enviar se não houver envio em andamento nem limite atingido.
  bool get canSend => !_isSending && !_limitReached;

  /// Envia uma mensagem do usuário e busca a resposta do assistente.
  ///
  /// Devolve `false` se não deu certo: a mensagem é retirada da conversa (para
  /// não ficar sem resposta no histórico) e a tela pode devolvê-la ao campo.
  Future<bool> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !canSend) return false;

    _error = null;
    final message = ChatMessage(role: ChatRole.user, text: trimmed);
    _messages.add(message);
    _isSending = true;
    notifyListeners();

    try {
      final reply = await _repository.send(
        history: _messages,
        resultContext: resultContext,
      );
      _messages.add(ChatMessage(role: ChatRole.assistant, text: reply.text));
      _dailyRemaining = reply.dailyRemaining ?? _dailyRemaining;
      _dailyLimit = reply.dailyLimit ?? _dailyLimit;
      return true;
    } on ChatException catch (e) {
      _messages.remove(message);
      _error = e.message;
      if (e.limitReached) {
        _limitReached = true;
        _dailyRemaining = 0;
      }
      return false;
    } catch (_) {
      _messages.remove(message);
      _error = 'Algo deu errado. Tente novamente.';
      return false;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }
}
