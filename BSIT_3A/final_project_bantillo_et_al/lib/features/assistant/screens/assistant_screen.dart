// AI style assistant: a chat where customers ask about outfits and
// renting. Messages go to AssistantService; AI replies carry the
// "AI-generated" label, and failures show a notice with Retry.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/widgets/ai_label.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';
import 'package:orange150_rental/core/widgets/contact_shop.dart';
import 'package:orange150_rental/features/assistant/services/assistant_service.dart';

/// The AI style assistant chat screen (customer side).
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

/// One chat bubble: who sent it and whether it is an AI reply or an error.
class _ChatMessage {
  final String text;
  final bool isUser;
  final bool isError;

  /// True only for replies that came from the AI (not the fixed welcome
  /// text or error notices). These show the "AI-generated" label.
  final bool isAi;

  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
    this.isAi = false,
  });
}

/// State for [AssistantScreen]: the message list, the input and the send flow.
class _AssistantScreenState extends State<AssistantScreen> {
  final AssistantService _assistantService = AssistantService();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      text:
          "Hi! Welcome to Orange 150! 🍊 I'm your style assistant. "
          "I can help you find outfits, explore styles, and answer "
          "questions about renting. What are you dressing up for?",
      isUser: false,
    ),
  ];

  bool _isLoading = false;
  String? _failedMessage;

  final List<String> _suggestions = [
    'What should I wear to a debut?',
    'Help me find a gown',
    'What sizes are available?',
    'How does renting work?',
  ];

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Scrolls to the newest message after the next frame.
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Sends the typed text (or [suggestedMessage]) to the assistant.
  /// [retry] resends without adding the user bubble again.
  Future<void> _sendMessage({
    String? suggestedMessage,
    bool retry = false,
  }) async {
    final message = (suggestedMessage ?? _controller.text).trim();

    // Ignore blank input and double sends while a reply is loading.
    if (message.isEmpty || _isLoading) return;

    // Show the user's bubble right away and switch to the loading state.
    setState(() {
      if (!retry) {
        _messages.add(_ChatMessage(text: message, isUser: true));
      }
      _controller.clear();
      _isLoading = true;
      _failedMessage = null;
    });

    _scrollToBottom();

    try {
      final reply = await _assistantService.sendMessage(message);

      // The user may have left the screen while waiting.
      if (!mounted) return;

      setState(() {
        _messages.add(_ChatMessage(text: reply, isUser: false, isAi: true));
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      // Error state: keep the message so Retry can resend it.
      setState(() {
        _isLoading = false;
        _failedMessage = message;
        _messages.add(
          _ChatMessage(
            text: error is AssistantException
                ? error.message
                : "I couldn't connect right now. Please try again.",
            isUser: false,
            isError: true,
          ),
        );
      });
    }

    _scrollToBottom();
  }

  /// Removes the last error and resends the message that failed.
  void _retryMessage() {
    final message = _failedMessage;
    if (message == null || _isLoading) return;

    setState(() {
      final errorIndex = _messages.lastIndexWhere((message) => message.isError);
      if (errorIndex >= 0) _messages.removeAt(errorIndex);
      _failedMessage = null;
    });

    _sendMessage(suggestedMessage: message, retry: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      // Figma "AI Assistant": red header, cream avatar, bold white title.
      appBar: AppBar(
        backgroundColor: CustomerColors.header,
        foregroundColor: Colors.white,
        titleTextStyle: CustomerColors.headerTitle,
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFFBEEE2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_awesome,
                color: CustomerColors.brand,
              ),
            ),
            const SizedBox(width: 12),
            const Text('AI Assistant'),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: const Color(0xFFFDF3E1),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: AppColors.maroon),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'AI-generated advice. Please verify rental details '
                    'with Orange 150.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                // UI audit #9: a human fallback, always visible at the top
                // of the chat (opens a dialog with Call and Copy).
                const ContactShopButton(outlined: true),
              ],
            ),
          ),

          // The conversation; the typing bubble is an extra last row.
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length + (_isLoading ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isLoading && index == _messages.length) {
                  return _buildTypingIndicator();
                }

                final message = _messages[index];

                return _buildMessageBubble(message);
              },
            ),
          ),

          // Error state: offer to resend the failed message.
          if (_failedMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextButton.icon(
                onPressed: _retryMessage,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ),

          // Empty chat (only the welcome): suggested first questions.
          if (_messages.length == 1 && !_isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _suggestions.map((suggestion) {
                  return ActionChip(
                    label: Text(suggestion),
                    backgroundColor: const Color(0xFFFDF3E1),
                    onPressed: () => _sendMessage(suggestedMessage: suggestion),
                  );
                }).toList(),
              ),
            ),

          _buildInput(theme),
        ],
      ),
    );
  }

  /// One chat bubble: user messages on the right, assistant on the left.
  Widget _buildMessageBubble(_ChatMessage message) {
    final isUser = message.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser ? _userBubble : _botBubble,
          borderRadius: BorderRadius.circular(18).copyWith(
            bottomRight: isUser ? const Radius.circular(4) : null,
            bottomLeft: !isUser ? const Radius.circular(4) : null,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // AI replies: the shared "AI-generated" badge (UI audit #20).
            if (message.isAi)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: AiLabel(),
              )
            else if (!isUser)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, size: 14, color: AppColors.maroon),
                    const SizedBox(width: 5),
                    Text(
                      message.isError ? 'Notice' : 'Orange 150',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.maroon,
                      ),
                    ),
                  ],
                ),
              ),
            Text(
              message.text,
              style: TextStyle(
                color: isUser ? Colors.white : Colors.black87,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The "Thinking..." bubble shown while a reply is loading.
  Widget _buildTypingIndicator() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _botBubble,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 16, color: AppColors.maroon),
            const SizedBox(width: 8),
            const Text('Thinking...'),
          ],
        ),
      ),
    );
  }

  /// The text field and Send button at the bottom.
  Widget _buildInput(ThemeData theme) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Ask about outfits or rental...',
                  filled: true,
                  fillColor: const Color(0xFFF0F0F0),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFD9D9D9)),
                  ),
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _isLoading ? null : () => _sendMessage(),
              tooltip: 'Send message', // UI audit #39
              icon: const Icon(Icons.send_rounded),
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: const Color(0xFF8B1A2B),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Figma chat bubble colors. White on the orange bubble is about 4.6:1.
const Color _userBubble = Color(0xFFD9480F);
const Color _botBubble = Color(0xFFF2F2F2);
