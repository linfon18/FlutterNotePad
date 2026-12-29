import 'package:flutter/material.dart';
import 'settings_service.dart';

/// 全局动画参数（线性德芙丝滑缓动）
class AppMotion {
  static const Duration instant = Duration(milliseconds: 70);
  static const Duration fast = Duration(milliseconds: 110);
  static const Duration normal = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 300);

  /// 德芙丝滑曲线：前段迅速响应，后段轻柔收尾
  static const Curve silk = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve easeOut = silk;
  static const Curve standard = silk;
  static const Curve easeIn = Cubic(0.55, 0.0, 1.0, 0.45);
}

/// 当前是否应减少动效（轻量模式或系统无障碍设置）
bool shouldReduceMotion(BuildContext context) {
  if (SettingsService().settings.liteMode) return true;
  return MediaQuery.maybeOf(context)?.disableAnimations ?? false;
}

/// 解析实际动画时长；减少动效时返回 0
Duration motionDuration(BuildContext context, Duration base) {
  return shouldReduceMotion(context) ? Duration.zero : base;
}

/// 统一的丝滑弹窗过渡：淡入 + 轻微缩放
Future<T?> showSmoothDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  final reduceMotion = shouldReduceMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.55),
    transitionDuration: reduceMotion ? Duration.zero : AppMotion.normal,
    pageBuilder: (context, animation, secondaryAnimation) {
      return SafeArea(
        child: Builder(builder: builder),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.silk,
        reverseCurve: AppMotion.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 通用悬停微缩放容器（低成本、纯隐式动画）
class HoverScale extends StatefulWidget {
  final Widget child;
  final double scale;
  final Duration duration;
  final Curve curve;
  final bool enabled;

  const HoverScale({
    super.key,
    required this.child,
    this.scale = 1.06,
    this.duration = AppMotion.fast,
    this.curve = AppMotion.silk,
    this.enabled = true,
  });

  @override
  State<HoverScale> createState() => _HoverScaleState();
}

class _HoverScaleState extends State<HoverScale> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || shouldReduceMotion(context)) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: widget.child,
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedScale(
        scale: _hovered ? widget.scale : 1.0,
        duration: motionDuration(context, widget.duration),
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}
