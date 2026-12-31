import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'app_info.dart';
import 'app_motion.dart';
import 'csharp_highlighter.dart';
import 'encoding_detector.dart';
import 'glass_backdrop.dart';
import 'history_dialog.dart';
import 'history_service.dart';
import 'json_formatter.dart';
import 'liquid_glass.dart';
import 'log_highlighter.dart';
import 'markdown_preview.dart';
import 'search_dialog.dart';
import 'settings_dialog.dart';
import 'settings_service.dart';

DecodedText _decodeBytesAuto(List<int> bytes) =>
    EncodingDetector.decodeWithInfo(bytes);

List<int> _encodeTextTask(List<Object> args) {
  final text = args[0] as String;
  final encoding = TextEncodingKind.values[args[1] as int];
  return EncodingDetector.encode(text, encoding);
}

class NotePadHome extends StatefulWidget {
  const NotePadHome({super.key});

  @override
  State<NotePadHome> createState() => _NotePadHomeState();
}

class _NotePadHomeState extends State<NotePadHome> with WindowListener {
  static const double _minFontSize = 10.0;
  static const double _maxFontSize = 32.0;
  static const double _defaultFontSize = 15.0;
  static const int _maxHighlightChars = 1500000;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'editor');
  final ScrollController _editorScrollController = ScrollController();
  final ScrollController _previewScrollController = ScrollController();
  final UndoHistoryController _undoController = UndoHistoryController();
  final SettingsService _settingsService = SettingsService();

  final ValueNotifier<String> _previewText = ValueNotifier<String>('');
  final ValueNotifier<EditorStats> _stats =
      ValueNotifier<EditorStats>(EditorStats.empty);
  final ValueNotifier<CursorInfo> _cursorInfo =
      ValueNotifier<CursorInfo>(const CursorInfo(line: 1, column: 1));

  late final Map<ShortcutActivator, VoidCallback> _shortcutBindings;
  int _loadGeneration = 0;

  String _currentFile = '';
  bool _isModified = false;
  bool _isMaximized = false;
  bool _isMarkdownPreview = false;
  bool _isSplitView = false;
  bool _isLogFile = false;
  bool _isJsonFile = false;
  bool _isJsonPreview = false;
  bool _isCSharpFile = false;
  bool _isHighlightPreview = false;
  bool _isLoading = false;
  bool _isCloseHandling = false;
  bool _syncingScroll = false;
  bool _isFullScreen = false;
  bool _isAlwaysOnTop = false;

  TextEncodingKind _fileEncoding = TextEncodingKind.utf8;

  String _lastText = '';
  Timer? _previewDebounce;
  Timer? _autoSaveTimer;
  DateTime _lastAutoSaveAt = DateTime.now();
  bool _autoSaving = false;

  int _cursorCacheOffset = 0;
  int _cursorCacheLine = 1;
  bool _cursorCacheValid = true;

  ImageProvider? _backgroundImage;
  String? _backgroundCacheKey;

  final GlobalKey _glassBackdropKey = GlobalKey();
  final GlassBackdropController _glassBackdropController =
      GlassBackdropController();
  Size? _lastGlassBackdropSize;
  Timer? _glassBackdropTimer;
  Timer? _glassBackdropLaterTimer;

  List<TextSpan>? _cachedLogSpans;
  String? _cachedLogText;
  bool? _cachedLogDark;

  List<TextSpan>? _cachedCSharpSpans;
  String? _cachedCSharpText;
  bool? _cachedCSharpDark;

  bool get _isDesktopPlatform {
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  bool get _isMarkdownFile {
    final lower = _currentFile.toLowerCase();
    return lower.endsWith('.md') ||
        lower.endsWith('.markdown') ||
        lower.endsWith('.mdown') ||
        lower.endsWith('.mkd') ||
        lower.endsWith('.mkdn') ||
        lower.endsWith('.mdx');
  }

  bool get _isMarkdownViewVisible => _isMarkdownPreview || _isSplitView;

  bool get _isHighlightViewVisible =>
      _isHighlightPreview && (_isLogFile || _isCSharpFile);

  bool get _isEditorVisible =>
      _isSplitView ||
      (!_isMarkdownPreview &&
          !(_isJsonPreview && _isJsonFile) &&
          !_isHighlightViewVisible);

  @override
  void initState() {
    super.initState();
    if (_isDesktopPlatform) {
      windowManager.addListener(this);
    }
    _controller.addListener(_onControllerChanged);
    _editorScrollController.addListener(_onEditorScroll);
    _previewScrollController.addListener(_onPreviewScroll);
    _settingsService.addListener(_onSettingsChanged);
    _refreshBackgroundImageCache();
    _shortcutBindings = _buildShortcuts();
    _autoSaveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _autoSaveTick(),
    );
    _focusEditorIfVisible();
    _scheduleGlassBackdropCapture();
  }

  @override
  void dispose() {
    if (_isDesktopPlatform) {
      windowManager.removeListener(this);
    }
    _previewDebounce?.cancel();
    _autoSaveTimer?.cancel();
    _glassBackdropTimer?.cancel();
    _glassBackdropLaterTimer?.cancel();
    _glassBackdropController.dispose();
    _controller.removeListener(_onControllerChanged);
    _editorScrollController.removeListener(_onEditorScroll);
    _previewScrollController.removeListener(_onPreviewScroll);
    _settingsService.removeListener(_onSettingsChanged);
    _controller.dispose();
    _focusNode.dispose();
    _editorScrollController.dispose();
    _previewScrollController.dispose();
    _undoController.dispose();
    _previewText.dispose();
    _stats.dispose();
    _cursorInfo.dispose();
    _backgroundImage?.evict();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // 文本状态与性能优化

  void _onControllerChanged() {
    final text = _controller.text;
    final textChanged = text != _lastText;
    if (textChanged) {
      _lastText = text;
      if (!_isModified) {
        setState(() => _isModified = true);
      }
      _previewDebounce?.cancel();
      final delay = text.length > 200000
          ? const Duration(milliseconds: 280)
          : text.length > 50000
              ? const Duration(milliseconds: 140)
              : const Duration(milliseconds: 60);
      _previewDebounce = Timer(delay, () {
        if (!mounted) return;
        // 仅在预览可见时保留/更新预览文本，避免隐藏视图占用旧版本字符串
        if (_isMarkdownViewVisible) {
          _previewText.value = _lastText;
        }
        _stats.value = EditorStats.fromText(_lastText);
        _updateCursorInfo(textChanged: true);
      });
    }
    if (textChanged && text.length > 100000) {
      // 大文本输入时延后到防抖回调统一计算行列，避免每次按键扫描全文
      _cursorCacheValid = false;
      return;
    }
    _updateCursorInfo(textChanged: textChanged);
  }

  void _updateCursorInfo({bool textChanged = false}) {
    final text = _controller.text;
    final selection = _controller.selection;
    final offset = selection.isValid
        ? selection.extentOffset.clamp(0, text.length).toInt()
        : 0;

    if (text.length > 200000) {
      // 超大文件避免逐字符扫描，仅显示偏移列
      _cursorCacheValid = false;
      _cursorInfo.value = CursorInfo(line: 0, column: offset + 1);
      return;
    }

    int line;
    if (!textChanged && _cursorCacheValid && _cursorCacheOffset <= text.length) {
      // 仅移动光标时增量计算行号，避免每次从文件头重新扫描
      line = _cursorCacheLine;
      if (offset >= _cursorCacheOffset) {
        for (int i = _cursorCacheOffset; i < offset; i++) {
          if (text.codeUnitAt(i) == 0x0A) line++;
        }
      } else {
        for (int i = offset; i < _cursorCacheOffset; i++) {
          if (text.codeUnitAt(i) == 0x0A) line--;
        }
      }
      if (line < 1) line = 1;
    } else {
      line = 1;
      for (int i = 0; i < offset; i++) {
        if (text.codeUnitAt(i) == 0x0A) line++;
      }
    }

    final lastNewline = offset > 0 ? text.lastIndexOf('\n', offset - 1) : -1;
    final column = offset - lastNewline;
    _cursorCacheOffset = offset;
    _cursorCacheLine = line;
    _cursorCacheValid = true;
    _cursorInfo.value = CursorInfo(line: line, column: column);
  }

  void _setDocumentText(String content) {
    _previewDebounce?.cancel();
    _lastText = content;
    _controller.value = TextEditingValue(
      text: content,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _previewText.value = _isMarkdownFile ? content : '';
    _stats.value = EditorStats.fromText(content);
    _cursorCacheOffset = 0;
    _cursorCacheLine = 1;
    _cursorCacheValid = true;
    _cursorInfo.value = const CursorInfo(line: 1, column: 1);
    _clearHighlightCaches();
  }

  void _clearHighlightCaches() {
    _cachedLogSpans = null;
    _cachedLogText = null;
    _cachedLogDark = null;
    _cachedCSharpSpans = null;
    _cachedCSharpText = null;
    _cachedCSharpDark = null;
  }

  void _refreshBackgroundImageCache() {
    final settings = _settingsService.settings;
    final rawPath =
        settings.enablePhotoBackground ? settings.photoBackgroundPath : null;
    final cacheKey = rawPath == null
        ? null
        : '$rawPath|${settings.liteMode ? 'lite' : 'hd'}';
    if (cacheKey == _backgroundCacheKey) return;

    String? path = rawPath;
    if (path != null && path.isEmpty) path = null;
    if (path != null && kIsWeb) {
      // Web 端不支持 dart:io FileImage，回退为默认渐变背景
      path = null;
    } else if (path != null) {
      try {
        if (!File(path).existsSync()) path = null;
      } catch (_) {
        path = null;
      }
    }
    final oldImage = _backgroundImage;
    _backgroundCacheKey = cacheKey;
    if (path != null) {
      // 降采样背景图，模糊场景下细节无感，显著降低显存与解码开销
      final targetWidth = settings.liteMode ? 1280 : 1920;
      _backgroundImage = ResizeImage(
        FileImage(File(path)),
        width: targetWidth,
        allowUpscaling: false,
      );
    } else {
      _backgroundImage = null;
    }
    oldImage?.evict();
  }

  void _onSettingsChanged() {
    _refreshBackgroundImageCache();
    if (mounted) {
      setState(() {});
      _scheduleGlassBackdropCapture(delayed: true);
    }
  }

  void _scheduleGlassBackdropCapture({bool delayed = false}) {
    final settings = _settingsService.settings;
    _glassBackdropTimer?.cancel();
    _glassBackdropLaterTimer?.cancel();
    if (!settings.liquidGlassEnabled || settings.liteMode || kIsWeb) {
      _glassBackdropController.clear();
      return;
    }
    _glassBackdropTimer = Timer(
      Duration(milliseconds: delayed ? 420 : 80),
      () {
        if (mounted) _captureGlassBackdrop();
      },
    );
    // 图像解码、背景动画结束后再补一次快照
    _glassBackdropLaterTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) _captureGlassBackdrop();
    });
  }

  void _captureGlassBackdrop() {
    final settings = _settingsService.settings;
    if (!settings.liquidGlassEnabled || settings.liteMode || kIsWeb) return;
    final boundary = _glassBackdropKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1.0;
    _glassBackdropController.captureFromBoundary(
      boundary,
      devicePixelRatio: dpr,
    );
  }

  void _maybeScheduleBackdropForSize(Size size) {
    if (_lastGlassBackdropSize == size) return;
    _lastGlassBackdropSize = size;
    _scheduleGlassBackdropCapture();
  }

  void _focusEditorIfVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isEditorVisible) {
        _focusNode.requestFocus();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Markdown 双向同步滚动

  void _onEditorScroll() {
    if (_syncingScroll ||
        !_isSplitView ||
        !_settingsService.settings.syncMarkdownScroll) {
      return;
    }
    _syncScroll(fromEditor: true);
  }

  void _onPreviewScroll() {
    if (_syncingScroll ||
        !_isSplitView ||
        !_settingsService.settings.syncMarkdownScroll) {
      return;
    }
    _syncScroll(fromEditor: false);
  }

  void _syncScroll({required bool fromEditor}) {
    final source = fromEditor ? _editorScrollController : _previewScrollController;
    final target = fromEditor ? _previewScrollController : _editorScrollController;
    if (!source.hasClients || !target.hasClients) return;

    final sourceMax = source.position.maxScrollExtent;
    final targetMax = target.position.maxScrollExtent;
    if (sourceMax <= 0 || targetMax <= 0) return;

    final ratio = (source.position.pixels / sourceMax).clamp(0.0, 1.0).toDouble();
    final targetOffset = (ratio * targetMax)
        .clamp(target.position.minScrollExtent, targetMax)
        .toDouble();

    _syncingScroll = true;
    target.jumpTo(targetOffset);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncingScroll = false;
    });
  }

  void _schedulePreviewSyncFromEditor() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_isSplitView ||
          _syncingScroll ||
          !_settingsService.settings.syncMarkdownScroll) {
        return;
      }
      if (!_editorScrollController.hasClients ||
          !_previewScrollController.hasClients) {
        return;
      }
      final editorMax = _editorScrollController.position.maxScrollExtent;
      final previewMax = _previewScrollController.position.maxScrollExtent;
      if (editorMax <= 0 || previewMax <= 0) return;
      final ratio =
          (_editorScrollController.offset / editorMax).clamp(0.0, 1.0).toDouble();
      _syncingScroll = true;
      _previewScrollController.jumpTo((ratio * previewMax).toDouble());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncingScroll = false;
      });
    });
  }

  // ---------------------------------------------------------------------------
  // 文件操作

  Future<bool> _confirmReplaceCurrent() async {
    if (!_isModified) return true;
    final settings = _settingsService.settings;
    if (settings.autoSaveEnabled) {
      if (_currentFile.isNotEmpty && !kIsWeb) {
        await _autoSaveNow();
        if (!_isModified) return true;
      } else if (_controller.text.isNotEmpty) {
        // 未命名文档在新建/切换前留存一份恢复快照
        await HistoryService().addSnapshot(_historyKey, _controller.text);
      }
    }
    final result = await _showSaveDialog();
    if (result == null) return false;
    if (result) return await _saveFile();
    return true;
  }

  Future<void> _newFile() async {
    if (!await _confirmReplaceCurrent()) return;
    if (!mounted) return;
    _loadGeneration++;
    setState(() {
      _setDocumentText('');
      _currentFile = '';
      _isModified = false;
      _isMarkdownPreview = false;
      _isSplitView = false;
      _isLogFile = false;
      _isJsonFile = false;
      _isJsonPreview = false;
      _isCSharpFile = false;
      _isHighlightPreview = false;
      _isLoading = false;
      _fileEncoding = TextEncodingKind.utf8;
      _previewText.value = '';
    });
    _focusEditorIfVisible();
  }

  Future<void> _openFile() async {
    if (!await _confirmReplaceCurrent()) return;
    if (!mounted) return;

    const XTypeGroup textGroup = XTypeGroup(
      label: '文本文件',
      extensions: [
        'txt', 'md', 'markdown', 'mdown', 'mkd', 'mkdn', 'mdx', 'log',
        'json', 'jsonc', 'xml', 'yaml', 'yml', 'toml', 'ini', 'conf', 'cfg',
        'properties', 'env', 'csv', 'tsv', 'sql', 'rst', 'adoc', 'tex',
        'bat', 'cmd', 'sh', 'py', 'js', 'ts', 'jsx', 'tsx', 'html', 'htm',
        'css', 'scss', 'less', 'vue', 'svelte', 'java', 'c', 'cpp', 'cc',
        'h', 'hpp', 'cs', 'csx', 'go', 'rs', 'php', 'rb', 'swift', 'kt',
        'kts', 'dart', 'gradle', 'proto', 'graphql', 'gql', 'svg', 'lock',
        'gitignore', 'editorconfig', 'dockerfile', 'makefile',
      ],
    );
    const XTypeGroup allGroup = XTypeGroup(label: '所有文件', extensions: []);

    try {
      final XFile? file = await openFile(
        acceptedTypeGroups: [textGroup, allGroup],
      );
      if (file == null || !mounted) return;
      await _loadFile(file);
    } catch (e) {
      debugPrint('打开文件对话框失败: $e');
      if (mounted) {
        _showErrorDialog('无法打开文件', '文件选择器调用失败。\n错误: $e');
      }
    }
  }

  Future<void> _loadFile(XFile file) async {
    final generation = ++_loadGeneration;
    bool isCurrent() => mounted && generation == _loadGeneration;
    try {
      List<int> bytes;
      if (!kIsWeb) {
        final fileObj = File(file.path);
        final fileSize = await fileObj.length();
        if (!isCurrent()) return;
        const maxSize = 10 * 1024 * 1024;
        if (fileSize > maxSize) {
          final shouldOpen = await _showLargeFileDialog(fileSize);
          if (!isCurrent() || shouldOpen != true) return;
        }
        setState(() => _isLoading = true);
        bytes = await fileObj.readAsBytes();
      } else {
        if (!isCurrent()) return;
        setState(() => _isLoading = true);
        bytes = await file.readAsBytes();
      }
      if (!isCurrent()) return;

      if (EncodingDetector.isBinary(bytes)) {
        setState(() => _isLoading = false);
        _showErrorDialog('无法打开文件', '检测到二进制文件，FlutterNotePad 仅支持文本文件。');
        return;
      }

      final DecodedText decoded;
      if (bytes.length > 512 * 1024) {
        decoded = await compute(_decodeBytesAuto, bytes);
      } else {
        decoded = EncodingDetector.decodeWithInfo(bytes);
      }
      // 尽早释放原始字节缓冲区
      bytes = const [];
      if (!isCurrent()) return;

      final displayPath = file.path.isNotEmpty ? file.path : file.name;
      setState(() {
        _isLoading = false;
        _currentFile = displayPath;
        _fileEncoding = decoded.encoding;
        _setDocumentText(decoded.text);
        _isModified = false;
        _updateFileTypeState(resetView: true);
      });
      if (!kIsWeb && file.path.isNotEmpty) {
        _settingsService.addRecentFile(displayPath);
      }
      unawaited(HistoryService().addSnapshot(_historyKey, decoded.text));
      _focusEditorIfVisible();
    } catch (e) {
      debugPrint('读取文件失败: $e');
      if (isCurrent()) {
        setState(() => _isLoading = false);
        _showErrorDialog('无法读取文件', '文件可能不是文本格式或无法访问。\n错误: $e');
      }
    }
  }

  Future<void> _openRecentFile(String path) async {
    if (path.isEmpty || _isLoading) return;
    if (!kIsWeb) {
      bool exists = false;
      try {
        exists = await File(path).exists();
      } catch (_) {
        exists = false;
      }
      if (!exists) {
        _settingsService.removeRecentFile(path);
        if (mounted) _showErrorDialog('无法打开最近文件', '文件不存在或已被移动：\n$path');
        return;
      }
    }
    if (!await _confirmReplaceCurrent()) return;
    if (!mounted || _isLoading) return;
    await _loadFile(XFile(path));
  }

  Future<void> _showRecentFilesDialog() async {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);

    await showSmoothDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final files = _settingsService.settings.recentFiles;
            return AlertDialog(
              backgroundColor:
                  isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
              title: Row(
                children: [
                  Icon(Icons.history, color: accentColor),
                  const SizedBox(width: 8),
                  Text(
                    '最近打开',
                    style: TextStyle(color: onSurfaceColor),
                  ),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: files.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          '暂无最近打开的文件',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: onSurfaceColor.withValues(alpha: 0.6),
                          ),
                        ),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 340),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: files.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: onSurfaceColor.withValues(alpha: 0.08),
                          ),
                          itemBuilder: (context, index) {
                            final path = files[index];
                            final name = _baseName(path);
                            return ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              leading: Icon(
                                Icons.description_outlined,
                                size: 20,
                                color: accentColor,
                              ),
                              title: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: onSurfaceColor,
                                ),
                              ),
                              subtitle: Text(
                                path,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: onSurfaceColor.withValues(alpha: 0.5),
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.close,
                                  size: 16,
                                  color: onSurfaceColor.withValues(alpha: 0.5),
                                ),
                                tooltip: '从列表移除',
                                onPressed: () {
                                  _settingsService.removeRecentFile(path);
                                  setDialogState(() {});
                                },
                              ),
                              onTap: () {
                                Navigator.pop(dialogContext);
                                _openRecentFile(path);
                              },
                            );
                          },
                        ),
                      ),
              ),
              actions: [
                if (files.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      _settingsService.clearRecentFiles();
                      setDialogState(() {});
                    },
                    child: Text(
                      '清空记录',
                      style: TextStyle(
                        color: onSurfaceColor.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text('关闭', style: TextStyle(color: accentColor)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _updateFileTypeState({required bool resetView}) {
    final lower = _currentFile.toLowerCase();
    _isLogFile = LogHighlighter.isLogFile(_currentFile);
    _isJsonFile = lower.endsWith('.json') || lower.endsWith('.jsonc');
    _isCSharpFile = CSharpHighlighter.isCSharpFile(_currentFile);
    if (resetView) {
      _isMarkdownPreview = false;
      _isSplitView = false;
      _isJsonPreview = false;
      _isHighlightPreview = _isLogFile || _isCSharpFile;
      _clearHighlightCaches();
    }
    _syncPreviewText();
  }

  void _syncPreviewText() {
    _previewText.value =
        (_isMarkdownViewVisible && _isMarkdownFile) ? _controller.text : '';
  }

  Future<bool?> _showLargeFileDialog(int fileSize) async {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final sizeInMB = (fileSize / (1024 * 1024)).toStringAsFixed(2);

    return showSmoothDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Row(
          children: [
            const Icon(Icons.warning_amber, color: Colors.orange),
            const SizedBox(width: 8),
            Text(
              '大文件警告',
              style: TextStyle(
                color: isDark
                    ? const Color(0xFFE6E1E5)
                    : const Color(0xFF1D1B20),
              ),
            ),
          ],
        ),
        content: Text(
          '文件大小为 $sizeInMB MB，打开大文件可能会导致应用响应缓慢。\n\n是否继续打开？',
          style: TextStyle(
            color: isDark ? const Color(0xFFCAC4D0) : const Color(0xFF49454F),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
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
            onPressed: () => Navigator.pop(context, true),
            child: Text('继续打开', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
  }

  Future<void> _reloadFile() async {
    if (_currentFile.isEmpty || kIsWeb) return;
    final generation = ++_loadGeneration;
    if (_isModified) {
      final result = await _showSaveDialog();
      if (result == null) return;
      if (result) {
        final ok = await _saveFile();
        if (!ok) return;
      }
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() => _isLoading = true);
    try {
      final file = File(_currentFile);
      if (!await file.exists()) {
        if (mounted && generation == _loadGeneration) {
          setState(() => _isLoading = false);
          _showErrorDialog('重新加载失败', '文件不存在');
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted || generation != _loadGeneration) return;
      if (EncodingDetector.isBinary(bytes)) {
        setState(() => _isLoading = false);
        _showErrorDialog('重新加载失败', '检测到二进制文件');
        return;
      }
      final decoded = bytes.length > 512 * 1024
          ? await compute(_decodeBytesAuto, bytes)
          : EncodingDetector.decodeWithInfo(bytes);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _fileEncoding = decoded.encoding;
        _setDocumentText(decoded.text);
        _isModified = false;
        _updateFileTypeState(resetView: false);
      });
      _showSnack('已重新加载');
    } catch (e) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _isLoading = false);
        _showErrorDialog('重新加载失败', '$e');
      }
    }
  }

  Future<List<int>?> _encodeCurrentText() async {
    final text = _controller.text;
    try {
      if (text.length > 512 * 1024) {
        // 大文本编码移出主线程，避免保存时掉帧
        return await compute(_encodeTextTask, <Object>[text, _fileEncoding.index]);
      }
      return EncodingDetector.encode(text, _fileEncoding);
    } catch (e) {
      if (mounted) {
        _showErrorDialog(
          '编码错误',
          '当前编码 ${EncodingDetector.label(_fileEncoding)} 无法表示全部字符，'
              '请在“编码”菜单切换为 UTF-8 后重试。\n\n$e',
        );
      }
      return null;
    }
  }

  Future<bool> _saveFile() async {
    if (_currentFile.isEmpty) {
      return _saveAsFile();
    }
    final content = _controller.text;
    final bytes = await _encodeCurrentText();
    if (bytes == null) return false;
    try {
      final file = File(_currentFile);
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return true;
      setState(() => _isModified = _controller.text != content);
      if (!kIsWeb) _settingsService.addRecentFile(_currentFile);
      unawaited(HistoryService().addSnapshot(_historyKey, content));
      _showSnack('已保存');
      return true;
    } catch (e) {
      if (mounted) _showErrorDialog('保存失败', '$e');
      return false;
    }
  }

  Future<bool> _saveAsFile() async {
    try {
      final currentName = _baseName(_currentFile);
      final suggestedName = currentName.isEmpty ? 'untitled.txt' : currentName;
      final FileSaveLocation? location = await getSaveLocation(
        suggestedName: suggestedName,
      );
      if (location == null) return false;
      final content = _controller.text;
      final bytes = await _encodeCurrentText();
      if (bytes == null) return false;
      final file = File(location.path);
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return true;
      setState(() {
        _currentFile = location.path;
        _isModified = _controller.text != content;
        _updateFileTypeState(resetView: true);
      });
      if (!kIsWeb) _settingsService.addRecentFile(location.path);
      unawaited(HistoryService().addSnapshot(location.path, content));
      _showSnack('已保存');
      return true;
    } catch (e) {
      if (mounted) _showErrorDialog('保存失败', '$e');
      return false;
    }
  }

  String _baseName(String path) {
    if (path.isEmpty) return '';
    return path.replaceAll('\\', '/').split('/').last;
  }

  Future<bool?> _showSaveDialog() async {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);

    return showSmoothDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Text(
          '保存更改?',
          style: TextStyle(
            color: isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20),
          ),
        ),
        content: Text(
          '文档已修改，是否保存?',
          style: TextStyle(
            color: isDark ? const Color(0xFFCAC4D0) : const Color(0xFF49454F),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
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
            onPressed: () => Navigator.pop(context, false),
            child: Text('不保存', style: TextStyle(color: accentColor)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('保存', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 窗口事件

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _isMaximized = false);
  }

  @override
  void onWindowEnterFullScreen() {
    if (mounted) setState(() => _isFullScreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (mounted) setState(() => _isFullScreen = false);
  }

  @override
  void onWindowClose() {
    unawaited(_handleCloseRequest());
  }

  Future<void> _toggleFullScreen() async {
    if (!_isDesktopPlatform) return;
    final target = !_isFullScreen;
    try {
      await windowManager.setFullScreen(target);
      if (mounted) setState(() => _isFullScreen = target);
    } catch (e) {
      debugPrint('切换全屏失败: $e');
    }
  }

  Future<void> _toggleAlwaysOnTop() async {
    if (!_isDesktopPlatform) return;
    final target = !_isAlwaysOnTop;
    try {
      await windowManager.setAlwaysOnTop(target);
      if (mounted) {
        setState(() => _isAlwaysOnTop = target);
        _showSnack(target ? '窗口已置顶' : '已取消窗口置顶');
      }
    } catch (e) {
      debugPrint('切换置顶失败: $e');
    }
  }

  void _setFileEncoding(TextEncodingKind kind) {
    if (_fileEncoding == kind) return;
    setState(() {
      _fileEncoding = kind;
      if (_controller.text.isNotEmpty) {
        _isModified = true;
      }
    });
    _showSnack('保存编码已切换为 ${EncodingDetector.label(kind)}');
  }

  Future<void> _handleCloseRequest() async {
    if (!_isDesktopPlatform || _isCloseHandling) return;
    _isCloseHandling = true;
    try {
      final canClose = await _confirmReplaceCurrent();
      if (canClose) {
        await windowManager.destroy();
      }
    } finally {
      _isCloseHandling = false;
    }
  }

  Future<void> _minimizeWindow() async {
    if (_isDesktopPlatform) await windowManager.minimize();
  }

  Future<void> _maximizeWindow() async {
    if (!_isDesktopPlatform) return;
    if (_isMaximized) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  Future<void> _closeWindow() async {
    await _handleCloseRequest();
  }

  // ---------------------------------------------------------------------------
  // Markdown / JSON / 高亮视图

  void _toggleMarkdownPreview() {
    if (!_isMarkdownFile) return;
    setState(() {
      if (_isSplitView) {
        _isSplitView = false;
        _isMarkdownPreview = true;
      } else {
        _isMarkdownPreview = !_isMarkdownPreview;
      }
      _syncPreviewText();
    });
    if (_isMarkdownViewVisible) {
      _schedulePreviewSyncFromEditor();
    }
    _focusEditorIfVisible();
  }

  void _toggleSplitView() {
    if (!_isMarkdownFile) return;
    setState(() {
      _isSplitView = !_isSplitView;
      if (_isSplitView) _isMarkdownPreview = false;
      _syncPreviewText();
    });
    if (_isSplitView) {
      _schedulePreviewSyncFromEditor();
    } else {
      _focusEditorIfVisible();
    }
  }

  void _toggleHighlightView() {
    if (!_isLogFile && !_isCSharpFile) return;
    setState(() {
      _isHighlightPreview = !_isHighlightPreview;
      if (!_isHighlightPreview) {
        // 退出高亮视图时释放缓存的 TextSpan，降低内存占用
        _clearHighlightCaches();
      }
    });
    _focusEditorIfVisible();
  }

  List<TextSpan> _getLogSpans(String text, bool isDark) {
    if (_cachedLogSpans == null ||
        _cachedLogText != text ||
        _cachedLogDark != isDark) {
      _cachedLogText = text;
      _cachedLogDark = isDark;
      _cachedLogSpans = LogHighlighter.highlight(text, isDark);
    }
    return _cachedLogSpans!;
  }

  List<TextSpan> _getCSharpSpans(String text, bool isDark) {
    if (_cachedCSharpSpans == null ||
        _cachedCSharpText != text ||
        _cachedCSharpDark != isDark) {
      _cachedCSharpText = text;
      _cachedCSharpDark = isDark;
      _cachedCSharpSpans = CSharpHighlighter.highlight(text, isDark);
    }
    return _cachedCSharpSpans!;
  }

  void _formatJson() {
    final error = JsonFormatter.validate(_controller.text);
    if (error != null) {
      _showSnack('JSON 格式错误，无法格式化');
      return;
    }
    final formatted = JsonFormatter.format(_controller.text);
    _controller.value = TextEditingValue(
      text: formatted,
      selection: const TextSelection.collapsed(offset: 0),
    );
    if (_isJsonPreview && mounted) setState(() {});
    _showSnack('JSON 已格式化');
  }

  void _minifyJson() {
    final error = JsonFormatter.validate(_controller.text);
    if (error != null) {
      _showSnack('JSON 格式错误，无法压缩');
      return;
    }
    final minified = JsonFormatter.minify(_controller.text);
    _controller.value = TextEditingValue(
      text: minified,
      selection: TextSelection.collapsed(offset: minified.length),
    );
    if (_isJsonPreview && mounted) setState(() {});
    _showSnack('JSON 已压缩');
  }

  void _validateJson() {
    final error = JsonFormatter.validate(_controller.text);
    if (error == null) {
      final stats = JsonFormatter.getStats(_controller.text);
      _showJsonValidationDialog('JSON 验证通过', stats.toString());
    } else {
      _showJsonValidationDialog('JSON 验证失败', error, isError: true);
    }
  }

  void _toggleJsonPreview() {
    if (!_isJsonFile) return;
    setState(() {
      _isJsonPreview = !_isJsonPreview;
    });
    _focusEditorIfVisible();
    _showSnack(_isJsonPreview ? 'JSON 高亮预览已开启' : 'JSON 高亮预览已关闭');
  }

  Future<void> _generateDartClass() async {
    final className = await _showClassNameDialog();
    if (className != null && className.isNotEmpty) {
      final dartCode = JsonFormatter.generateDartClass(_controller.text, className);
      await _showDartCodeDialog(className, dartCode);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1400),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showJsonValidationDialog(
    String title,
    String content, {
    bool isError = false,
  }) async {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);

    await showSmoothDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: isError ? Colors.red : Colors.green,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFFE6E1E5)
                    : const Color(0xFF1D1B20),
              ),
            ),
          ],
        ),
        content: SelectableText(
          content,
          style: TextStyle(
            fontFamily: 'Consolas',
            fontSize: 13,
            color: isDark ? const Color(0xFFCAC4D0) : const Color(0xFF49454F),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('确定', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
  }

  Future<String?> _showClassNameDialog() async {
    final controller = TextEditingController(text: 'MyClass');
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);

    final result = await showSmoothDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Text(
          '生成 Dart 类',
          style: TextStyle(
            color: isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20),
          ),
        ),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: '类名',
            hintText: '输入类名',
            labelStyle: TextStyle(
              color: isDark
                  ? const Color(0xFF938F99)
                  : const Color(0xFF79747E),
            ),
            hintStyle: TextStyle(
              color: isDark
                  ? const Color(0xFF938F99)
                  : const Color(0xFF79747E),
            ),
          ),
          style: TextStyle(
            color: isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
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
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text('生成', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _showDartCodeDialog(String className, String code) async {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);

    await showSmoothDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Text(
          '生成的 Dart 类: $className',
          style: TextStyle(
            color: isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20),
          ),
        ),
        content: Container(
          width: 600,
          height: 400,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF2B2930) : const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(8),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'Consolas',
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              Navigator.pop(context);
              _showSnack('代码已复制到剪贴板');
            },
            child: Text('复制', style: TextStyle(color: accentColor)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              '关闭',
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF938F99)
                    : const Color(0xFF79747E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 编辑操作与快捷键

  void _undo() {
    _undoController.undo();
    _focusEditorIfVisible();
  }

  void _redo() {
    _undoController.redo();
    _focusEditorIfVisible();
  }

  Future<void> _copySelection() async {
    final selection = _controller.selection;
    if (!selection.isValid || selection.isCollapsed) return;
    final text = selection.textInside(_controller.text);
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    _showSnack('已复制');
  }

  Future<void> _cutSelection() async {
    final selection = _controller.selection;
    if (!selection.isValid || selection.isCollapsed) return;
    final text = selection.textInside(_controller.text);
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    _replaceSelection('');
    _showSnack('已剪切');
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    _insertText(text);
  }

  void _replaceSelection(String replacement) {
    final value = _controller.value;
    final selection = value.selection;
    if (!selection.isValid) return;
    final newText =
        value.text.replaceRange(selection.start, selection.end, replacement);
    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: selection.start + replacement.length,
      ),
    );
    _focusEditorIfVisible();
  }

  void _insertText(String text) {
    final value = _controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final newText = value.text.replaceRange(start, end, text);
    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    _focusEditorIfVisible();
  }

  void _selectAll() {
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
    _focusEditorIfVisible();
  }

  int _lineStartOf(String text, int offset) {
    if (offset <= 0) return 0;
    return text.lastIndexOf('\n', offset - 1) + 1;
  }

  KeyEventResult _handleEditorKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (!_isEditorVisible) return KeyEventResult.ignored;
    _indentSelection(outdent: HardwareKeyboard.instance.isShiftPressed);
    return KeyEventResult.handled;
  }

  void _indentSelection({required bool outdent}) {
    const indent = '  ';
    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    if (!selection.isValid) return;

    final start = selection.start;
    final end = selection.end;

    if (selection.isCollapsed) {
      if (!outdent) {
        final newText = text.replaceRange(start, start, indent);
        _controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: start + indent.length),
        );
        return;
      }
      final lineStart = _lineStartOf(text, start);
      final prefix = text.substring(lineStart, start);
      int removeCount = 0;
      if (prefix.startsWith('\t')) {
        removeCount = 1;
      } else {
        for (int i = 0; i < prefix.length && i < indent.length; i++) {
          if (prefix[i] == ' ') {
            removeCount++;
          } else {
            break;
          }
        }
      }
      if (removeCount == 0) return;
      final newText = text.replaceRange(start - removeCount, start, '');
      _controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: start - removeCount),
      );
      return;
    }

    final lineStart = _lineStartOf(text, start);
    final effectiveEnd =
        end > start && end <= text.length && text.codeUnitAt(end - 1) == 0x0A
            ? end - 1
            : end;
    final nextLine = text.indexOf('\n', effectiveEnd);
    final lineEnd = nextLine == -1 ? text.length : nextLine;
    final segment = text.substring(lineStart, lineEnd);
    final lines = segment.split('\n');

    int removedAtStart = 0;
    int delta = 0;
    final buffer = StringBuffer();
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (!outdent) {
        buffer.write(indent);
        buffer.write(line);
        delta += indent.length;
      } else {
        int remove = 0;
        if (line.startsWith('\t')) {
          remove = 1;
        } else {
          while (remove < indent.length &&
              remove < line.length &&
              line[remove] == ' ') {
            remove++;
          }
        }
        if (i == 0) removedAtStart = remove;
        buffer.write(line.substring(remove));
        delta -= remove;
      }
      if (i < lines.length - 1) buffer.write('\n');
    }

    final newSegment = buffer.toString();
    final newText = text.replaceRange(lineStart, lineEnd, newSegment);
    int newStart = start + (outdent ? -removedAtStart : indent.length);
    int newEnd = end + delta;
    newStart = newStart.clamp(lineStart, newText.length).toInt();
    newEnd = newEnd.clamp(lineStart, newText.length).toInt();
    if (newEnd < newStart) newEnd = newStart;
    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection(baseOffset: newStart, extentOffset: newEnd),
    );
  }

  void _zoomIn() => _changeFontSize(1);

  void _zoomOut() => _changeFontSize(-1);

  void _resetFontSize() => _setFontSize(_defaultFontSize);

  void _changeFontSize(double delta) {
    _setFontSize(_settingsService.settings.editorFontSize + delta);
  }

  void _setFontSize(double size) {
    final clamped = size.clamp(_minFontSize, _maxFontSize).toDouble();
    if (clamped == _settingsService.settings.editorFontSize) return;
    _settingsService.setEditorFontSize(clamped);
    _showSnack('字体大小: ${clamped.toInt()}');
  }

  void _toggleTheme() {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    _settingsService.setThemeOption(useSystemTheme: false, isDarkMode: !isDark);
  }

  void _toggleLiquidGlass() {
    final target = !_settingsService.settings.liquidGlassEnabled;
    _settingsService.setLiquidGlassEnabled(target);
    final lite = _settingsService.settings.liteMode;
    _showSnack(target
        ? (lite ? '液态玻璃已开启（轻量模式下为无模糊渐变）' : '液态玻璃效果已开启')
        : '液态玻璃效果已关闭');
  }

  void _toggleLiteMode() {
    final target = !_settingsService.settings.liteMode;
    _settingsService.setLiteMode(target);
    _showSnack(target
        ? '轻量模式已开启：已关闭模糊与动效以降低占用'
        : '轻量模式已关闭');
  }

  void _toggleAutoSave() {
    final target = !_settingsService.settings.autoSaveEnabled;
    _settingsService.setAutoSaveEnabled(target);
    final interval = _settingsService.settings.autoSaveIntervalSeconds;
    if (target) {
      // 开启后让下一次轮询尽快触发自动保存
      _lastAutoSaveAt = DateTime.now().subtract(Duration(seconds: interval));
    } else {
      _lastAutoSaveAt = DateTime.now();
    }
    _showSnack(target ? '自动保存已开启（每 $interval 秒）' : '自动保存已关闭');
  }

  String get _historyKey => _currentFile.isEmpty ? '<untitled>' : _currentFile;

  String get _historyLabel =>
      _currentFile.isEmpty ? '未命名文档' : _baseName(_currentFile);

  void _autoSaveTick() {
    final settings = _settingsService.settings;
    if (!settings.autoSaveEnabled || !_isModified || _isLoading || _autoSaving) {
      return;
    }
    final interval = Duration(seconds: settings.autoSaveIntervalSeconds);
    final now = DateTime.now();
    if (now.difference(_lastAutoSaveAt) < interval) return;
    _lastAutoSaveAt = now;
    unawaited(_autoSaveNow());
  }

  Future<void> _autoSaveNow() async {
    if (_autoSaving || !_isModified || _isLoading) return;
    _autoSaving = true;
    try {
      final content = _controller.text;
      final history = HistoryService();
      if (content.isEmpty) return;
      if (_currentFile.isEmpty || kIsWeb) {
        // 未命名文档或 Web 端无法直接写回文件，改为记录历史快照以便恢复
        final added = await history.addSnapshot(_historyKey, content);
        if (added && mounted) _showSnack('已自动保存历史快照');
        return;
      }
      final bytes = content.length > 512 * 1024
          ? await compute(_encodeTextTask, <Object>[content, _fileEncoding.index])
          : EncodingDetector.encode(content, _fileEncoding);
      await File(_currentFile).writeAsBytes(bytes, flush: true);
      await history.addSnapshot(_historyKey, content);
      if (!mounted) return;
      if (content == _controller.text) {
        setState(() => _isModified = false);
      }
      if (!kIsWeb) _settingsService.addRecentFile(_currentFile);
      _showSnack('已自动保存');
    } catch (e) {
      debugPrint('自动保存失败: $e');
      if (mounted) _showSnack('自动保存失败，请手动保存 (Ctrl+S)');
    } finally {
      _autoSaving = false;
    }
  }

  Future<void> _showHistory() async {
    await showSmoothDialog<void>(
      context: context,
      builder: (context) => HistoryDialog(
        documentKey: _historyKey,
        documentLabel: _historyLabel,
        currentTextProvider: () => _controller.text,
        onRestore: _restoreHistoryContent,
      ),
    );
    if (mounted) _focusEditorIfVisible();
  }

  Future<void> _restoreHistoryContent(String content) async {
    if (!mounted) return;
    final current = _controller.text;
    if (content == current) {
      _showSnack('当前内容已与该历史版本相同');
      return;
    }
    if (current.isNotEmpty) {
      // 恢复前先保存当前内容，避免误操作丢失编辑
      await HistoryService().addSnapshot(_historyKey, current);
    }
    if (!mounted) return;
    setState(() {
      _setDocumentText(content);
      _isModified = true;
    });
    _showSnack('已恢复历史版本，可继续编辑或保存');
    _focusEditorIfVisible();
  }

  Future<void> _showDocumentStats() async {
    final text = _controller.text;
    final stats = EditorStats.fromText(text);
    final trimmed = text.trim();
    final paragraphs =
        trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\n\s*\n')).length;
    final readMinutes =
        stats.words == 0 ? 0 : (stats.words / 300).ceil();
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final rows = <MapEntry<String, String>>[
      MapEntry('行数', '${stats.lines}'),
      MapEntry('字符数', '${stats.characters}'),
      MapEntry('单词数', '${stats.words}'),
      MapEntry('段落数', '$paragraphs'),
      MapEntry('预计阅读', readMinutes == 0 ? '不到 1 分钟' : '约 $readMinutes 分钟'),
    ];

    await showSmoothDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Row(
          children: [
            Icon(Icons.query_stats, color: accentColor),
            const SizedBox(width: 8),
            Text('文档统计', style: TextStyle(color: onSurfaceColor)),
          ],
        ),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        row.key,
                        style: TextStyle(
                          fontSize: 13,
                          color: onSurfaceColor.withValues(alpha: 0.7),
                        ),
                      ),
                      Text(
                        row.value,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('关闭', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts() {
    final bindings = <ShortcutActivator, VoidCallback>{};

    void bind(
      LogicalKeyboardKey key,
      VoidCallback callback, {
      bool shift = false,
      bool alt = false,
    }) {
      bindings[SingleActivator(key, control: true, shift: shift, alt: alt)] =
          callback;
      bindings[SingleActivator(key, meta: true, shift: shift, alt: alt)] =
          callback;
    }

    bind(LogicalKeyboardKey.keyN, _newFile);
    bind(LogicalKeyboardKey.keyO, _openFile);
    bind(LogicalKeyboardKey.keyS, _saveFile);
    bind(LogicalKeyboardKey.keyS, _saveAsFile, shift: true);
    bind(LogicalKeyboardKey.keyZ, _undo);
    bind(LogicalKeyboardKey.keyY, _redo);
    bind(LogicalKeyboardKey.keyZ, _redo, shift: true);
    bind(LogicalKeyboardKey.keyX, _cutSelection);
    bind(LogicalKeyboardKey.keyC, _copySelection);
    bind(LogicalKeyboardKey.keyV, _pasteClipboard);
    bind(LogicalKeyboardKey.keyA, _selectAll);
    bind(LogicalKeyboardKey.keyF, () => _showSearch());
    bind(LogicalKeyboardKey.keyH, () => _showSearch(replace: true));
    bind(LogicalKeyboardKey.keyH, _showHistory, shift: true);
    bind(LogicalKeyboardKey.keyG, _showGoToLine);
    bind(LogicalKeyboardKey.equal, _zoomIn);
    bind(LogicalKeyboardKey.equal, _zoomIn, shift: true);
    bind(LogicalKeyboardKey.numpadAdd, _zoomIn);
    bind(LogicalKeyboardKey.minus, _zoomOut);
    bind(LogicalKeyboardKey.numpadSubtract, _zoomOut);
    bind(LogicalKeyboardKey.digit0, _resetFontSize);
    bind(LogicalKeyboardKey.keyV, _toggleMarkdownPreview, shift: true);
    bind(LogicalKeyboardKey.keyM, _toggleSplitView, shift: true);
    bind(LogicalKeyboardKey.keyD, _toggleTheme, shift: true);
    bind(LogicalKeyboardKey.keyL, _toggleLiquidGlass, shift: true);
    bind(LogicalKeyboardKey.keyE, _toggleLiteMode, shift: true);

    bindings[const SingleActivator(LogicalKeyboardKey.f5)] = _reloadFile;
    bindings[const SingleActivator(LogicalKeyboardKey.f11)] =
        _toggleFullScreen;

    return bindings;
  }

  void _showSettings() {
    showSmoothDialog(
      context: context,
      builder: (context) => const SettingsDialog(),
    );
  }

  void _showErrorDialog(String title, String message) {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);

    showSmoothDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        title: Text(
          title,
          style: TextStyle(
            color: isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20),
          ),
        ),
        content: Text(
          message,
          style: TextStyle(
            color: isDark ? const Color(0xFFCAC4D0) : const Color(0xFF49454F),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('确定', style: TextStyle(color: accentColor)),
          ),
        ],
      ),
    );
  }

  void _showSearch({bool replace = false}) {
    showSmoothDialog(
      context: context,
      builder: (context) => SearchDialog(
        textController: _controller,
        focusReplace: replace,
      ),
    ).whenComplete(() {
      if (mounted) _focusEditorIfVisible();
    });
  }

  int _countLogicalLines(String text) {
    if (text.isEmpty) return 1;
    int lines = 1;
    for (int i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) lines++;
    }
    return lines;
  }

  Future<void> _showGoToLine() async {
    final totalLines = _countLogicalLines(_controller.text);
    final lineController = TextEditingController();
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);

    final result = await showSmoothDialog<int>(
      context: context,
      builder: (dialogContext) {
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final line = int.tryParse(lineController.text.trim());
              if (line == null || line < 1 || line > totalLines) {
                setDialogState(() {
                  errorText = '请输入 1 到 $totalLines 之间的行号';
                });
                return;
              }
              Navigator.pop(dialogContext, line);
            }

            return AlertDialog(
              backgroundColor:
                  isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
              title: Text(
                '转到行',
                style: TextStyle(
                  color:
                      isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20),
                ),
              ),
              content: SizedBox(
                width: 300,
                child: TextField(
                  controller: lineController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onSubmitted: (_) => submit(),
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFFE6E1E5)
                        : const Color(0xFF1D1B20),
                  ),
                  decoration: InputDecoration(
                    labelText: '行号 (1 - $totalLines)',
                    errorText: errorText,
                    labelStyle: TextStyle(
                      color: isDark
                          ? const Color(0xFF938F99)
                          : const Color(0xFF79747E),
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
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
                  onPressed: submit,
                  child: Text('跳转', style: TextStyle(color: accentColor)),
                ),
              ],
            );
          },
        );
      },
    );
    lineController.dispose();
    if (result != null && mounted) {
      _jumpToLine(result, totalLines);
    }
  }

  void _jumpToLine(int targetLine, int totalLines) {
    final text = _controller.text;
    int line = 1;
    int offset = 0;
    for (int i = 0; i < text.length; i++) {
      if (line >= targetLine) break;
      if (text.codeUnitAt(i) == 0x0A) {
        line++;
        offset = i + 1;
      }
    }

    setState(() {
      if (_isMarkdownPreview) _isMarkdownPreview = false;
      if (_isJsonPreview) _isJsonPreview = false;
      if (_isHighlightPreview) {
        _isHighlightPreview = false;
        _clearHighlightCaches();
      }
    });
    _controller.selection = TextSelection.collapsed(offset: offset);
    _focusEditorIfVisible();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editorScrollController.hasClients) return;
      final max = _editorScrollController.position.maxScrollExtent;
      if (max <= 0) return;
      final ratio = totalLines > 1 ? (targetLine - 1) / (totalLines - 1) : 0.0;
      final targetOffset = (ratio * max).clamp(0.0, max).toDouble();
      if (shouldReduceMotion(context)) {
        _editorScrollController.jumpTo(targetOffset);
      } else {
        _editorScrollController.animateTo(
          targetOffset,
          duration: AppMotion.normal,
          curve: AppMotion.silk,
        );
      }
    });
  }

  void _showAboutDialog(Color accentColor, Color onSurfaceColor) {
    final isDark = _settingsService.settings.effectiveDarkMode;
    showSmoothDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Container(
          width: 400,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_note, size: 64, color: accentColor),
              const SizedBox(height: 16),
              Text(
                kAppName,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: onSurfaceColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '版本 $kAppVersion',
                style: TextStyle(
                  fontSize: 14,
                  color: onSurfaceColor.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      '开发者',
                      style: TextStyle(
                        fontSize: 12,
                        color: onSurfaceColor.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      kAppDeveloper,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '@ $kAppOrganization',
                      style: TextStyle(
                        fontSize: 14,
                        color: onSurfaceColor.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                '一款跨平台、高性能、耐看的文本编辑器\n支持 Markdown 双向同步预览、查找替换、多编码与全格式文件',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: onSurfaceColor.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
        actions: [
          Center(
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: isDark ? const Color(0xFF381E72) : Colors.white,
                minimumSize: const Size(120, 40),
              ),
              child: const Text('确定'),
            ),
          ),
        ],
        actionsAlignment: MainAxisAlignment.center,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 界面构建

  @override
  Widget build(BuildContext context) {
    final settings = _settingsService.settings;
    final accentColor = settings.enableCustomColor
        ? settings.accentColor
        : const Color(0xFFD0BCFF);
    final isDark = settings.effectiveDarkMode;

    final glassActive = settings.liquidGlassEnabled && !settings.liteMode;
    final background = AnimatedContainer(
      duration: motionDuration(context, AppMotion.normal),
      curve: AppMotion.silk,
      decoration: _buildBackgroundDecoration(),
    );
    final content = Column(
      children: [
        RepaintBoundary(
          child: _buildTitleBar(accentColor, isDark),
        ),
        Expanded(
          child: RepaintBoundary(
            child: _buildEditor(accentColor, isDark),
          ),
        ),
      ],
    );
    Widget body = Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: _glassBackdropKey,
          child: background,
        ),
        content,
      ],
    );
    // 仅在实际启用模糊玻璃时创建 BackdropGroup，避免非玻璃模式多一层渲染开销
    if (glassActive) {
      body = BackdropGroup(child: body);
    }

    return CallbackShortcuts(
      bindings: _shortcutBindings,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: GlassBackdropScope(
            controller: _glassBackdropController,
            child: LayoutBuilder(
              builder: (context, constraints) {
                _maybeScheduleBackdropForSize(constraints.biggest);
                return body;
              },
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _buildBackgroundDecoration() {
    final settings = _settingsService.settings;
    _refreshBackgroundImageCache();

    if (settings.enablePhotoBackground && _backgroundImage != null) {
      return BoxDecoration(
        image: DecorationImage(
          image: _backgroundImage!,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.low,
          opacity: settings.backgroundOpacity,
        ),
      );
    }

    return const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF1a1a2e),
          Color(0xFF16213e),
          Color(0xFF0f3460),
          Color(0xFF533483),
        ],
        stops: [0.0, 0.3, 0.7, 1.0],
      ),
    );
  }

  Widget _buildTitleBar(Color accentColor, bool isDark) {
    final surfaceColor =
        isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final title = _currentFile.isEmpty
        ? kAppName
        : _baseName(_currentFile);
    final settings = _settingsService.settings;
    final glass = settings.liquidGlassEnabled;

    return GlassPanel(
      enabled: glass,
      liteMode: settings.liteMode,
      height: 40,
      color: surfaceColor,
      normalOpacity: settings.controlOpacity,
      borderRadius: BorderRadius.zero,
      border: Border(
        bottom: BorderSide(
          color: const Color(0xFF49454F).withValues(alpha: 0.5),
        ),
      ),
      boxShadow: const [],
      isDark: isDark,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onPanStart:
                  _isDesktopPlatform ? (_) => windowManager.startDragging() : null,
              onDoubleTap: _isDesktopPlatform ? _maximizeWindow : null,
              behavior: HitTestBehavior.opaque,
              child: Container(
                color: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(Icons.edit_note, size: 20, color: accentColor),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '$title${_isModified ? " *" : ""}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: onSurfaceColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isDesktopPlatform) ...[
            _buildWindowButton(
              icon: Icons.remove,
              onPressed: _minimizeWindow,
              color: onSurfaceColor,
            ),
            _buildWindowButton(
              icon: _isMaximized ? Icons.filter_none : Icons.crop_square,
              onPressed: _maximizeWindow,
              color: onSurfaceColor,
            ),
            _buildCloseButton(),
          ],
        ],
      ),
    );
  }

  Widget _buildWindowButton({
    required IconData icon,
    required VoidCallback onPressed,
    required Color color,
  }) {
    return SizedBox(
      width: 46,
      height: 40,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          hoverColor: const Color(0xFF49454F).withValues(alpha: 0.5),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }

  Widget _buildCloseButton() {
    final isDark = _settingsService.settings.effectiveDarkMode;
    return SizedBox(
      width: 46,
      height: 40,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _closeWindow,
          hoverColor: const Color(0xFFE81123),
          child: Icon(
            Icons.close,
            size: 16,
            color: isDark
                ? const Color(0xFFE6E1E5)
                : const Color(0xFF1D1B20),
          ),
        ),
      ),
    );
  }

  Widget _buildEditor(Color accentColor, bool isDark) {
    final surfaceColor =
        isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF);
    final onSurfaceColor =
        isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final settings = _settingsService.settings;
    final controlOpacity = settings.controlOpacity;
    final glass = settings.liquidGlassEnabled;

    return Row(
      children: [
        _buildSidebar(accentColor, onSurfaceColor, surfaceColor),
        Expanded(
          child: GlassPanel(
            enabled: glass,
            liteMode: settings.liteMode,
            margin: const EdgeInsets.all(16),
            color: surfaceColor,
            normalOpacity: controlOpacity,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF49454F).withValues(alpha: 0.3),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: glass ? 0.22 : 0.3),
                blurRadius: glass ? 26 : 20,
                offset: Offset(0, glass ? 10 : 4),
              ),
            ],
            isDark: isDark,
            child: Column(
              children: [
                RepaintBoundary(
                  child: _buildToolbar(accentColor, onSurfaceColor, surfaceColor),
                ),
                AnimatedSize(
                  duration: motionDuration(context, AppMotion.normal),
                  curve: AppMotion.silk,
                  child: _isLoading
                      ? LinearProgressIndicator(
                          minHeight: 2,
                          color: accentColor,
                        )
                      : const SizedBox(width: double.infinity, height: 0),
                ),
                Expanded(
                  child: RepaintBoundary(
                    child: _buildContentArea(
                      accentColor,
                      onSurfaceColor,
                      surfaceColor,
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: _buildStatusBar(onSurfaceColor, surfaceColor),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSidebar(
    Color accentColor,
    Color onSurfaceColor,
    Color surfaceColor,
  ) {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    final glass = settings.liquidGlassEnabled;
    return GlassPanel(
      enabled: glass,
      liteMode: settings.liteMode,
      width: 60,
      margin: const EdgeInsets.only(left: 16, top: 16, bottom: 16),
      color: surfaceColor,
      normalOpacity: settings.controlOpacity,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: const Color(0xFF49454F).withValues(alpha: 0.3),
      ),
      boxShadow: glass
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ]
          : null,
      isDark: isDark,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _buildSidebarButton(
                    Icons.note_add_outlined,
                    '新建 (Ctrl+N)',
                    _newFile,
                    accentColor,
                    onSurfaceColor,
                  ),
                  _buildSidebarButton(
                    Icons.folder_open_outlined,
                    '打开 (Ctrl+O)',
                    _openFile,
                    accentColor,
                    onSurfaceColor,
                  ),
                  _buildSidebarButton(
                    Icons.save_outlined,
                    '保存 (Ctrl+S)',
                    _saveFile,
                    accentColor,
                    onSurfaceColor,
                  ),
                  _buildSidebarButton(
                    Icons.history,
                    '历史修改 (Ctrl+Shift+H)',
                    _showHistory,
                    accentColor,
                    onSurfaceColor,
                  ),
                  Divider(
                    color: onSurfaceColor.withValues(alpha: 0.2),
                    indent: 12,
                    endIndent: 12,
                  ),
                  _buildSidebarButton(
                    Icons.undo_outlined,
                    '撤销 (Ctrl+Z)',
                    _undo,
                    accentColor,
                    onSurfaceColor,
                  ),
                  _buildSidebarButton(
                    Icons.redo_outlined,
                    '重做 (Ctrl+Y)',
                    _redo,
                    accentColor,
                    onSurfaceColor,
                  ),
                  if (_isMarkdownFile) ...[
                    Divider(
                      color: onSurfaceColor.withValues(alpha: 0.2),
                      indent: 12,
                      endIndent: 12,
                    ),
                    _buildSidebarButton(
                      Icons.article_outlined,
                      'Markdown 预览 (Ctrl+Shift+V)',
                      _toggleMarkdownPreview,
                      accentColor,
                      onSurfaceColor,
                      active: _isMarkdownPreview,
                    ),
                    _buildSidebarButton(
                      Icons.view_column,
                      '分屏同步预览 (Ctrl+Shift+M)',
                      _toggleSplitView,
                      accentColor,
                      onSurfaceColor,
                      active: _isSplitView,
                    ),
                  ],
                  if (_isLogFile || _isCSharpFile) ...[
                    Divider(
                      color: onSurfaceColor.withValues(alpha: 0.2),
                      indent: 12,
                      endIndent: 12,
                    ),
                    _buildSidebarButton(
                      _isHighlightPreview ? Icons.edit : Icons.visibility,
                      _isHighlightPreview ? '编辑模式' : '高亮视图',
                      _toggleHighlightView,
                      accentColor,
                      onSurfaceColor,
                      active: _isHighlightPreview,
                    ),
                  ],
                  if (_isJsonFile) ...[
                    Divider(
                      color: onSurfaceColor.withValues(alpha: 0.2),
                      indent: 12,
                      endIndent: 12,
                    ),
                    _buildSidebarButton(
                      _isJsonPreview ? Icons.code : Icons.preview,
                      _isJsonPreview ? '编辑 JSON' : '高亮预览',
                      _toggleJsonPreview,
                      accentColor,
                      onSurfaceColor,
                      active: _isJsonPreview,
                    ),
                    _buildSidebarSubmenuButton(
                      Icons.data_object,
                      'JSON 工具',
                      [
                        _buildSubmenuItem(
                          Icons.format_align_left,
                          '格式化',
                          _formatJson,
                        ),
                        _buildSubmenuItem(Icons.compress, '压缩', _minifyJson),
                        _buildSubmenuItem(
                          Icons.check_circle_outline,
                          '验证',
                          _validateJson,
                        ),
                        const PopupMenuDivider(),
                        _buildSubmenuItem(
                          Icons.generating_tokens,
                          '生成 Dart 类',
                          _generateDartClass,
                        ),
                      ],
                      accentColor,
                      onSurfaceColor,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Divider(
            color: onSurfaceColor.withValues(alpha: 0.2),
            indent: 12,
            endIndent: 12,
          ),
          _buildSidebarButton(
            Icons.settings_outlined,
            '设置',
            _showSettings,
            accentColor,
            onSurfaceColor,
          ),
          _buildSidebarButton(
            Icons.info_outline,
            '关于',
            () => _showAboutDialog(accentColor, onSurfaceColor),
            accentColor,
            onSurfaceColor,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildSidebarButton(
    IconData icon,
    String tooltip,
    VoidCallback onPressed,
    Color accentColor,
    Color onSurfaceColor, {
    bool active = false,
  }) {
    return _SidebarActionButton(
      icon: icon,
      tooltip: tooltip,
      onPressed: onPressed,
      accentColor: accentColor,
      onSurfaceColor: onSurfaceColor,
      active: active,
    );
  }

  Widget _buildSidebarSubmenuButton(
    IconData icon,
    String tooltip,
    List<PopupMenuEntry> items,
    Color accentColor,
    Color onSurfaceColor,
  ) {
    return Tooltip(
      message: tooltip,
      preferBelow: false,
      child: Container(
        width: 44,
        height: 44,
        margin: const EdgeInsets.symmetric(vertical: 3),
        child: PopupMenuButton(
          offset: const Offset(50, 0),
          color: _settingsService.settings.effectiveDarkMode
              ? const Color(0xFF2B2930)
              : const Color(0xFFFEF7FF),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          itemBuilder: (context) => items,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              hoverColor: accentColor.withValues(alpha: 0.15),
              child: Icon(
                icon,
                size: 22,
                color: onSurfaceColor.withValues(alpha: 0.8),
              ),
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem _buildSubmenuItem(
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    final isDark = _settingsService.settings.effectiveDarkMode;
    return PopupMenuItem(
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isDark
                ? const Color(0xFF938F99)
                : const Color(0xFF79747E),
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? const Color(0xFFE6E1E5)
                  : const Color(0xFF1D1B20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(
    Color accentColor,
    Color onSurfaceColor,
    Color surfaceColor,
  ) {
    final settings = _settingsService.settings;
    final glass = settings.liquidGlassEnabled;
    final isDark = settings.effectiveDarkMode;
    return AnimatedContainer(
      duration: motionDuration(context, AppMotion.normal),
      curve: AppMotion.silk,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surfaceColor.withValues(alpha: glass ? 0.12 : 0.5),
        border: Border(
          bottom: BorderSide(
            color: glass
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.06))
                : const Color(0xFF49454F).withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        children: [
          _buildToolbarButton('文件', [
            _buildMenuItem('新建', 'Ctrl+N', _newFile),
            _buildMenuItem('打开', 'Ctrl+O', _openFile),
            _buildMenuItem('保存', 'Ctrl+S', _saveFile),
            _buildMenuItem('另存为', 'Ctrl+Shift+S', _saveAsFile),
            _buildMenuItem(
              settings.autoSaveEnabled ? '关闭自动保存' : '开启自动保存',
              '',
              _toggleAutoSave,
            ),
            const PopupMenuDivider(),
            _buildMenuItem('历史修改', 'Ctrl+Shift+H', _showHistory),
            _buildMenuItem('最近打开', '', _showRecentFilesDialog),
            _buildMenuItem('重新加载', 'F5', _reloadFile),
          ], onSurfaceColor),
          _buildToolbarButton('编辑', [
            _buildMenuItem('撤销', 'Ctrl+Z', _undo),
            _buildMenuItem('重做', 'Ctrl+Y', _redo),
            const PopupMenuDivider(),
            _buildMenuItem('剪切', 'Ctrl+X', _cutSelection),
            _buildMenuItem('复制', 'Ctrl+C', _copySelection),
            _buildMenuItem('粘贴', 'Ctrl+V', _pasteClipboard),
            _buildMenuItem('全选', 'Ctrl+A', _selectAll),
            const PopupMenuDivider(),
            _buildMenuItem('查找', 'Ctrl+F', () => _showSearch()),
            _buildMenuItem('替换', 'Ctrl+H', () => _showSearch(replace: true)),
            _buildMenuItem('转到行', 'Ctrl+G', _showGoToLine),
          ], onSurfaceColor),
          _buildToolbarButton('视图', [
            _buildMenuItem('放大字体', 'Ctrl++', _zoomIn),
            _buildMenuItem('缩小字体', 'Ctrl+-', _zoomOut),
            _buildMenuItem('重置字体', 'Ctrl+0', _resetFontSize),
            const PopupMenuDivider(),
            _buildMenuItem('文档统计', '', _showDocumentStats),
            _buildMenuItem('切换主题', 'Ctrl+Shift+D', _toggleTheme),
            _buildMenuItem(
              settings.liquidGlassEnabled ? '关闭液态玻璃' : '液态玻璃效果',
              'Ctrl+Shift+L',
              _toggleLiquidGlass,
            ),
            _buildMenuItem(
              settings.liteMode ? '关闭轻量模式' : '轻量模式',
              'Ctrl+Shift+E',
              _toggleLiteMode,
            ),
            if (_isDesktopPlatform) ...[
              _buildMenuItem(
                _isFullScreen ? '退出全屏' : '全屏',
                'F11',
                _toggleFullScreen,
              ),
              _buildMenuItem(
                _isAlwaysOnTop ? '取消窗口置顶' : '窗口置顶',
                '',
                _toggleAlwaysOnTop,
              ),
            ],
            if (_isMarkdownFile) ...[
              const PopupMenuDivider(),
              _buildMenuItem(
                _isSplitView ? '关闭分屏' : '分屏实时预览',
                'Ctrl+Shift+M',
                _toggleSplitView,
              ),
              _buildMenuItem(
                _isMarkdownPreview ? '退出预览' : 'Markdown 预览',
                'Ctrl+Shift+V',
                _toggleMarkdownPreview,
              ),
            ],
          ], onSurfaceColor),
          _buildToolbarButton(
            '编码',
            [
              for (final kind in TextEncodingKind.values)
                _buildEncodingMenuItem(kind),
            ],
            onSurfaceColor,
          ),
          const Spacer(),
          IconButton(
            icon: AnimatedSwitcher(
              duration: motionDuration(context, AppMotion.fast),
              transitionBuilder: (child, animation) {
                return RotationTransition(
                  turns: Tween<double>(begin: 0.8, end: 1.0).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                );
              },
              child: Icon(
                _settingsService.settings.effectiveDarkMode
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
                key: ValueKey<bool>(
                  _settingsService.settings.effectiveDarkMode,
                ),
                size: 18,
                color: onSurfaceColor.withValues(alpha: 0.8),
              ),
            ),
            onPressed: _toggleTheme,
            tooltip: '切换主题 (Ctrl+Shift+D)',
            splashRadius: 18,
          ),
          IconButton(
            icon: Icon(
              Icons.search,
              size: 18,
              color: onSurfaceColor.withValues(alpha: 0.8),
            ),
            onPressed: () => _showSearch(),
            tooltip: '查找 (Ctrl+F)',
            splashRadius: 18,
          ),
        ],
      ),
    );
  }

  PopupMenuItem _buildEncodingMenuItem(TextEncodingKind kind) {
    final isDark = _settingsService.settings.effectiveDarkMode;
    final selected = _fileEncoding == kind;
    final accentColor = _settingsService.settings.enableCustomColor
        ? _settingsService.settings.accentColor
        : const Color(0xFFD0BCFF);
    return PopupMenuItem(
      onTap: () => _setFileEncoding(kind),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: selected
                ? Icon(Icons.check, size: 16, color: accentColor)
                : null,
          ),
          const SizedBox(width: 4),
          Text(
            EncodingDetector.label(kind),
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? const Color(0xFFE6E1E5)
                  : const Color(0xFF1D1B20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbarButton(
    String label,
    List<PopupMenuEntry> items,
    Color onSurfaceColor,
  ) {
    return PopupMenuButton(
      offset: const Offset(0, 40),
      color: _settingsService.settings.effectiveDarkMode
          ? const Color(0xFF2B2930)
          : const Color(0xFFFEF7FF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: HoverScale(
        scale: 1.04,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: onSurfaceColor),
          ),
        ),
      ),
      itemBuilder: (context) => items,
    );
  }

  PopupMenuItem _buildMenuItem(
    String label,
    String shortcut,
    VoidCallback onTap,
  ) {
    final isDark = _settingsService.settings.effectiveDarkMode;
    return PopupMenuItem(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? const Color(0xFFE6E1E5)
                  : const Color(0xFF1D1B20),
            ),
          ),
          const SizedBox(width: 24),
          Text(
            shortcut,
            style: TextStyle(
              fontSize: 12,
              color: isDark
                  ? const Color(0xFF938F99)
                  : const Color(0xFF79747E),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContentArea(
    Color accentColor,
    Color onSurfaceColor,
    Color surfaceColor,
  ) {
    if (_isSplitView) {
      return Row(
        children: [
          Expanded(
            child: RepaintBoundary(
              child: _buildTextArea(accentColor, onSurfaceColor, surfaceColor),
            ),
          ),
          Container(
            width: 1,
            color: onSurfaceColor.withValues(alpha: 0.2),
          ),
          Expanded(
            child: RepaintBoundary(
              child: _buildMarkdownPreviewArea(accentColor, surfaceColor),
            ),
          ),
        ],
      );
    }

    if (_isMarkdownPreview) {
      return RepaintBoundary(
        child: _buildMarkdownPreviewArea(accentColor, surfaceColor),
      );
    }

    if (_isJsonPreview && _isJsonFile) {
      return Container(
        color: surfaceColor.withValues(alpha: 0.3),
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: RepaintBoundary(
            child: JsonHighlightWidget(
              jsonText: _controller.text,
              isDark: _settingsService.settings.effectiveDarkMode,
            ),
          ),
        ),
      );
    }

    return _buildTextArea(accentColor, onSurfaceColor, surfaceColor);
  }

  String? get _currentDirectory {
    if (_currentFile.isEmpty) return null;
    final normalized = _currentFile.replaceAll('\\', '/');
    final index = normalized.lastIndexOf('/');
    if (index <= 0) return null;
    return _currentFile.substring(0, index);
  }

  Widget _buildMarkdownPreviewArea(Color accentColor, Color surfaceColor) {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;
    return Container(
      color: surfaceColor.withValues(alpha: 0.3),
      child: ValueListenableBuilder<String>(
        valueListenable: _previewText,
        builder: (context, text, _) {
          return MarkdownPreview(
            data: text,
            isDark: isDark,
            accentColor: accentColor,
            controller: _previewScrollController,
            fontSize: settings.editorFontSize,
            baseDirectory: _currentDirectory,
          );
        },
      ),
    );
  }

  Widget _buildPlainTextViewer(Color onSurfaceColor, String text) {
    final fontSize = _settingsService.settings.editorFontSize;
    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: RepaintBoundary(
          child: SelectableText(
            text,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.6,
              fontFamily: 'Consolas',
              color: onSurfaceColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextArea(
    Color accentColor,
    Color onSurfaceColor,
    Color surfaceColor,
  ) {
    final settings = _settingsService.settings;
    final isDark = settings.effectiveDarkMode;

    if (_isHighlightViewVisible) {
      if (_isLogFile) {
        return _buildLogViewer(accentColor, onSurfaceColor, isDark);
      }
      return _buildCSharpViewer(accentColor, onSurfaceColor, isDark);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      child: Focus(
        onKeyEvent: _handleEditorKeyEvent,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          scrollController: _editorScrollController,
          undoController: _undoController,
          maxLines: null,
          expands: true,
          style: TextStyle(
            fontSize: settings.editorFontSize,
            height: 1.6,
            color: onSurfaceColor,
            fontFamily: 'Consolas',
          ),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: '开始输入...',
            hintStyle: TextStyle(
              color: onSurfaceColor.withValues(alpha: 0.5),
            ),
            contentPadding: EdgeInsets.zero,
          ),
          cursorColor: accentColor,
          cursorWidth: 2,
          cursorRadius: const Radius.circular(1),
          selectionControls: materialTextSelectionControls,
        ),
      ),
    );
  }

  Widget _buildLogViewer(
    Color accentColor,
    Color onSurfaceColor,
    bool isDark,
  ) {
    final text = _controller.text;
    if (text.length > _maxHighlightChars) {
      return _buildPlainTextViewer(onSurfaceColor, text);
    }
    final spans = _getLogSpans(text, isDark);
    final fontSize = (_settingsService.settings.editorFontSize - 1)
        .clamp(_minFontSize, _maxFontSize)
        .toDouble();

    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: RepaintBoundary(
          child: SelectableText.rich(
            TextSpan(children: spans),
            style: TextStyle(
              fontSize: fontSize,
              height: 1.5,
              fontFamily: 'Consolas',
              color: onSurfaceColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCSharpViewer(
    Color accentColor,
    Color onSurfaceColor,
    bool isDark,
  ) {
    final text = _controller.text;
    if (text.length > _maxHighlightChars) {
      return _buildPlainTextViewer(onSurfaceColor, text);
    }
    final spans = _getCSharpSpans(text, isDark);
    final fontSize = _settingsService.settings.editorFontSize;

    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: RepaintBoundary(
          child: SelectableText.rich(
            TextSpan(children: spans),
            style: TextStyle(
              fontSize: fontSize,
              height: 1.6,
              fontFamily: 'Consolas',
              color: onSurfaceColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(String label, Color color, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 10, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBar(Color onSurfaceColor, Color surfaceColor) {
    final settings = _settingsService.settings;
    final syncOn = settings.syncMarkdownScroll;
    final glass = settings.liquidGlassEnabled;
    final isDark = settings.effectiveDarkMode;

    return AnimatedContainer(
      duration: motionDuration(context, AppMotion.normal),
      curve: AppMotion.silk,
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surfaceColor.withValues(alpha: glass ? 0.12 : 0.5),
        border: Border(
          top: BorderSide(
            color: glass
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.06))
                : const Color(0xFF49454F).withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: motionDuration(context, AppMotion.fast),
                  switchInCurve: AppMotion.silk,
                  switchOutCurve: AppMotion.easeIn,
                  child: Text(
                    _isLoading
                        ? '加载中...'
                        : (_isModified ? '已修改' : '就绪'),
                    key: ValueKey<String>(
                      _isLoading
                          ? 'loading'
                          : (_isModified ? 'modified' : 'ready'),
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurfaceColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                if (_currentFile.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      _currentFile,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        color: onSurfaceColor.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ],
                if (_isMarkdownFile) ...[
                  const SizedBox(width: 8),
                  _buildStatusChip(
                    _isSplitView
                        ? (syncOn ? 'Markdown 分屏 · 同步' : 'Markdown 分屏')
                        : (_isMarkdownPreview ? 'Markdown 预览' : 'Markdown'),
                    onSurfaceColor.withValues(alpha: 0.8),
                  ),
                ],
                if (_isLogFile) ...[
                  const SizedBox(width: 6),
                  _buildStatusChip(
                    'Log',
                    const Color(0xFF4CAF50),
                    icon: Icons.terminal,
                  ),
                ],
                if (_isJsonFile) ...[
                  const SizedBox(width: 6),
                  _buildStatusChip(
                    'JSON',
                    const Color(0xFFFFC107),
                    icon: Icons.data_object,
                  ),
                ],
                if (_isCSharpFile) ...[
                  const SizedBox(width: 6),
                  _buildStatusChip(
                    'C#',
                    const Color(0xFF9C27B0),
                  ),
                ],
                if (settings.liteMode) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: '轻量模式已开启，点击关闭 (Ctrl+Shift+E)',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: _toggleLiteMode,
                        child: _buildStatusChip(
                          '轻量',
                          const Color(0xFF26A69A),
                          icon: Icons.eco_outlined,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<EditorStats>(
            valueListenable: _stats,
            builder: (context, stats, _) {
              return ValueListenableBuilder<CursorInfo>(
                valueListenable: _cursorInfo,
                builder: (context, cursor, _) {
                  final cursorLabel = cursor.line > 0
                      ? 'Ln ${cursor.line}, Col ${cursor.column}  |  '
                      : '';
                  final encodingLabel =
                      EncodingDetector.label(_fileEncoding);
                  return Text(
                    '$encodingLabel  |  $cursorLabel${stats.lines} 行 ${stats.characters} 字符 ${stats.words} 词',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurfaceColor.withValues(alpha: 0.7),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SidebarActionButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color accentColor;
  final Color onSurfaceColor;
  final bool active;

  const _SidebarActionButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.accentColor,
    required this.onSurfaceColor,
    required this.active,
  });

  @override
  State<_SidebarActionButton> createState() => _SidebarActionButtonState();
}

class _SidebarActionButtonState extends State<_SidebarActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accentColor = widget.accentColor;
    final reduceMotion = shouldReduceMotion(context);
    final scale = _hovered && !reduceMotion ? 1.07 : 1.0;
    return Tooltip(
      message: widget.tooltip,
      preferBelow: false,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: AnimatedScale(
          scale: scale,
          duration: motionDuration(context, AppMotion.fast),
          curve: AppMotion.silk,
          child: Container(
            width: 44,
            height: 44,
            margin: const EdgeInsets.symmetric(vertical: 3),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: widget.onPressed,
                borderRadius: BorderRadius.circular(8),
                hoverColor: Colors.transparent,
                splashColor: accentColor.withValues(alpha: 0.18),
                child: AnimatedContainer(
                  duration: motionDuration(context, AppMotion.fast),
                  curve: AppMotion.silk,
                  decoration: BoxDecoration(
                    color: widget.active
                        ? accentColor.withValues(alpha: 0.18)
                        : (_hovered
                            ? accentColor.withValues(alpha: 0.12)
                            : Colors.transparent),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    widget.icon,
                    size: 22,
                    color: widget.active
                        ? accentColor
                        : widget.onSurfaceColor
                            .withValues(alpha: _hovered ? 1.0 : 0.8),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EditorStats {
  final int characters;
  final int words;
  final int lines;

  const EditorStats({
    required this.characters,
    required this.words,
    required this.lines,
  });

  static const EditorStats empty =
      EditorStats(characters: 0, words: 0, lines: 1);

  factory EditorStats.fromText(String text) {
    final length = text.length;
    if (length == 0) return empty;

    int lines = 1;
    int words = 0;
    bool inWord = false;
    for (int i = 0; i < length; i++) {
      final c = text.codeUnitAt(i);
      final isWhitespace =
          c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x3000;
      if (c == 0x0A) lines++;
      if (isWhitespace) {
        inWord = false;
      } else if (!inWord) {
        words++;
        inWord = true;
      }
    }
    return EditorStats(characters: length, words: words, lines: lines);
  }
}

class CursorInfo {
  final int line;
  final int column;

  const CursorInfo({required this.line, required this.column});

  @override
  bool operator ==(Object other) {
    return other is CursorInfo && other.line == line && other.column == column;
  }

  @override
  int get hashCode => Object.hash(line, column);
}
