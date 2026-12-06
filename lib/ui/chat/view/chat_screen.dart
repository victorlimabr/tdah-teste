import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models/chat_message.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/tdah_logo.dart';
import '../view_model/chat_view_model.dart';

/// Tela do assistente de psicoeducação sobre TDAH ("Tirar dúvidas").
///
/// Apenas apresenta o estado do [ChatViewModel]: bolhas de conversa, campo de
/// envio, disclaimer e aviso de limite diário. As regras de segurança ficam
/// no backend (system prompt), não na UI.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send(ChatViewModel viewModel) async {
    final text = _controller.text;
    if (text.trim().isEmpty || !viewModel.canSend) return;
    _controller.clear();
    _scrollToBottomSoon();
    final sent = await viewModel.sendMessage(text);
    // Se falhou, devolve o texto ao campo (a não ser que já tenha outro).
    if (!sent && mounted && _controller.text.isEmpty) _controller.text = text;
  }

  void _scrollToBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<ChatViewModel>();
    final messages = viewModel.messages;
    _scrollToBottomSoon();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              remaining: viewModel.dailyRemaining,
              limit: viewModel.dailyLimit,
            ),
            const _Disclaimer(),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                itemCount: messages.length + (viewModel.isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == messages.length) return const _TypingBubble();
                  return _Bubble(message: messages[index]);
                },
              ),
            ),
            if (viewModel.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Text(
                  viewModel.error!,
                  style: const TextStyle(color: AppColors.optionText, fontSize: 12),
                ),
              ),
            _Composer(
              controller: _controller,
              enabled: !viewModel.limitReached,
              canSend: viewModel.canSend,
              onSend: () => _send(viewModel),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.remaining, this.limit});

  final int? remaining;

  /// Limite diário informado pelo backend.
  final int? limit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 20, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, color: AppColors.navy),
          ),
          const TdahLogo(),
          const Spacer(),
          if (remaining != null)
            Text(
              limit == null ? 'Restam $remaining' : 'Restam $remaining de $limit',
              style: const TextStyle(color: AppColors.optionText, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.selectedBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: AppColors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Conteúdo educativo. Não é diagnóstico e não substitui avaliação profissional.',
              style: TextStyle(color: AppColors.navy, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isUser ? AppColors.primary : AppColors.selectedBg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: isUser ? Colors.white : AppColors.navy,
            fontSize: 14,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.selectedBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const SizedBox(
          width: 18,
          height: 10,
          child: Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.canSend,
    required this.onSend,
  });

  final TextEditingController controller;

  /// Campo editável (só desliga ao atingir o limite diário). Fica habilitado
  /// durante o envio para não perder o foco e fechar o teclado.
  final bool enabled;

  /// Se o botão de enviar está ativo (sem envio em andamento).
  final bool canSend;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              // Sem isto, a ação "enviar" do teclado tira o foco e o fecha.
              onEditingComplete: () {},
              style: const TextStyle(color: AppColors.navy, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Escreva sua dúvida…',
                hintStyle: const TextStyle(color: Color(0xFFABB7C2), fontSize: 14),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(50),
                  borderSide: const BorderSide(color: AppColors.optionBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(50),
                  borderSide: const BorderSide(color: AppColors.primary),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(50),
                  borderSide: const BorderSide(color: AppColors.optionBorder),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: canSend ? AppColors.primary : AppColors.stepInactive,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: canSend ? onSend : null,
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(Icons.arrow_upward, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
