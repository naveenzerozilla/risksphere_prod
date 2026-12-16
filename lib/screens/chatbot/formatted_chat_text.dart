import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../design_system/primitives/app_colors.dart';

/// FormattedChatText parses and beautifies AI chatbot markdown outputs
/// supporting bold text (**bold**), italics (*italic* or _italic_),
/// section headers (###, ##, #), bullet points (*, -, •), numbered lists,
/// and paragraph spacing.
class FormattedChatText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Color? accentColor;

  const FormattedChatText({
    super.key,
    required this.text,
    this.style,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return buildFormattedChatText(
      context,
      text,
      accentColor: accentColor,
      baseTextStyle: style,
    );
  }
}

/// Animated 3-dot pulse typing indicator matching RiskSphere chatbot design.
class ChatbotTypingIndicator extends StatefulWidget {
  final Color? dotColor;

  const ChatbotTypingIndicator({
    super.key,
    this.dotColor,
  });

  @override
  State<ChatbotTypingIndicator> createState() => _ChatbotTypingIndicatorState();
}

class _ChatbotTypingIndicatorState extends State<ChatbotTypingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildDot(int index) {
    final double delay = index * 0.2;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double progress = (_controller.value - delay) % 1.0;
        final double scale = 1.0 + (0.35 * math.sin(progress * math.pi));
        final double opacity =
            (0.3 + 0.7 * math.sin(progress * math.pi)).clamp(0.3, 1.0);

        final color = widget.dotColor ?? AppColors.primaryMain;

        return Transform.scale(
          scale: scale,
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color.withValues(alpha: opacity),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: opacity * 0.4),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.dotColor ?? AppColors.primaryMain;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: activeColor.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildDot(0),
          const SizedBox(width: 6),
          _buildDot(1),
          const SizedBox(width: 6),
          _buildDot(2),
        ],
      ),
    );
  }
}

Widget buildFormattedChatText(
  BuildContext context,
  String rawText, {
  Color? accentColor,
  TextStyle? baseTextStyle,
}) {
  final accent = accentColor ?? AppColors.primaryMain;
  final baseStyle = baseTextStyle ??
      const TextStyle(
        color: Colors.white,
        fontSize: 13,
        height: 1.45,
      );
  final boldStyle = baseStyle.copyWith(
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );

  final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final blocks = normalized.split(RegExp(r'\n\s*\n'));

  final List<Widget> blockWidgets = [];

  for (int b = 0; b < blocks.length; b++) {
    final block = blocks[b].trim();
    if (block.isEmpty) continue;

    if (b > 0) {
      blockWidgets.add(const SizedBox(height: 8));
    }

    final lines = block.split('\n');
    final List<Widget> lineWidgets = [];

    for (int l = 0; l < lines.length; l++) {
      final line = lines[l].trimRight();
      final trimmed = line.trim();

      if (trimmed.isEmpty) continue;

      // 1. Headers (### Header, ## Header, # Header)
      if (trimmed.startsWith('#')) {
        final headerText = trimmed
            .replaceAll(RegExp(r'^#+\s*'), '')
            .replaceAll('**', '')
            .trim();
        lineWidgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Text(
              headerText,
              style: TextStyle(
                color: accent,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
              ),
            ),
          ),
        );
        continue;
      }

      // 2. Bullet Points (* item, - item, • item)
      final isBullet = RegExp(r'^[*-•]\s+').hasMatch(trimmed);
      if (isBullet) {
        final bulletContent = trimmed.replaceFirst(RegExp(r'^[*-•]\s+'), '');
        lineWidgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 6, right: 8),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: parseInlineMarkdown(
                        bulletContent,
                        defaultStyle: baseStyle,
                        boldStyle: boldStyle,
                        primaryColor: accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // 3. Numbered Lists (1. item, 2. item)
      final numberMatch = RegExp(r'^(\d+)[.)]\s+').firstMatch(trimmed);
      if (numberMatch != null) {
        final numStr = numberMatch.group(1);
        final listContent = trimmed.substring(numberMatch.group(0)!.length);
        lineWidgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 20,
                  child: Text(
                    '$numStr.',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: parseInlineMarkdown(
                        listContent,
                        defaultStyle: baseStyle,
                        boldStyle: boldStyle,
                        primaryColor: accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // 4. Regular Line / Paragraph
      lineWidgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: RichText(
            text: TextSpan(
              children: parseInlineMarkdown(
                trimmed,
                defaultStyle: baseStyle,
                boldStyle: boldStyle,
                primaryColor: accent,
              ),
            ),
          ),
        ),
      );
    }

    if (lineWidgets.isNotEmpty) {
      blockWidgets.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: lineWidgets,
        ),
      );
    }
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: blockWidgets,
  );
}

/// Parses inline markdown formatting (**bold**, *italic*, _italic_) into TextSpans.
List<InlineSpan> parseInlineMarkdown(
  String text, {
  TextStyle? defaultStyle,
  TextStyle? boldStyle,
  Color? primaryColor,
}) {
  final baseStyle = defaultStyle ??
      const TextStyle(color: Colors.white, fontSize: 13, height: 1.45);
  final bStyle = boldStyle ??
      baseStyle.copyWith(fontWeight: FontWeight.bold, color: Colors.white);

  final List<InlineSpan> spans = [];

  final RegExp exp = RegExp(r'(\*\*(.*?)\*\*|\*(.*?)\*|_(.*?)_)');
  int lastIndex = 0;

  for (final Match match in exp.allMatches(text)) {
    if (match.start > lastIndex) {
      spans.add(TextSpan(
        text: text.substring(lastIndex, match.start),
        style: baseStyle,
      ));
    }

    final fullMatch = match.group(0) ?? '';
    if (fullMatch.startsWith('**') && fullMatch.endsWith('**')) {
      final content = match.group(2) ?? '';
      spans.add(TextSpan(
        text: content,
        style: bStyle,
      ));
    } else if ((fullMatch.startsWith('*') && fullMatch.endsWith('*')) ||
        (fullMatch.startsWith('_') && fullMatch.endsWith('_'))) {
      final content = match.group(3) ?? match.group(4) ?? '';
      spans.add(TextSpan(
        text: content,
        style: baseStyle.copyWith(fontStyle: FontStyle.italic),
      ));
    }

    lastIndex = match.end;
  }

  if (lastIndex < text.length) {
    spans.add(TextSpan(
      text: text.substring(lastIndex),
      style: baseStyle,
    ));
  }

  return spans;
}
