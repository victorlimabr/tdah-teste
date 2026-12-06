import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tdah_teste/data/models/chat_message.dart';
import 'package:tdah_teste/data/models/chat_result_context.dart';
import 'package:tdah_teste/data/repositories/chat_repository.dart';
import 'package:tdah_teste/data/services/chat_service.dart';
import 'package:tdah_teste/ui/chat/view/chat_screen.dart';
import 'package:tdah_teste/ui/chat/view_model/chat_view_model.dart';

/// Serviço falso que registra o que recebeu e responde ou falha sob comando.
class _RecordingService implements ChatService {
  List<ChatMessage>? lastHistory;
  ChatException? failWith;

  @override
  Future<ChatReply> send({
    required List<ChatMessage> history,
    required String anonymousId,
    ChatResultContext? resultContext,
  }) async {
    lastHistory = history;
    final error = failWith;
    if (error != null) throw error;
    return const ChatReply(text: 'resposta', dailyRemaining: 4, dailyLimit: 5);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ChatViewModel', () {
    late _RecordingService service;
    late ChatViewModel viewModel;

    setUp(() {
      service = _RecordingService();
      viewModel = ChatViewModel(ChatRepository(service));
    });

    test('adiciona pergunta e resposta e guarda saldo e limite', () async {
      expect(await viewModel.sendMessage('O que é TDAH?'), isTrue);

      expect(viewModel.messages.map((m) => m.text),
          ['Oi! Posso explicar o que o teste mede e tirar dúvidas sobre TDAH. '
              'Sobre o que você quer saber?', 'O que é TDAH?', 'resposta']);
      expect(viewModel.dailyRemaining, 4);
      expect(viewModel.dailyLimit, 5);
    });

    test('falha retira a pergunta do histórico para não ficar órfã', () async {
      service.failWith = const ChatException('Sem conexão.');

      expect(await viewModel.sendMessage('pergunta'), isFalse);

      expect(viewModel.messages, hasLength(1));
      expect(viewModel.error, 'Sem conexão.');
      expect(viewModel.canSend, isTrue);
    });

    test('limite diário bloqueia novos envios e zera o saldo', () async {
      service.failWith = const ChatException('Limite.', limitReached: true);

      await viewModel.sendMessage('pergunta');

      expect(viewModel.limitReached, isTrue);
      expect(viewModel.dailyRemaining, 0);
      expect(viewModel.canSend, isFalse);
    });
  });

  test('ChatRepository envia só as mensagens mais recentes', () async {
    final service = _RecordingService();
    final history = List.generate(
      30,
      (i) => ChatMessage(
        role: i.isEven ? ChatRole.user : ChatRole.assistant,
        text: 'm$i',
      ),
    );

    await ChatRepository(service).send(history: history);

    expect(service.lastHistory, hasLength(ChatRepository.maxHistory));
    expect(service.lastHistory!.last.text, 'm29');
  });

  group('HttpChatService', () {
    final endpoint = Uri.parse('https://example.test/chat');
    const history = [ChatMessage(role: ChatRole.user, text: 'Oi')];

    Future<ChatReply> send(http.Client client, {Duration? timeout}) {
      return HttpChatService(
        endpoint: endpoint,
        client: client,
        timeout: timeout ?? const Duration(seconds: 30),
      ).send(
        history: history,
        anonymousId: 'abcdef0123456789',
        resultContext: const ChatResultContext(testId: 'asrs18', positive: true),
      );
    }

    test('envia contexto estruturado e decodifica UTF-8 sem charset', () async {
      late Map<String, dynamic> sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        expect(request.headers['x-anon-id'], 'abcdef0123456789');
        return http.Response.bytes(
          utf8.encode('{"reply":"atenção","remaining":3,"limit":10}'),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final reply = await send(client);

      expect(sent['resultContext'], {'test': 'asrs18', 'positive': true});
      expect(reply.text, 'atenção');
      expect(reply.dailyRemaining, 3);
      expect(reply.dailyLimit, 10);
    });

    test('429 vira limite atingido', () async {
      final client = MockClient((_) async => http.Response('{}', 429));
      await expectLater(
        send(client),
        throwsA(isA<ChatException>()
            .having((e) => e.limitReached, 'limitReached', isTrue)),
      );
    });

    test('estoura o tempo limite em vez de travar', () async {
      final client = MockClient((_) => Completer<http.Response>().future);
      await expectLater(
        send(client, timeout: const Duration(milliseconds: 50)),
        throwsA(isA<ChatException>()),
      );
    });

    test('erro de rede vira mensagem amigável', () async {
      final client = MockClient((_) async => throw http.ClientException('off'));
      await expectLater(send(client), throwsA(isA<ChatException>()));
    });
  });

  testWidgets('falha devolve o texto ao campo e o mantém editável',
      (WidgetTester tester) async {
    final service = _RecordingService()
      ..failWith = const ChatException('Sem conexão.');

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ChatViewModel(ChatRepository(service)),
        child: const MaterialApp(home: ChatScreen()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'minha dúvida');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'minha dúvida');
    expect(field.enabled, isNot(false));
    expect(find.text('Sem conexão.'), findsOneWidget);
  });
}
