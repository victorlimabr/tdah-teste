# Integração do chat de IA (MVVM) — guia para colar

Fluxo: `ChatService` (HTTP → backend) → `ChatRepository` (id anônimo) →
`ChatViewModel` (`ChangeNotifier`) → `ChatScreen`. Nova rota `/chat`, com entrada
pelo botão "Tirar dúvidas" na tela de resultado.

> Os arquivos abaixo **já existem** nesta branch: `chat_message.dart`,
> `chat_service.dart`, `chat_repository.dart`, `chat_view_model.dart`,
> `chat_screen.dart`. Falta só ligar nos arquivos existentes (abaixo) — feito
> apenas **com o ok do dono**, pois mexe em `main.dart`, `app_router.dart`,
> `routes.dart` e `result_screen.dart`.

## 1. `lib/main.dart` — providers

No `MultiProvider`, adicione o serviço e o repositório. Para o protótipo use
`FakeChatService` (roda offline); troque por `HttpChatService` quando o Worker
estiver no ar.

```dart
import 'data/services/chat_service.dart';
import 'data/repositories/chat_repository.dart';

// dentro de providers: [...]
Provider<ChatService>(
  // Protótipo: offline. Produção: HttpChatService(endpoint: Uri.parse('.../chat')).
  create: (_) => FakeChatService(),
),
Provider<ChatRepository>(
  create: (context) => ChatRepository(context.read<ChatService>()),
),
```

## 2. `lib/routing/routes.dart` — constante da rota

```dart
static const chat = '/chat';
```

## 3. `lib/routing/app_router.dart` — rota com o ViewModel

O `ChatViewModel` é criado por navegação (escopo da tela) e recebe o resumo
**anônimo** do resultado a partir do `QuizViewModel`.

```dart
import 'package:provider/provider.dart';
import '../ui/chat/view/chat_screen.dart';
import '../ui/chat/view_model/chat_view_model.dart';
import '../data/repositories/chat_repository.dart';
import '../ui/quiz/view_model/quiz_view_model.dart';

GoRoute(
  path: Routes.chat,
  builder: (context, state) => ChangeNotifierProvider(
    create: (ctx) => ChatViewModel(
      ctx.read<ChatRepository>(),
      resultContext: ctx.read<QuizViewModel>().chatResultContext(),
    ),
    child: const ChatScreen(),
  ),
),
```

## 4. `lib/ui/quiz/view_model/quiz_view_model.dart` — resumo anônimo

Exponha o contexto **sem PII** do resultado: só o id do teste e a faixa. O
backend aceita apenas esses dois campos e monta o texto por conta própria
(nada de texto livre do app vai para o system prompt).

```dart
import '../../../data/models/chat_result_context.dart';

/// Contexto anônimo do resultado para o chat (null se não há teste concluído).
ChatResultContext? chatResultContext() {
  final current = assessment;
  if (current == null) return null;
  return ChatResultContext(testId: current.id, positive: result.isPositive);
}
```

## 5. `lib/ui/quiz/view/result_screen.dart` — botão de entrada

Dentro da `Column` dos botões (antes do `PrimaryButton` "Finalizar"):

```dart
TonalButton(
  label: 'Tirar dúvidas sobre TDAH',
  onPressed: () => context.push(Routes.chat),
),
const SizedBox(height: 12),
```

## 6. Produção: trocar o serviço fake pelo real

```dart
Provider<ChatService>(
  create: (_) => HttpChatService(
    endpoint: Uri.parse('https://foco-chat.SEU-SUBDOMINIO.workers.dev/chat'),
  ),
),
```

## Checklist

- [ ] Worker publicado (ver `backend/README.md`) e endpoint copiado.
- [ ] `FakeChatService` → `HttpChatService` no `main.dart`.
- [ ] Rota `/chat` registrada e botão "Tirar dúvidas" visível no resultado.
- [ ] Política de privacidade atualizada (processamento por IA terceirizada).
- [ ] Testes: `ChatViewModel` (envio, erro, limite) e widget da `ChatScreen`.
```
