/// Contexto **anônimo** do resultado enviado ao chat: só o teste e a faixa.
///
/// O backend aceita apenas estes campos e monta o texto do contexto por conta
/// própria, então nenhum texto livre do app chega ao system prompt.
class ChatResultContext {
  const ChatResultContext({required this.testId, required this.positive});

  /// Id do teste (`asrs18` ou `snap18`, ver `Assessment.id`).
  final String testId;

  /// Se a triagem deu positiva.
  final bool positive;

  Map<String, Object> toJson() => {'test': testId, 'positive': positive};
}
