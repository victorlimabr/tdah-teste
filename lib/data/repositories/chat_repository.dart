import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import '../services/chat_service.dart';

/// Faz a ponte entre o [ChatService] e a camada de UI.
///
/// Responsável por manter um **id anônimo** estável do dispositivo (usado
/// pelo backend para o rate limit diário). Esse id não é PII: é um número
/// aleatório guardado localmente, não identifica a pessoa.
class ChatRepository {
  ChatRepository(this._service);

  final ChatService _service;

  static const _anonIdKey = 'chat_anon_id';
  String? _anonId;

  /// Garante um id anônimo persistente para este dispositivo.
  Future<String> _ensureAnonId() async {
    if (_anonId != null) return _anonId!;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_anonIdKey);
    if (id == null) {
      final rand = Random.secure();
      id = List.generate(16, (_) => rand.nextInt(16).toRadixString(16)).join();
      await prefs.setString(_anonIdKey, id);
    }
    return _anonId = id;
  }

  /// Envia a conversa e devolve a resposta do assistente.
  Future<ChatReply> send({
    required List<ChatMessage> history,
    String? resultContext,
  }) async {
    final anonId = await _ensureAnonId();
    return _service.send(
      history: history,
      anonymousId: anonId,
      resultContext: resultContext,
    );
  }
}
