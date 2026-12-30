import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app_motion.dart';

/// 液态玻璃材质面板（默认关闭；开启后使用背景模糊 + 半透明渐变 + 高光描边）
///
/// 视觉增强：
/// - 渐变镜面描边 + 内圈倒角高光，模拟玻璃边缘厚度
/// - 左上径向高光、斜向高光带与底部暗角，增强通透感
/// - 鼠标移入时播放一次斜向流光扫过（轻量模式/减少动效时关闭）
///
/// 性能优化：
/// - 通过 [BackdropGroup] + [BackdropFilter.grouped] 共享模糊采样
/// - 缓存 [ImageFilter]，避免每次重建创建原生滤镜
/// - 按平台自适应模糊半径，轻量模式下使用无模糊的半透明渐变
/// - 子内容与高光层分别包裹 [RepaintBoundary]，避免编辑区重绘触发背景模糊重算
class GlassPanel extends StatefulWidget {
  final bool enabled;
  final Color color;
  final double normalOpacity;
  final BorderRadius borderRadius;
  final BoxBorder? border;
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
    this.boxShadow,
    this.margin,
    this.padding,
    this.width,
    this.height,
    this.blurSigma = 18,
    this.isDark = true,
    this.liteMode = false,
    this.child,
  });

  @override
  State<GlassPanel> createState() => _GlassPanelState();
}

class _GlassPanelState extends State<GlassPanel>
    with SingleTickerProviderStateMixin {
  ImageFilter? _cachedFilter;
  double? _cachedSigma;
  late final AnimationController _sheenController;

  @override
  void initState() {
    super.initState();
    _sheenController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void dispose() {
    _sheenController.dispose();
    super.dispose();
  }

  void _playSheen() {
    if (!mounted || !widget.enabled || widget.liteMode) return;
    if (shouldReduceMotion(context)) return;
    _sheenController.forward(from: 0);
  }

  double _effectiveSigma() {
    var sigma = widget.blurSigma;
    if (kIsWeb) {
      sigma *= 0.55;
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      sigma *= 0.72;
    }
    return sigma.clamp(6.0, 36.0).toDouble();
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
        (widget.normalOpacity * 0.66).clamp(0.48, 0.78).toDouble();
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
                  Color.alphaBlend(
                    Colors.white.withValues(alpha: widget.isDark ? 0.16 : 0.45),
                    widget.color.withValues(
                      alpha: (glassAlpha + 0.05).clamp(0.0, 1.0).toDouble(),
                    ),
                  ),
                  widget.color.withValues(alpha: glassAlpha),
                  Color.alphaBlend(
                    highlight.withValues(alpha: highlightAlpha * 1.6),
                    widget.color.withValues(alpha: glassAlpha),
                  ),
                ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: RepaintBoundary(child: child),
    );

    final glassBody = Stack(
      fit: StackFit.passthrough,
      children: [
        content,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _GlassEdgePainter(
                  borderRadius: widget.borderRadius,
                  isDark: widget.isDark,
                  lite: lite,
                ),
              ),
            ),
          ),
        ),
        if (!lite)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _GlassSheenPainter(
                    borderRadius: widget.borderRadius,
                    sheen: _sheenController,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    Widget glass = glassBody;
    if (!lite) {
      final filter = _filterFor(_effectiveSigma());
      glass = BackdropGroup.of(context) != null
          ? BackdropFilter.grouped(filter: filter, child: glass)
          : BackdropFilter(filter: filter, child: glass);
    }

    Widget result = Container(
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
                    color: Colors.black.withValues(alpha: 0.26),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
      ),
      child: _clip(glass),
    );

    if (!lite) {
      result = MouseRegion(
        onEnter: (_) => _playSheen(),
        child: result,
      );
    }
    return result;
  }
}

/// 静态玻璃质感层：径向高光、斜向高光带、底部暗角与渐变描边
class _GlassEdgePainter extends CustomPainter {
  final BorderRadius borderRadius;
  final bool isDark;
  final bool lite;

  _GlassEdgePainter({
    required this.borderRadius,
    required this.isDark,
    required this.lite,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);
    final maxSide = math.max(size.width, size.height);

    canvas.save();
    canvas.clipRRect(rrect);

    // 左上角镜面高光
    final glowRect = Rect.fromCircle(
      center: Offset(size.width * 0.16, 0),
      radius: maxSide * (lite ? 0.48 : 0.75),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(
              alpha: isDark
                  ? (lite ? 0.12 : 0.22)
                  : (lite ? 0.28 : 0.42),
            ),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 1.0],
        ).createShader(glowRect),
    );

    // 斜向高光带
    final streak = Path()
      ..moveTo(0, size.height * 0.12)
      ..lineTo(size.width * 0.55, 0)
      ..lineTo(size.width * 0.82, 0)
      ..lineTo(0, size.height * 0.42)
      ..close();
    canvas.drawPath(
      streak,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(
              alpha: isDark ? (lite ? 0.06 : 0.12) : 0.28,
            ),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    if (!lite) {
      // 底部厚度暗角
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.center,
            end: Alignment.bottomRight,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: isDark ? 0.16 : 0.05),
            ],
          ).createShader(rect),
      );
    }

    // 外圈渐变镜面描边
    final strokeWidth = lite ? 1.0 : 1.4;
    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.62 : 0.85),
          Colors.white.withValues(alpha: isDark ? 0.16 : 0.30),
          Colors.white.withValues(alpha: isDark ? 0.04 : 0.08),
          Colors.black.withValues(alpha: isDark ? 0.28 : 0.10),
        ],
        stops: const [0.0, 0.35, 0.7, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(strokeWidth / 2), edgePaint);

    // 内圈倒角细高光
    if (!lite) {
      final inner = rrect.deflate(2.2);
      canvas.drawRRect(
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: isDark ? 0.18 : 0.5),
              Colors.transparent,
              Colors.black.withValues(alpha: isDark ? 0.14 : 0.04),
            ],
          ).createShader(rect),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassEdgePainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.lite != lite ||
        oldDelegate.borderRadius != borderRadius;
  }
}

/// 鼠标移入时播放一次的斜向流光扫过
class _GlassSheenPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final Animation<double> sheen;

  _GlassSheenPainter({
    required this.borderRadius,
    required this.sheen,
  }) : super(repaint: sheen);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = sheen.value;
    if (t <= 0 || t >= 1) return;

    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);
    final extendWidth = math.max(size.width, 200.0);
    final bandWidth = extendWidth * 0.22;
    final x = -bandWidth * 1.5 +
        (extendWidth + bandWidth * 2) * Curves.easeInOut.transform(t);
    final bandRect = Rect.fromLTWH(
      x,
      -size.height * 0.3,
      bandWidth,
      size.height * 1.6,
    );

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.translate(bandRect.center.dx, bandRect.center.dy);
    canvas.rotate(-0.35);
    canvas.translate(-bandRect.center.dx, -bandRect.center.dy);
    canvas.drawRect(
      bandRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.15),
            Colors.white.withValues(alpha: 0.03),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.42, 0.72, 1.0],
        ).createShader(bandRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassSheenPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius;
  }
}
