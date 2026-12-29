import 'dart:ui';

import 'package:flutter/material.dart';
import 'app_motion.dart';

/// 液态玻璃材质面板（默认关闭；开启后使用背景模糊 + 半透明渐变 + 高光描边）
class GlassPanel extends StatelessWidget {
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
    this.blurSigma = 18,
    this.isDark = true,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return AnimatedContainer(
        duration: AppMotion.normal,
        curve: AppMotion.easeOut,
        width: width,
        height: height,
        margin: margin,
        decoration: BoxDecoration(
          color: color.withValues(alpha: normalOpacity),
          borderRadius: borderRadius,
          border: border,
          boxShadow: boxShadow,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: padding != null
              ? Padding(padding: padding!, child: child)
              : child,
        ),
      );
    }

    final glassAlpha = (normalOpacity * 0.68).clamp(0.45, 0.82).toDouble();
    final highlight = isDark ? Colors.white : Colors.black;
    final highlightAlpha = isDark ? 0.05 : 0.025;

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: blurSigma,
            sigmaY: blurSigma,
            tileMode: TileMode.decal,
          ),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(
                    alpha: (glassAlpha + 0.1).clamp(0.0, 1.0).toDouble(),
                  ),
                  color.withValues(alpha: glassAlpha),
                  Color.alphaBlend(
                    highlight.withValues(alpha: highlightAlpha),
                    color.withValues(alpha: glassAlpha),
                  ),
                ],
                stops: const [0.0, 0.58, 1.0],
              ),
              border: glassBorder ?? border,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
