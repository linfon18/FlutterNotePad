import 'package:flutter/material.dart';

import 'app_motion.dart';
import 'history_service.dart';
import 'settings_service.dart';

/// 历史修改对话框：查看、预览、恢复、删除与清空当前文档的历史版本
class HistoryDialog extends StatefulWidget {
  final String documentKey;
  final String documentLabel;
  final String Function() currentTextProvider;
  final Future<void> Function(String content) onRestore;

  const HistoryDialog({
    super.key,
    required this.documentKey,
    required this.documentLabel,
    required this.currentTextProvider,
    required this.onRestore,
  });

  @override
  State<HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends State<HistoryDialog> {
  final HistoryService _historyService = HistoryService();
  List<HistoryEntry> _entries = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final entries =
        await _historyService.listSnapshots(widget.documentKey);
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  void _toast(String message, {Color? color}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(milliseconds: 1400),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveSnapshot() async {
    if (_busy) return;
    final content = widget.currentTextProvider();
    setState(() => _busy = true);
    final added = content.isEmpty
        ? false
        : await _historyService.addSnapshot(widget.documentKey, content);
    if (!mounted) return;
    setState(() => _busy = false);
    if (content.isEmpty) {
      _toast('当前内容为空，无需保存快照');
    } else {
      _toast(added ? '已保存当前快照' : '内容与最新快照相同');
    }
    if (added) await _reload();
  }

  Future<void> _restore(HistoryEntry entry) async {
    if (_busy) return;
    setState(() => _busy = true);
    final content =
        await _historyService.readSnapshot(widget.documentKey, entry.id);
    if (!mounted) return;
    if (content == null) {
      setState(() => _busy = false);
      _toast('无法读取该历史版本');
      return;
    }
    await widget.onRestore(content);
    if (!mounted) return;
    setState(() => _busy = false);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete(HistoryEntry entry) async {
    await _historyService.deleteSnapshot(widget.documentKey, entry.id);
    if (!mounted) return;
    setState(() {
      _entries = _entries.where((e) => e.id != entry.id).toList();
    });
    _toast('已删除该历史版本');
  }

  Future<void> _clearAll() async {
    final settings = SettingsService().settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final confirmed = await showSmoothDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Text(
          '清空历史版本',
          style: TextStyle(color: onSurfaceColor),
        ),
        content: Text(
          '将删除当前文档的全部 ${_entries.length} 个历史版本，且无法恢复。',
          style: TextStyle(
            color: isDark ? const Color(0xFFCAC4D0) : const Color(0xFF49454F),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              '取消',
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF938F99)
                    : const Color(0xFF79747E),
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('清空', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _historyService.clearSnapshots(widget.documentKey);
    if (!mounted) return;
    setState(() => _entries = const []);
    _toast('已清空历史版本');
  }

  Future<void> _showPreview(HistoryEntry entry) async {
    final settings = SettingsService().settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final content =
        await _historyService.readSnapshot(widget.documentKey, entry.id);
    if (!mounted || content == null) return;
    await showSmoothDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.description_outlined, color: accentColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '历史版本 · ${_formatTime(entry.time)}',
                style: TextStyle(fontSize: 16, color: onSurfaceColor),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  fontFamily: 'Consolas',
                  color: onSurfaceColor,
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              '关闭',
              style: TextStyle(color: onSurfaceColor.withValues(alpha: 0.65)),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _restore(entry);
            },
            child: Text('恢复此版本', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Widget _buildBody(
    Color accentColor,
    Color onSurfaceColor,
  ) {
    if (_loading) {
      return const SizedBox(
        height: 160,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_entries.isEmpty) {
      return SizedBox(
        height: 180,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.history_toggle_off,
                size: 48,
                color: onSurfaceColor.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 12),
              Text(
                '暂无历史版本',
                style: TextStyle(
                  fontSize: 14,
                  color: onSurfaceColor.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '保存文件、自动保存或点击“保存当前快照”后会自动记录',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: onSurfaceColor.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _entries.length,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          color: onSurfaceColor.withValues(alpha: 0.08),
        ),
        itemBuilder: (context, index) {
          final entry = _entries[index];
          final preview = entry.preview.isEmpty ? '(无预览)' : entry.preview;
          return ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(
              Icons.history,
              size: 20,
              color: accentColor.withValues(alpha: 0.85),
            ),
            title: Row(
              children: [
                Text(
                  _formatTime(entry.time),
                  style: TextStyle(fontSize: 13, color: onSurfaceColor),
                ),
                if (index == 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '最新',
                      style: TextStyle(fontSize: 9, color: accentColor),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${_formatSize(entry.bytes)} · $preview',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.3,
                  color: onSurfaceColor.withValues(alpha: 0.55),
                ),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: _busy ? null : () => _restore(entry),
                  tooltip: '恢复此版本',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.restore, size: 18, color: accentColor),
                ),
                IconButton(
                  onPressed: _busy ? null : () => _delete(entry),
                  tooltip: '删除此版本',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: onSurfaceColor.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
            onTap: _busy ? null : () => _showPreview(entry),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = SettingsService().settings;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final isDark = settings.effectiveDarkMode;
    final surfaceColor =
        isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);

    return AlertDialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      scrollable: true,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.history, color: accentColor),
              const SizedBox(width: 8),
              Text(
                '历史修改',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: onSurfaceColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.description_outlined,
                size: 14,
                color: onSurfaceColor.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.documentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurfaceColor.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: _buildBody(accentColor, onSurfaceColor),
      ),
      actions: [
        TextButton.icon(
          onPressed: _busy ? null : _saveSnapshot,
          icon: const Icon(Icons.bookmark_add_outlined, size: 16),
          label: const Text('保存当前快照'),
          style: TextButton.styleFrom(foregroundColor: accentColor),
        ),
        if (_entries.isNotEmpty)
          TextButton(
            onPressed: _busy ? null : _clearAll,
            child: Text(
              '清空历史',
              style: TextStyle(
                color: onSurfaceColor.withValues(alpha: 0.65),
              ),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            '关闭',
            style: TextStyle(color: onSurfaceColor.withValues(alpha: 0.65)),
          ),
        ),
      ],
    );
  }
}
