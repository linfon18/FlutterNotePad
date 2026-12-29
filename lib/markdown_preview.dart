import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class MarkdownPreview extends StatelessWidget {
  final String data;
  final bool isDark;
  final Color accentColor;
  final ScrollController? controller;
  final double fontSize;

  const MarkdownPreview({
    super.key,
    required this.data,
    required this.isDark,
    required this.accentColor,
    this.controller,
    this.fontSize = 15.0,
  });

  @override
  Widget build(BuildContext context) {
    final baseTextColor = isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final secondaryColor = isDark ? const Color(0xFFCAC4D0) : const Color(0xFF49454F);
    final codeBackground = isDark ? const Color(0xFF2B2930) : const Color(0xFFE7E0EC);
    final blockquoteColor = isDark ? const Color(0xFF49454F) : const Color(0xFFE7E0EC);
    final base = fontSize;

    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.all(24),
      child: data.trim().isEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.article_outlined,
                      size: 48,
                      color: secondaryColor.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '没有可预览的内容',
                      style: TextStyle(
                        fontSize: 14,
                        color: secondaryColor.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : MarkdownBody(
              data: data,
              selectable: true,
              styleSheet: MarkdownStyleSheet(
                p: TextStyle(
                  fontSize: base,
                  height: 1.7,
                  color: baseTextColor,
                ),
                pPadding: const EdgeInsets.only(bottom: 6),
                h1: TextStyle(
                  fontSize: base * 1.85,
                  fontWeight: FontWeight.bold,
                  color: accentColor,
                  height: 1.4,
                ),
                h2: TextStyle(
                  fontSize: base * 1.6,
                  fontWeight: FontWeight.bold,
                  color: accentColor,
                  height: 1.4,
                ),
                h3: TextStyle(
                  fontSize: base * 1.35,
                  fontWeight: FontWeight.w600,
                  color: accentColor,
                  height: 1.4,
                ),
                h4: TextStyle(
                  fontSize: base * 1.2,
                  fontWeight: FontWeight.w600,
                  color: baseTextColor,
                  height: 1.4,
                ),
                h5: TextStyle(
                  fontSize: base * 1.05,
                  fontWeight: FontWeight.w600,
                  color: baseTextColor,
                  height: 1.4,
                ),
                h6: TextStyle(
                  fontSize: base * 0.95,
                  fontWeight: FontWeight.w600,
                  color: secondaryColor,
                  height: 1.4,
                ),
                em: TextStyle(
                  fontSize: base,
                  fontStyle: FontStyle.italic,
                  color: baseTextColor,
                ),
                strong: TextStyle(
                  fontSize: base,
                  fontWeight: FontWeight.bold,
                  color: baseTextColor,
                ),
                code: TextStyle(
                  fontSize: base - 1,
                  fontFamily: 'Consolas',
                  backgroundColor: codeBackground,
                  color: accentColor,
                ),
                codeblockPadding: const EdgeInsets.all(16),
                codeblockDecoration: BoxDecoration(
                  color: codeBackground,
                  borderRadius: BorderRadius.circular(8),
                ),
                blockquote: TextStyle(
                  fontSize: base,
                  fontStyle: FontStyle.italic,
                  color: secondaryColor,
                ),
                blockquotePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                blockquoteDecoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: accentColor, width: 4),
                  ),
                  color: blockquoteColor.withValues(alpha: 0.3),
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(6),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                listBullet: TextStyle(
                  fontSize: base,
                  color: accentColor,
                ),
                listIndent: 24,
                a: TextStyle(
                  fontSize: base,
                  color: accentColor,
                  decoration: TextDecoration.underline,
                ),
                tableHead: TextStyle(
                  fontSize: base,
                  fontWeight: FontWeight.bold,
                  color: baseTextColor,
                ),
                tableBody: TextStyle(
                  fontSize: base - 1,
                  color: baseTextColor,
                ),
                tableBorder: TableBorder.all(
                  color: secondaryColor.withValues(alpha: 0.3),
                  width: 1,
                ),
                tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                horizontalRuleDecoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: secondaryColor.withValues(alpha: 0.3), width: 1),
                  ),
                ),
              ),
            ),
    );
  }
}
