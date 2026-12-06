import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/chat_message.dart';

/// Resposta do assistente, já com o saldo de uso do dia.
class ChatReply {
  const ChatReply({required this.text, this.dailyRemaining});

  final String text;

  /// Quantas mensagens ainda restam hoje (null se o backend não informar).
  final int? dailyRemaining;
}

/// Erro ao falar com o backend do chat. [limitReached] indica que o usuário
/// bateu o limite diário (HTTP 429) — a UI mostra um aviso amigável.
class ChatException implements Exception {
  const ChatException(this.message, {this.limitReached = false});

  final String message;
  final bool limitReached;

  @override
  String toString() => message;
}

/// Contrato do serviço de chat. A implementação real conversa com o backend
/// serverless (que guarda a chave do LLM e aplica o rate limit). A chave da
/// API **nunca** fica no app.
abstract class ChatService {
  /// Envia o histórico da conversa e devolve a resposta do assistente.
  ///
  /// [resultContext] é um resumo **anônimo** do resultado do teste (sem PII),
  /// usado só como contexto. [anonymousId] identifica o dispositivo para o
  /// rate limit diário.
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    String? resultContext,
  });
}

/// Implementação fake para o protótipo: roda offline, sem backend nem LLM.
/// Útil para validar a UX da tela antes de subir a função serverless.
class FakeChatService implements ChatService {
  FakeChatService({this.delay = const Duration(milliseconds: 700)});

  final Duration delay;
  int _remaining = 10;

  @override
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    String? resultContext,
  }) async {
    await Future<void>.delayed(delay);
    if (_remaining <= 0) {
      throw const ChatException(
        'Você atingiu o limite de mensagens de hoje. Volte amanhã.',
        limitReached: true,
      );
    }
    _remaining--;
    return ChatReply(
      text:
          'Posso explicar isso de forma geral e educativa. Lembre-se: isto não '
          'é um diagnóstico — quem avalia e conclui é um profissional '
          '(psiquiatra, neurologista ou psicólogo). Quer que eu detalhe algum '
          'ponto?',
      dailyRemaining: _remaining,
    );
  }
}

/// Implementação real (esqueleto): chama o backend serverless via HTTP.
/// Usa `dart:io` para não exigir dependência nova no protótipo; em produção,
/// prefira o pacote `http` ou `dio`.
class HttpChatService implements ChatService {
  HttpChatService({required this.endpoint});

  /// Ex.: https://foco-chat.SEU-SUBDOMINIO.workers.dev/chat
  final Uri endpoint;

  @override
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    String? resultContext,
  }) async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(endpoint);
      request.headers.contentType = ContentType.json;
      // Id anônimo: o backend conta o uso diário por este id (não é PII).
      request.headers.set('x-anon-id', anonymousId);
      request.add(utf8.encode(jsonEncode({
        'resultContext': resultContext,
        'messages': history
            .map((m) => {
                  'role': m.isUser ? 'user' : 'assistant',
                  'text': m.text,
                })
            .toList(),
      })));

      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      if (response.statusCode == 429) {
        throw const ChatException(
          'Você atingiu o limite de mensagens de hoje. Volte amanhã.',
          limitReached: true,
        );
      }
      if (response.statusCode != 200) {
        throw ChatException('Não foi possível responder agora (${response.statusCode}).');
      }

      final json = jsonDecode(body) as Map<String, dynamic>;
      return ChatReply(
        text: (json['reply'] as String?)?.trim() ?? '',
        dailyRemaining: json['remaining'] as int?,
      );
    } on SocketException {
      throw const ChatException('Sem conexão. Verifique a internet e tente de novo.');
    } finally {
      client.close();
    }
  }
}
