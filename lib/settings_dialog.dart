import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'app_info.dart';
import 'app_motion.dart';
import 'settings_service.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key});

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  final SettingsService _settingsService = SettingsService();

  @override
  void initState() {
    super.initState();
    _settingsService.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    _settingsService.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _selectPhotoBackground() async {
    if (kIsWeb) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Web 端暂不支持照片背景，请使用桌面或移动端'),
            duration: Duration(milliseconds: 1600),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    const XTypeGroup typeGroup = XTypeGroup(
      label: 'images',
      extensions: ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp'],
    );
    final XFile? file = await openFile(acceptedTypeGroups: [typeGroup]);

    if (file != null) {
      _settingsService.setPhotoBackground(file.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settingsService.settings;
    final accentColor = settings.enableCustomColor 
        ? settings.accentColor 
        : const Color(0xFFD0BCFF);
    final isDark = settings.effectiveDarkMode;
    final surfaceColor = isDark ? const Color(0xFF1C1B1F) : const Color(0xFFFEF7FF);
    final onSurfaceColor = isDark ? const Color(0xFFE6E1E5) : const Color(0xFF1D1B20);
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth =
        (screenSize.width - 48).clamp(320.0, 500.0).toDouble();
    final dialogHeight =
        (screenSize.height - 96).clamp(360.0, 640.0).toDouble();

    return Dialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: dialogWidth,
        height: dialogHeight,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '设置',
                  style: TextStyle(
                    fontSize: 24,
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
            const SizedBox(height: 24),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionTitle('主题设置', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildThemeSelector(accentColor, onSurfaceColor),
                    const SizedBox(height: 24),
                    _buildSectionTitle('主题色', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildColorPicker(accentColor, onSurfaceColor),
                    const SizedBox(height: 24),
                    _buildSectionTitle('背景设置', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildSwitchTile(
                      '启用照片背景',
                      settings.enablePhotoBackground,
                      (value) => _settingsService.setEnablePhotoBackground(value),
                      accentColor,
                      onSurfaceColor,
                      subtitle: kIsWeb ? 'Web 端暂不支持照片背景，将回退为渐变背景' : null,
                    ),
                    if (settings.enablePhotoBackground) ...[
                      const SizedBox(height: 12),
                      _buildPhotoBackgroundSelector(accentColor, onSurfaceColor),
                      const SizedBox(height: 12),
                      _buildSliderTile(
                        '背景透明度',
                        settings.backgroundOpacity,
                        0.0,
                        1.0,
                        (value) => _settingsService.setBackgroundOpacity(value),
                        accentColor,
                        onSurfaceColor,
                      ),
                    ],
                    const SizedBox(height: 24),
                    _buildSectionTitle('编辑器', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildSliderTile(
                      '字体大小',
                      settings.editorFontSize,
                      10,
                      32,
                      (value) => _settingsService.setEditorFontSize(value),
                      accentColor,
                      onSurfaceColor,
                      divisions: 22,
                      formatter: (value) => '${value.round()} px',
                    ),
                    const SizedBox(height: 12),
                    _buildSwitchTile(
                      'Markdown 分屏同步滚动',
                      settings.syncMarkdownScroll,
                      (value) => _settingsService.setSyncMarkdownScroll(value),
                      accentColor,
                      onSurfaceColor,
                    ),
                    const SizedBox(height: 28),
                    _buildSectionTitle('自动保存与历史', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildSwitchTile(
                      '自动保存',
                      settings.autoSaveEnabled,
                      (value) => _settingsService.setAutoSaveEnabled(value),
                      accentColor,
                      onSurfaceColor,
                      subtitle: '定时保存已打开的文件；未命名文档与 Web 端自动记录历史快照，关闭/切换文件时自动保存',
                    ),
                    if (settings.autoSaveEnabled) ...[
                      const SizedBox(height: 12),
                      _buildAutoSaveIntervalTile(accentColor, onSurfaceColor, isDark),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: onSurfaceColor.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.history, size: 18, color: accentColor),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '历史修改：文件菜单 / 侧边栏历史按钮 / Ctrl+Shift+H，自动保留最近 40 个版本',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.35,
                                color: onSurfaceColor.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    _buildSectionTitle('性能与便携', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildSwitchTile(
                      '轻量模式（省电 / 低配设备）',
                      settings.liteMode,
                      (value) => _settingsService.setLiteMode(value),
                      accentColor,
                      onSurfaceColor,
                      subtitle: '关闭玻璃模糊、悬停缩放与过渡动画，降低内存与 GPU 占用；支持 Ctrl+Shift+E 快捷切换',
                    ),
                    const SizedBox(height: 24),
                    _buildSectionTitle('界面设置', accentColor, onSurfaceColor),
                    const SizedBox(height: 16),
                    _buildSliderTile(
                      '控件不透明度',
                      settings.controlOpacity,
                      0.3,
                      1.0,
                      (value) => _settingsService.setControlOpacity(value),
                      accentColor,
                      onSurfaceColor,
                    ),
                    const SizedBox(height: 12),
                    _buildSwitchTile(
                      '液态玻璃效果（实时折射）',
                      settings.liquidGlassEnabled,
                      (value) =>
                          _settingsService.setLiquidGlassEnabled(value),
                      accentColor,
                      onSurfaceColor,
                      subtitle: 'Shader 实时折射/色散/高光（Impeller 直采背景，Skia 采样背景快照；Web 回退模糊），默认关闭；轻量模式自动降级',
                    ),
                    const SizedBox(height: 32),
                    _buildAboutSection(accentColor, onSurfaceColor, isDark),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAboutSection(Color accentColor, Color onSurfaceColor, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.edit_note,
                size: 32,
                color: accentColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FlutterNotePad',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: onSurfaceColor,
                      ),
                    ),
                    Text(
                      '版本 $kAppVersion',
                      style: TextStyle(
                        fontSize: 12,
                        color: onSurfaceColor.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.code,
                  size: 14,
                  color: accentColor,
                ),
                const SizedBox(width: 6),
                Text(
                  'linfon18 @ Loft Games',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '高性能跨平台文本编辑器 · Markdown 同步预览 · 多编码支持',
            style: TextStyle(
              fontSize: 11,
              color: onSurfaceColor.withValues(alpha: 0.5),
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 16),
          _buildGithubCard(onSurfaceColor, isDark),
        ],
      ),
    );
  }

  Widget _buildGithubCard(Color onSurfaceColor, bool isDark) {
    return GestureDetector(
      onTap: () async {
        await Clipboard.setData(
          const ClipboardData(text: 'https://github.com/linfon18/FlutterNotePad'),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GitHub 链接已复制到剪贴板'),
            duration: Duration(milliseconds: 1400),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF24292E) : const Color(0xFFF6F8FA),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? const Color(0xFF30363D) : const Color(0xFFE1E4E8),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.code_outlined,
              size: 20,
              color: isDark ? const Color(0xFF8B949E) : const Color(0xFF586069),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GitHub',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? const Color(0xFF8B949E) : const Color(0xFF586069),
                    ),
                  ),
                  Text(
                    'github.com/linfon18/FlutterNotePad',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: onSurfaceColor,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.copy_outlined,
              size: 16,
              color: onSurfaceColor.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, Color accentColor, Color onSurfaceColor) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: onSurfaceColor,
          ),
        ),
      ],
    );
  }

  Widget _buildThemeSelector(Color accentColor, Color onSurfaceColor) {
    final settings = _settingsService.settings;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '选择主题风格',
            style: TextStyle(
              fontSize: 13,
              color: onSurfaceColor.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildThemeOption(
                  '自动',
                  Icons.brightness_auto,
                  settings.useSystemTheme,
                  () => _settingsService
                      .setThemeOption(useSystemTheme: true),
                  accentColor,
                  onSurfaceColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildThemeOption(
                  '浅色',
                  Icons.light_mode,
                  !settings.useSystemTheme && !settings.isDarkMode,
                  () => _settingsService
                      .setThemeOption(useSystemTheme: false, isDarkMode: false),
                  accentColor,
                  onSurfaceColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildThemeOption(
                  '深色',
                  Icons.dark_mode,
                  !settings.useSystemTheme && settings.isDarkMode,
                  () => _settingsService
                      .setThemeOption(useSystemTheme: false, isDarkMode: true),
                  accentColor,
                  onSurfaceColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThemeOption(
    String label,
    IconData icon,
    bool isSelected,
    VoidCallback onTap,
    Color accentColor,
    Color onSurfaceColor,
  ) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: motionDuration(context, AppMotion.fast),
        curve: AppMotion.silk,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? accentColor.withValues(alpha: 0.2) : onSurfaceColor.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? accentColor : onSurfaceColor.withValues(alpha: 0.1),
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSelected ? accentColor : onSurfaceColor.withValues(alpha: 0.6),
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isSelected ? accentColor : onSurfaceColor.withValues(alpha: 0.6),
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorPicker(Color accentColor, Color onSurfaceColor) {
    final colors = [
      const Color(0xFFD0BCFF),
      const Color(0xFF9C27B0),
      const Color(0xFF673AB7),
      const Color(0xFF3F51B5),
      const Color(0xFF2196F3),
      const Color(0xFF03A9F4),
      const Color(0xFF00BCD4),
      const Color(0xFF009688),
      const Color(0xFF4CAF50),
      const Color(0xFF8BC34A),
      const Color(0xFFCDDC39),
      const Color(0xFFFFEB3B),
      const Color(0xFFFFC107),
      const Color(0xFFFF9800),
      const Color(0xFFFF5722),
      const Color(0xFFF44336),
      const Color(0xFFE91E63),
      const Color(0xFF9E9E9E),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '选择主题色',
                style: TextStyle(
                  fontSize: 13,
                  color: onSurfaceColor.withValues(alpha: 0.7),
                ),
              ),
              Switch(
                value: _settingsService.settings.enableCustomColor,
                onChanged: (value) => _settingsService.setEnableCustomColor(value),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: colors.map((color) {
              final isSelected = _settingsService.settings.accentColor == color;
              return GestureDetector(
                onTap: () => _settingsService.setAccentColor(color),
                child: AnimatedContainer(
                  duration: motionDuration(context, AppMotion.fast),
                  curve: AppMotion.silk,
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? onSurfaceColor : Colors.transparent,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: isSelected
                      ? Icon(
                          Icons.check,
                          color: color.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                          size: 18,
                        )
                      : null,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoBackgroundSelector(Color accentColor, Color onSurfaceColor) {
    final settings = _settingsService.settings;
    final backgroundPath = settings.photoBackgroundPath;
    final hasPreview = !kIsWeb &&
        backgroundPath != null &&
        backgroundPath.isNotEmpty &&
        File(backgroundPath).existsSync();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '照片背景',
            style: TextStyle(
              fontSize: 13,
              color: onSurfaceColor.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 12),
          if (hasPreview)
            Container(
              height: 100,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                image: DecorationImage(
                  image: ResizeImage(
                    FileImage(File(backgroundPath)),
                    width: 360,
                    allowUpscaling: false,
                  ),
                  fit: BoxFit.cover,
                ),
              ),
            )
          else
            Container(
              height: 100,
              width: double.infinity,
              decoration: BoxDecoration(
                color: onSurfaceColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: onSurfaceColor.withValues(alpha: 0.2)),
              ),
              child: Center(
                child: Icon(
                  Icons.image,
                  size: 40,
                  color: onSurfaceColor.withValues(alpha: 0.3),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _selectPhotoBackground,
                  icon: Icon(Icons.folder_open, color: accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white),
                  label: Text(
                    '选择图片',
                    style: TextStyle(
                      color: accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              if (settings.photoBackgroundPath != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _settingsService.setPhotoBackground(null),
                  icon: Icon(Icons.delete, color: Colors.red.withValues(alpha: 0.8)),
                  tooltip: '删除背景',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchTile(
    String title,
    bool value,
    ValueChanged<bool> onChanged,
    Color accentColor,
    Color onSurfaceColor, {
    String? subtitle,
  }) {
    return AnimatedContainer(
      duration: motionDuration(context, AppMotion.normal),
      curve: AppMotion.silk,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: value
            ? accentColor.withValues(alpha: 0.1)
            : onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: value
              ? accentColor.withValues(alpha: 0.35)
              : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: onSurfaceColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: onSurfaceColor.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            onChanged: onChanged,
            thumbColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return accentColor;
              }
              return onSurfaceColor.withValues(alpha: 0.5);
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildAutoSaveIntervalTile(
    Color accentColor,
    Color onSurfaceColor,
    bool isDark,
  ) {
    final current = _settingsService.settings.autoSaveIntervalSeconds;
    const options = [15, 30, 60, 300];
    final value = options.contains(current) ? current : 30;
    String label(int seconds) =>
        seconds < 60 ? '$seconds 秒' : '${seconds ~/ 60} 分钟';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '自动保存间隔',
              style: TextStyle(fontSize: 14, color: onSurfaceColor),
            ),
          ),
          DropdownButton<int>(
            value: value,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(8),
            dropdownColor:
                isDark ? const Color(0xFF2B2930) : const Color(0xFFFEF7FF),
            style: TextStyle(fontSize: 13, color: onSurfaceColor),
            icon: Icon(Icons.expand_more, size: 18, color: accentColor),
            items: [
              for (final seconds in options)
                DropdownMenuItem<int>(
                  value: seconds,
                  child: Text(label(seconds)),
                ),
            ],
            onChanged: (seconds) {
              if (seconds != null) {
                _settingsService.setAutoSaveIntervalSeconds(seconds);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSliderTile(
    String title,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
    Color accentColor,
    Color onSurfaceColor, {
    int? divisions,
    String Function(double)? formatter,
  }) {
    final valueLabel =
        formatter != null ? formatter(value) : '${(value * 100).toInt()}%';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: onSurfaceColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  color: onSurfaceColor,
                ),
              ),
              Text(
                valueLabel,
                style: TextStyle(
                  fontSize: 12,
                  color: accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
            activeColor: accentColor,
            inactiveColor: onSurfaceColor.withValues(alpha: 0.2),
          ),
        ],
      ),
    );
  }
}
