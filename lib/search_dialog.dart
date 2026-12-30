import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_motion.dart';
import 'settings_service.dart';

class SearchDialog extends StatefulWidget {
  final TextEditingController textController;
  final bool focusReplace;

  const SearchDialog({
    super.key,
    required this.textController,
    this.focusReplace = false,
  });

  @override
  State<SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<SearchDialog> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'search');
  final FocusNode _replaceFocus = FocusNode(debugLabel: 'replace');
  final SettingsService _settingsService = SettingsService();
  bool _caseSensitive = false;
  bool _wholeWord = false;
  int _currentMatchIndex = 0;
  List<TextRange> _matches = [];
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    final selection = widget.textController.selection;
    if (selection.isValid && !selection.isCollapsed) {
      final selected = selection.textInside(widget.textController.text);
      if (selected.isNotEmpty &&
          !selected.contains('\n') &&
          selected.length <= 200) {
        _searchController.text = selected;
      }
    }
    _searchController.addListener(_onSearchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_searchController.text.isNotEmpty) {
        _findMatches();
      }
      if (widget.focusReplace) {
        _replaceFocus.requestFocus();
      } else {
        _searchFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _replaceController.dispose();
    _searchFocus.dispose();
    _replaceFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    if (_searchController.text.isEmpty) {
      _findMatches();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 90), () {
      if (mounted) _findMatches();
    });
  }

  void _findMatches() {
    final searchText = _searchController.text;
    final fullText = widget.textController.text;

    if (searchText.isEmpty) {
      setState(() {
        _matches = [];
        _currentMatchIndex = 0;
      });
      return;
    }

    final matches = <TextRange>[];
    String sourceText = fullText;
    String targetText = searchText;

    if (!_caseSensitive) {
      sourceText = fullText.toLowerCase();
      targetText = searchText.toLowerCase();
    }

    final wordCharRegex = RegExp(r'[a-zA-Z0-9\u4e00-\u9fa5]');
    int start = 0;
    while (true) {
      final index = sourceText.indexOf(targetText, start);
      if (index == -1) break;

      if (_wholeWord) {
        final before = index > 0 ? fullText[index - 1] : ' ';
        final after = index + targetText.length < fullText.length
            ? fullText[index + targetText.length]
            : ' ';

        if (wordCharRegex.hasMatch(before) || wordCharRegex.hasMatch(after)) {
          start = index + 1;
          continue;
        }
      }

      matches.add(TextRange(
        start: index,
        end: index + searchText.length,
      ));
      start = index + 1;
    }

    setState(() {
      _matches = matches;
      if (_currentMatchIndex >= _matches.length) {
        _currentMatchIndex = _matches.isEmpty ? 0 : _matches.length - 1;
      }
    });

    _selectCurrentMatch();
  }

  void _selectCurrentMatch() {
    if (_matches.isEmpty || _currentMatchIndex >= _matches.length) return;

    final match = _matches[_currentMatchIndex];
    widget.textController.selection = TextSelection(
      baseOffset: match.start,
      extentOffset: match.end,
    );
  }

  void _nextMatch() {
    if (_matches.isEmpty) return;
    setState(() {
      _currentMatchIndex = (_currentMatchIndex + 1) % _matches.length;
    });
    _selectCurrentMatch();
  }

  void _previousMatch() {
    if (_matches.isEmpty) return;
    setState(() {
      _currentMatchIndex =
          (_currentMatchIndex - 1 + _matches.length) % _matches.length;
    });
    _selectCurrentMatch();
  }

  void _replaceCurrent() {
    if (_matches.isEmpty ||
        _currentMatchIndex < 0 ||
        _currentMatchIndex >= _matches.length) {
      return;
    }
    final fullText = widget.textController.text;
    final match = _matches[_currentMatchIndex];
    if (match.end > fullText.length || match.start > match.end) {
      _findMatches();
      return;
    }
    final replacement = _replaceController.text;
    final newText = fullText.replaceRange(match.start, match.end, replacement);
    widget.textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: match.start + replacement.length,
      ),
    );
    _findMatches();
  }

  void _replaceAll() {
    if (_matches.isEmpty) return;
    final fullText = widget.textController.text;
    final replacement = _replaceController.text;
    final buffer = StringBuffer();
    int last = 0;
    int count = 0;
    for (final match in _matches) {
      if (match.start < last || match.end > fullText.length) continue;
      buffer.write(fullText.substring(last, match.start));
      buffer.write(replacement);
      last = match.end;
      count++;
    }
    buffer.write(fullText.substring(last));
    widget.textController.value = TextEditingValue(
      text: buffer.toString(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _findMatches();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('已替换 $count 处'),
        duration: const Duration(milliseconds: 1300),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settingsService.settings;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final isDark = settings.effectiveDarkMode;
    final surfaceColor =
        isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final maxWidth =
        (MediaQuery.sizeOf(context).width - 80).clamp(280.0, 540.0).toDouble();

    return Dialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: maxWidth,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '查找与替换',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: onSurfaceColor,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: onSurfaceColor),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Focus(
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.enter &&
                    HardwareKeyboard.instance.isShiftPressed) {
                  _previousMatch();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _nextMatch(),
                style: TextStyle(color: onSurfaceColor),
                decoration: _inputDecoration(
                  hint: '输入要查找的内容...',
                  icon: Icons.search,
                  accentColor: accentColor,
                  onSurfaceColor: onSurfaceColor,
                  suffix: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear,
                            color: onSurfaceColor.withValues(alpha: 0.5),
                          ),
                          onPressed: () {
                            _searchController.clear();
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Focus(
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.enter) {
                  _replaceCurrent();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                controller: _replaceController,
                focusNode: _replaceFocus,
                style: TextStyle(color: onSurfaceColor),
                onSubmitted: (_) => _replaceCurrent(),
                decoration: _inputDecoration(
                  hint: '替换为...',
                  icon: Icons.find_replace,
                  accentColor: accentColor,
                  onSurfaceColor: onSurfaceColor,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildCheckbox(
                  label: '区分大小写',
                  value: _caseSensitive,
                  onChanged: (value) {
                    setState(() {
                      _caseSensitive = value ?? false;
                    });
                    _findMatches();
                  },
                  accentColor: accentColor,
                  onSurfaceColor: onSurfaceColor,
                ),
                const SizedBox(width: 16),
                _buildCheckbox(
                  label: '全字匹配',
                  value: _wholeWord,
                  onChanged: (value) {
                    setState(() {
                      _wholeWord = value ?? false;
                    });
                    _findMatches();
                  },
                  accentColor: accentColor,
                  onSurfaceColor: onSurfaceColor,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AnimatedSwitcher(
                  duration: motionDuration(context, AppMotion.fast),
                  switchInCurve: AppMotion.silk,
                  switchOutCurve: AppMotion.easeIn,
                  child: Text(
                    _matches.isEmpty
                        ? '无匹配项'
                        : '${_currentMatchIndex + 1} / ${_matches.length}',
                    key: ValueKey<String>(
                      _matches.isEmpty
                          ? 'none'
                          : '$_currentMatchIndex/${_matches.length}',
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      color: onSurfaceColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: _matches.isEmpty ? null : _previousMatch,
                      icon: Icon(
                        Icons.arrow_upward,
                        color: _matches.isEmpty
                            ? onSurfaceColor.withValues(alpha: 0.3)
                            : accentColor,
                      ),
                      tooltip: '上一个 (Shift+Enter)',
                    ),
                    IconButton(
                      onPressed: _matches.isEmpty ? null : _nextMatch,
                      icon: Icon(
                        Icons.arrow_downward,
                        color: _matches.isEmpty
                            ? onSurfaceColor.withValues(alpha: 0.3)
                            : accentColor,
                      ),
                      tooltip: '下一个 (Enter)',
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: _matches.isEmpty ? null : _replaceCurrent,
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('替换'),
                  style: TextButton.styleFrom(foregroundColor: accentColor),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _matches.isEmpty ? null : _replaceAll,
                  icon: const Icon(Icons.low_priority, size: 16),
                  label: const Text('全部替换'),
                  style: TextButton.styleFrom(foregroundColor: accentColor),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    required Color accentColor,
    required Color onSurfaceColor,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: onSurfaceColor.withValues(alpha: 0.5)),
      prefixIcon: Icon(icon, color: accentColor),
      suffixIcon: suffix,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: accentColor.withValues(alpha: 0.3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: onSurfaceColor.withValues(alpha: 0.2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: accentColor),
      ),
    );
  }

  Widget _buildCheckbox({
    required String label,
    required bool value,
    required ValueChanged<bool?> onChanged,
    required Color accentColor,
    required Color onSurfaceColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: value,
          onChanged: onChanged,
          activeColor: accentColor,
          checkColor:
              accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white,
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: onSurfaceColor,
          ),
        ),
      ],
    );
  }
}
