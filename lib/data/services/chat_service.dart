import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chat_message.dart';
import '../models/chat_result_context.dart';

/// Resposta do assistente, já com o saldo de uso do dia.
class ChatReply {
  const ChatReply({required this.text, this.dailyRemaining, this.dailyLimit});

  final String text;

  /// Quantas mensagens ainda restam hoje (null se o backend não informar).
  final int? dailyRemaining;

  /// Limite diário total configurado no backend (null se não informado).
  final int? dailyLimit;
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
  /// [resultContext] é o teste e a faixa do resultado (sem PII), usado só como
  /// contexto. [anonymousId] identifica o dispositivo para o rate limit diário.
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    ChatResultContext? resultContext,
  });
}

/// Implementação fake para o protótipo: roda offline, sem backend nem LLM.
/// Útil para validar a UX da tela antes de subir a função serverless.
class FakeChatService implements ChatService {
  FakeChatService({this.delay = const Duration(milliseconds: 700)});

  static const _limit = 10;

  final Duration delay;
  int _remaining = _limit;

  @override
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    ChatResultContext? resultContext,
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
      dailyLimit: _limit,
    );
  }
}

/// Implementação real: chama o backend serverless via HTTP (pacote `http`,
/// que funciona em mobile e web), com tempo limite para não travar a tela.
class HttpChatService implements ChatService {
  HttpChatService({
    required this.endpoint,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  /// Ex.: https://foco-chat.SEU-SUBDOMINIO.workers.dev/chat
  final Uri endpoint;

  /// Tempo máximo de espera pela resposta do backend.
  final Duration timeout;

  final http.Client _client;

  @override
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    ChatResultContext? resultContext,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            endpoint,
            headers: {
              'Content-Type': 'application/json',
              // Id anônimo: o backend conta o uso diário por este id (não é PII).
              'x-anon-id': anonymousId,
            },
            body: jsonEncode({
              'resultContext': resultContext?.toJson(),
              'messages': history
                  .map((m) => {
                        'role': m.isUser ? 'user' : 'assistant',
                        'text': m.text,
                      })
                  .toList(),
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ChatException('A resposta demorou demais. Tente de novo.');
    } on http.ClientException {
      throw const ChatException('Sem conexão. Verifique a internet e tente de novo.');
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 429:
        throw const ChatException(
          'Você atingiu o limite de mensagens de hoje. Volte amanhã.',
          limitReached: true,
        );
      case 503:
        throw const ChatException(
          'Muitas pessoas estão usando o assistente agora. Tente mais tarde.',
        );
      default:
        throw ChatException(
          'Não foi possível responder agora (${response.statusCode}).',
        );
    }

    // O backend não declara charset: decodifica os bytes como UTF-8 para não
    // corromper acentos.
    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return ChatReply(
      text: (json['reply'] as String?)?.trim() ?? '',
      dailyRemaining: json['remaining'] as int?,
      dailyLimit: json['limit'] as int?,
    );
  }
}
