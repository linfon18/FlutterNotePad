import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'app_motion.dart';

/// 加载真实折射着色器（依赖 Impeller 的 ImageFilter.shader）
class LiquidGlassShader {
  static Future<FragmentProgram?>? _loading;

  static Future<FragmentProgram?> load() {
    if (!ImageFilter.isShaderFilterSupported) {
      return Future<FragmentProgram?>.value(null);
    }
    return _loading ??= _load();
  }

  static Future<FragmentProgram?> _load() async {
    try {
      return await FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    } catch (e) {
      debugPrint('液态玻璃着色器加载失败，将回退为模糊玻璃: $e');
      return null;
    }
  }
}

/// 液态玻璃材质面板（默认关闭；开启后使用背景模糊 + 半透明渐变 + 高光描边）
///
/// 真实折射（Impeller）：
/// - 通过 [ImageFilter.shader] + [BackdropFilter] 在 GPU 上实时采样背景并做圆角透镜折射
/// - 结合 SDF 边缘法线、色散采样与菲涅尔高光，模拟苹果液态玻璃的边缘弯曲与透光质感
/// - 不支持 shader 滤镜的 Skia/Web 后端自动回退为模糊 + 渐变玻璃
///
/// 视觉增强（通用）：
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
  FragmentShader? _fragmentShader;
  bool _shaderRequested = false;
  bool _shaderFailed = false;
  ImageFilter? _shaderFilter;
  double? _shaderFilterSigma;
  double? _shaderFilterRadius;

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
    _fragmentShader?.dispose();
    super.dispose();
  }

  void _ensureShader() {
    if (_fragmentShader != null || _shaderRequested) return;
    if (!widget.enabled || widget.liteMode) return;
    if (!ImageFilter.isShaderFilterSupported) return;
    _shaderRequested = true;
    unawaited(LiquidGlassShader.load().then((program) {
      if (!mounted || program == null) return;
      setState(() {
        _fragmentShader = program.fragmentShader();
      });
    }));
  }

  double _cornerRadiusPx() {
    final r = widget.borderRadius;
    final values = <double>[
      r.topLeft.x,
      r.topLeft.y,
      r.topRight.x,
      r.topRight.y,
      r.bottomLeft.x,
      r.bottomLeft.y,
      r.bottomRight.x,
      r.bottomRight.y,
    ];
    return values.reduce(math.max);
  }

  ImageFilter _shaderFilterFor(double sigma, double radiusNorm) {
    final shader = _fragmentShader!;
    if (_shaderFilter == null ||
        _shaderFilterSigma != sigma ||
        _shaderFilterRadius != radiusNorm) {
      // 索引 0/1 为引擎自动注入的 u_size，其后按声明顺序设置自定义 float
      shader.setFloat(2, radiusNorm);
      shader.setFloat(3, 1.0);
      shader.setFloat(4, 1.0);
      shader.setFloat(5, 1.0);
      _shaderFilterSigma = sigma;
      _shaderFilterRadius = radiusNorm;
      _shaderFilter = ImageFilter.compose(
        outer: ImageFilter.shader(shader, filterQuality: FilterQuality.low),
        inner: _filterFor(sigma),
      );
    }
    return _shaderFilter!;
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
      _ensureShader();
      final sigma = _effectiveSigma();
      if (_fragmentShader != null &&
          !_shaderFailed &&
          ImageFilter.isShaderFilterSupported) {
        glass = LayoutBuilder(
          builder: (context, constraints) {
            final panelWidth =
                constraints.hasBoundedWidth ? constraints.maxWidth : 480.0;
            final panelHeight =
                constraints.hasBoundedHeight ? constraints.maxHeight : 320.0;
            final minSide = math.min(panelWidth, panelHeight);
            final radiusNorm = minSide <= 0.0
                ? 0.05
                : (_cornerRadiusPx() / minSide).clamp(0.0, 0.5).toDouble();
            ImageFilter? refraction;
            try {
              refraction = _shaderFilterFor(sigma, radiusNorm);
            } catch (e) {
              debugPrint('液态玻璃折射滤镜创建失败，回退为模糊玻璃: $e');
              _shaderFailed = true;
            }
            final filter = refraction ?? _filterFor(sigma);
            return BackdropGroup.of(context) != null
                ? BackdropFilter.grouped(filter: filter, child: glassBody)
                : BackdropFilter(filter: filter, child: glassBody);
          },
        );
      } else {
        final filter = _filterFor(sigma);
        glass = BackdropGroup.of(context) != null
            ? BackdropFilter.grouped(filter: filter, child: glassBody)
            : BackdropFilter(filter: filter, child: glassBody);
      }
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
