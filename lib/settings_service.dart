import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  bool enablePhotoBackground;
  String? photoBackgroundPath;
  double backgroundOpacity;
  double controlOpacity;

  Color accentColor;
  bool enableCustomColor;
  bool isDarkMode;
  bool useSystemTheme;

  bool simulateFluentDesign;

  double editorFontSize;
  bool syncMarkdownScroll;
  bool liquidGlassEnabled;
  bool liteMode;
  bool autoSaveEnabled;
  int autoSaveIntervalSeconds;
  List<String> recentFiles;

  AppSettings({
    this.enablePhotoBackground = false,
    this.photoBackgroundPath,
    this.backgroundOpacity = 0.4,
    this.controlOpacity = 0.92,
    this.accentColor = const Color(0xFFD0BCFF),
    this.enableCustomColor = false,
    this.isDarkMode = true,
    this.useSystemTheme = false,
    this.simulateFluentDesign = false,
    this.editorFontSize = 15.0,
    this.syncMarkdownScroll = true,
    this.liquidGlassEnabled = false,
    this.liteMode = false,
    this.autoSaveEnabled = true,
    this.autoSaveIntervalSeconds = 30,
    List<String>? recentFiles,
  }) : recentFiles = recentFiles ?? [];

  /// 实际生效的深色模式（支持跟随系统主题）
  bool get effectiveDarkMode {
    if (!useSystemTheme) return isDarkMode;
    final brightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return brightness == Brightness.dark;
  }

  Map<String, dynamic> toJson() {
    return {
      'enablePhotoBackground': enablePhotoBackground,
      'photoBackgroundPath': photoBackgroundPath,
      'backgroundOpacity': backgroundOpacity,
      'controlOpacity': controlOpacity,
      'accentColor': accentColor.toARGB32(),
      'enableCustomColor': enableCustomColor,
      'isDarkMode': isDarkMode,
      'useSystemTheme': useSystemTheme,
      'simulateFluentDesign': simulateFluentDesign,
      'editorFontSize': editorFontSize,
      'syncMarkdownScroll': syncMarkdownScroll,
      'liquidGlassEnabled': liquidGlassEnabled,
      'liteMode': liteMode,
      'autoSaveEnabled': autoSaveEnabled,
      'autoSaveIntervalSeconds': autoSaveIntervalSeconds,
      'recentFiles': recentFiles,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      enablePhotoBackground: json['enablePhotoBackground'] ?? false,
      photoBackgroundPath: json['photoBackgroundPath'],
      backgroundOpacity: (json['backgroundOpacity'] ?? 0.4).toDouble(),
      controlOpacity: (json['controlOpacity'] ?? 0.92).toDouble(),
      accentColor: Color(json['accentColor'] ?? 0xFFD0BCFF),
      enableCustomColor: json['enableCustomColor'] ?? false,
      isDarkMode: json['isDarkMode'] ?? true,
      useSystemTheme: json['useSystemTheme'] ?? false,
      simulateFluentDesign: json['simulateFluentDesign'] ?? false,
      editorFontSize: (json['editorFontSize'] ?? 15.0).toDouble().clamp(10.0, 32.0).toDouble(),
      syncMarkdownScroll: json['syncMarkdownScroll'] ?? true,
      liquidGlassEnabled: json['liquidGlassEnabled'] ?? false,
      liteMode: json['liteMode'] ?? false,
      autoSaveEnabled: json['autoSaveEnabled'] ?? true,
      autoSaveIntervalSeconds: ((json['autoSaveIntervalSeconds'] ?? 30) as num)
          .toInt()
          .clamp(5, 3600)
          .toInt(),
      recentFiles: ((json['recentFiles'] as List?) ?? const [])
          .whereType<String>()
          .take(10)
          .toList(),
    );
  }
}

class SettingsService extends ChangeNotifier with WidgetsBindingObserver {
  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  late SharedPreferences _prefs;
  AppSettings _settings = AppSettings();
  bool _initialized = false;
  bool _saving = false;
  String? _pendingPayload;

  AppSettings get settings => _settings;

  Future<void> init() async {
    if (_initialized) return;
    WidgetsBinding.instance.addObserver(this);
    _prefs = await SharedPreferences.getInstance();
    _loadSettings();
    _initialized = true;
  }

  @override
  void didChangePlatformBrightness() {
    if (_settings.useSystemTheme) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _loadSettings() {
    final jsonString = _prefs.getString('app_settings');
    if (jsonString != null) {
      try {
        final json = jsonDecode(jsonString);
        _settings = AppSettings.fromJson(json);
        notifyListeners();
      } catch (e) {
        debugPrint('加载设置失败: $e');
      }
    }
  }

  /// 立即通知 UI，并合并高频写入：拖动滑块时只保留最新快照，避免磁盘写入堆积。
  void _saveSettings() {
    notifyListeners();
    _pendingPayload = jsonEncode(_settings.toJson());
    if (_saving) return;
    unawaited(_flushSave());
  }

  Future<void> _flushSave() async {
    _saving = true;
    try {
      while (_pendingPayload != null) {
        final payload = _pendingPayload!;
        _pendingPayload = null;
        await _prefs.setString('app_settings', payload);
      }
    } catch (e) {
      debugPrint('保存设置失败: $e');
      _pendingPayload = null;
    } finally {
      _saving = false;
    }
  }

  void setEnablePhotoBackground(bool value) {
    _settings.enablePhotoBackground = value;
    _saveSettings();
  }

  void setPhotoBackgroundPath(String? path) {
    _settings.photoBackgroundPath = path;
    _saveSettings();
  }

  void setPhotoBackground(String? path) {
    _settings.photoBackgroundPath = path;
    _saveSettings();
  }

  void setBackgroundOpacity(double value) {
    _settings.backgroundOpacity = value;
    _saveSettings();
  }

  void setControlOpacity(double value) {
    _settings.controlOpacity = value;
    _saveSettings();
  }

  void setAccentColor(Color color) {
    _settings.accentColor = color;
    _saveSettings();
  }

  void setEnableCustomColor(bool value) {
    _settings.enableCustomColor = value;
    _saveSettings();
  }

  void setIsDarkMode(bool value) {
    _settings.isDarkMode = value;
    _saveSettings();
  }

  void setDarkMode(bool value) {
    _settings.isDarkMode = value;
    _settings.useSystemTheme = false;
    _saveSettings();
  }

  void setUseSystemTheme(bool value) {
    _settings.useSystemTheme = value;
    _saveSettings();
  }

  void setThemeOption({required bool useSystemTheme, bool? isDarkMode}) {
    _settings.useSystemTheme = useSystemTheme;
    if (isDarkMode != null) {
      _settings.isDarkMode = isDarkMode;
    }
    _saveSettings();
  }

  void setSimulateFluentDesign(bool value) {
    _settings.simulateFluentDesign = value;
    _saveSettings();
  }

  void setEditorFontSize(double value) {
    _settings.editorFontSize = value.clamp(10.0, 32.0).toDouble();
    _saveSettings();
  }

  void setSyncMarkdownScroll(bool value) {
    _settings.syncMarkdownScroll = value;
    _saveSettings();
  }

  void setLiquidGlassEnabled(bool value) {
    _settings.liquidGlassEnabled = value;
    _saveSettings();
  }

  void setLiteMode(bool value) {
    _settings.liteMode = value;
    _saveSettings();
  }

  void setAutoSaveEnabled(bool value) {
    _settings.autoSaveEnabled = value;
    _saveSettings();
  }

  void setAutoSaveIntervalSeconds(int seconds) {
    _settings.autoSaveIntervalSeconds = seconds.clamp(5, 3600).toInt();
    _saveSettings();
  }

  void addRecentFile(String path) {
    if (path.isEmpty) return;
    final list = _settings.recentFiles;
    if (list.isNotEmpty && list.first == path) return;
    list.remove(path);
    list.insert(0, path);
    if (list.length > 10) {
      list.removeRange(10, list.length);
    }
    _saveSettings();
  }

  void removeRecentFile(String path) {
    if (_settings.recentFiles.remove(path)) {
      _saveSettings();
    }
  }

  void clearRecentFiles() {
    if (_settings.recentFiles.isEmpty) return;
    _settings.recentFiles.clear();
    _saveSettings();
  }

  void resetToDefaults() {
    _settings = AppSettings();
    _saveSettings();
  }
}
