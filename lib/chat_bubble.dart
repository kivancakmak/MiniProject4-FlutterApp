import 'package:flutter/material.dart';

import 'theme.dart';

/// Tek bir sohbet mesaji. [isUser] true ise kullanici (YOU), degilse bot (MUNCH).
class ChatMessage {
  final String text;
  final bool isUser;
  final bool isError;

  const ChatMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
  });
}

/// Sohbet ciktilarinda gosterilen renkli baloncuk. Kullanici sagda, MUNCH solda.
class ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const ChatBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final label = isUser ? 'YOU' : 'MUNCH';

    final Color bubbleColor = message.isError
        ? const Color(0xFF5A1E1E)
        : (isUser ? AppColors.youBubble : AppColors.munchBubble);

    final Color borderColor =
        message.isError ? Colors.redAccent : AppColors.panelBorder;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppColors.accentSoft,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message.text,
              style: TextStyle(
                color: message.isError ? Colors.red.shade100 : Colors.white,
                fontStyle: FontStyle.italic,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
