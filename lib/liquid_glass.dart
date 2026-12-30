import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app_motion.dart';

/// 液态玻璃材质面板（默认关闭；开启后使用背景模糊 + 半透明渐变 + 高光描边）
///
/// 性能优化：
/// - 通过 [BackdropGroup] + [BackdropFilter.grouped] 共享模糊采样
/// - 缓存 [ImageFilter]，避免每次重建创建原生滤镜
/// - 按平台自适应模糊半径，轻量模式下使用无模糊的半透明渐变
/// - 子内容包裹 [RepaintBoundary]，避免编辑区重绘触发背景模糊重算
class GlassPanel extends StatefulWidget {
  final bool enabled;
  final Color color;
  final double normalOpacity;
  final BorderRadius borderRadius;
  final BoxBorder? border;
  final Border? glassBorder;
  final List<BoxShadow>? boxShadow;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final double blurSigma;
  final bool isDark;
  final bool liteMode;
  final Widget? child;

  const GlassPanel({
    super.key,
    required this.enabled,
    required this.color,
    required this.borderRadius,
    this.normalOpacity = 1.0,
    this.border,
    this.glassBorder,
    this.boxShadow,
    this.margin,
    this.padding,
    this.width,
    this.height,
    this.blurSigma = 14,
    this.isDark = true,
    this.liteMode = false,
    this.child,
  });

  @override
  State<GlassPanel> createState() => _GlassPanelState();
}

class _GlassPanelState extends State<GlassPanel> {
  ImageFilter? _cachedFilter;
  double? _cachedSigma;

  double _effectiveSigma() {
    var sigma = widget.blurSigma;
    if (kIsWeb) {
      sigma *= 0.6;
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      sigma *= 0.75;
    }
    return sigma.clamp(4.0, 24.0).toDouble();
  }

  ImageFilter _filterFor(double sigma) {
    if (_cachedFilter == null || _cachedSigma != sigma) {
      _cachedSigma = sigma;
      _cachedFilter = ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.clamp,
      );
    }
    return _cachedFilter!;
  }

  Widget _clip(Widget child) {
    if (widget.borderRadius == BorderRadius.zero) return child;
    return ClipRRect(borderRadius: widget.borderRadius, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child ?? const SizedBox.shrink();

    if (!widget.enabled) {
      Widget inner = _clip(
        widget.padding != null
            ? Padding(
                padding: widget.padding!,
                child: RepaintBoundary(child: child),
              )
            : RepaintBoundary(child: child),
      );
      inner = AnimatedContainer(
        duration: motionDuration(context, AppMotion.normal),
        curve: AppMotion.silk,
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: widget.normalOpacity),
          borderRadius: widget.borderRadius,
          border: widget.border,
        ),
        child: inner,
      );
      final shadows = widget.liteMode ? const <BoxShadow>[] : widget.boxShadow;
      return Container(
        width: widget.width,
        height: widget.height,
        margin: widget.margin,
        decoration: (shadows == null || shadows.isEmpty)
            ? null
            : BoxDecoration(
                borderRadius: widget.borderRadius,
                boxShadow: shadows,
              ),
        child: inner,
      );
    }

    final glassAlpha =
        (widget.normalOpacity * 0.68).clamp(0.45, 0.82).toDouble();
    final highlight = widget.isDark ? Colors.white : Colors.black;
    final highlightAlpha = widget.isDark ? 0.05 : 0.025;
    final lite = widget.liteMode;

    Widget content = Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: lite
              ? [
                  Color.alphaBlend(
                    highlight.withValues(alpha: highlightAlpha * 1.4),
                    widget.color.withValues(alpha: glassAlpha + 0.08),
                  ),
                  widget.color.withValues(alpha: glassAlpha + 0.05),
                  Color.alphaBlend(
                    highlight.withValues(alpha: highlightAlpha),
                    widget.color.withValues(alpha: glassAlpha),
                  ),
                ]
              : [
                  widget.color.withValues(
                    alpha: (glassAlpha + 0.1).clamp(0.0, 1.0).toDouble(),
                  ),
                  widget.color.withValues(alpha: glassAlpha),
                  Color.alphaBlend(
                    highlight.withValues(alpha: highlightAlpha),
                    widget.color.withValues(alpha: glassAlpha),
                  ),
                ],
          stops: const [0.0, 0.58, 1.0],
        ),
        border: widget.glassBorder ?? widget.border,
      ),
      child: RepaintBoundary(child: child),
    );

    if (!lite) {
      final filter = _filterFor(_effectiveSigma());
      content = BackdropGroup.of(context) != null
          ? BackdropFilter.grouped(filter: filter, child: content)
          : BackdropFilter(filter: filter, child: content);
    }

    return Container(
      width: widget.width,
      height: widget.height,
      margin: widget.margin,
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        boxShadow: lite
            ? const []
            : widget.boxShadow ??
                [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
      ),
      child: _clip(content),
    );
  }
}
