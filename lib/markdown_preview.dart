import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

class MarkdownPreview extends StatelessWidget {
  final String data;
  final bool isDark;
  final Color accentColor;
  final ScrollController? controller;
  final double fontSize;
  final String? baseDirectory;

  const MarkdownPreview({
    super.key,
    required this.data,
    required this.isDark,
    required this.accentColor,
    this.controller,
    this.fontSize = 15.0,
    this.baseDirectory,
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
              // GitHub Web 扩展集：任务列表、表格、脚注、删除线、自动链接、Emoji、警告块
              extensionSet: md.ExtensionSet.gitHubWeb,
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
                del: TextStyle(
                  fontSize: base,
                  color: secondaryColor,
                  decoration: TextDecoration.lineThrough,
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
                codeblockAlign: WrapAlignment.start,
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
                checkbox: TextStyle(
                  fontSize: base * 1.05,
                  color: accentColor,
                ),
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
              checkboxBuilder: (checked) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6, top: 1),
                  child: Icon(
                    checked ? Icons.check_box : Icons.check_box_outline_blank,
                    size: base * 1.05,
                    color: checked
                        ? accentColor
                        : secondaryColor.withValues(alpha: 0.6),
                  ),
                );
              },
              sizedImageBuilder: (config) => _buildImage(
                context,
                config,
                baseTextColor: baseTextColor,
                secondaryColor: secondaryColor,
                surfaceColor: codeBackground,
              ),
              onTapLink: (text, href, title) => _copyLink(context, href),
            ),
    );
  }

  void _copyLink(BuildContext context, String? href) {
    if (href == null || href.isEmpty) return;
    Clipboard.setData(ClipboardData(text: href));
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('链接已复制: $href'),
        duration: const Duration(milliseconds: 1400),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildImage(
    BuildContext context,
    MarkdownImageConfig config, {
    required Color baseTextColor,
    required Color secondaryColor,
    required Color surfaceColor,
  }) {
    final uri = config.uri;
    final alt = config.alt;
    final title = config.title;
    final fallbackLabel = (alt != null && alt.trim().isNotEmpty)
        ? alt.trim()
        : uri.path.isNotEmpty
            ? uri.path.split('/').last
            : '图片';

    Widget fallback({String? detail}) {
      return Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: surfaceColor.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: secondaryColor.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, size: 18, color: secondaryColor),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fallbackLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: baseTextColor),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: secondaryColor.withValues(alpha: 0.7),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final media = MediaQuery.maybeOf(context);
    final dpr = media?.devicePixelRatio ?? 1.0;
    final viewportWidth = media?.size.width ?? 800;
    final cacheWidth = (viewportWidth * dpr * 0.85).clamp(240, 1600).round();
    final cacheHeight = (cacheWidth * 1.2).round();

    final scheme = uri.scheme.toLowerCase();
    Widget image;

    if (scheme == 'http' || scheme == 'https') {
      image = Image.network(
        uri.toString(),
        fit: BoxFit.contain,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        errorBuilder: (_, __, ___) => fallback(detail: uri.toString()),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const SizedBox(
            width: 64,
            height: 64,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        },
      );
    } else if (scheme == 'data') {
      try {
        final bytes = uri.data?.contentAsBytes();
        if (bytes == null || bytes.isEmpty) {
          image = fallback(detail: '无效的 Data URI');
        } else {
          image = Image.memory(
            bytes,
            fit: BoxFit.contain,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            errorBuilder: (_, __, ___) => fallback(detail: '图片数据无法解析'),
          );
        }
      } catch (_) {
        image = fallback(detail: '无效的 Data URI');
      }
    } else {
      String? localPath;
      try {
        if (scheme == 'file') {
          localPath = uri.toFilePath();
        } else {
          localPath = Uri.decodeFull(uri.path);
        }
      } catch (_) {
        localPath = uri.path;
      }

      if (kIsWeb || localPath.isEmpty) {
        image = fallback(detail: localPath.isEmpty ? null : localPath);
      } else {
        final isAbsolute = localPath.startsWith('/') ||
            RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(localPath);
        if (!isAbsolute && baseDirectory != null && baseDirectory!.isNotEmpty) {
          localPath = '${baseDirectory!}/$localPath';
        }
        image = Image.file(
          File(localPath),
          fit: BoxFit.contain,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          errorBuilder: (_, __, ___) => fallback(detail: localPath),
        );
      }
    }

    Widget result = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: image,
    );

    if (config.width != null || config.height != null) {
      result = SizedBox(
        width: config.width,
        height: config.height,
        child: result,
      );
    }

    if (title != null && title.isNotEmpty) {
      result = Tooltip(message: title, child: result);
    }

    return result;
  }
}
