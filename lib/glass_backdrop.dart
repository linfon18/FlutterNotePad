import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 液态玻璃背景快照控制器：
/// 在 Skia / Impeller 上通过自定义 FragmentShader 采样快照，实现跨平台真实折射
class GlassBackdropController extends ChangeNotifier {
  ui.Image? _image;
  Size _logicalSize = Size.zero;
  RenderRepaintBoundary? _backdropBox;

  ui.Image? get image => _image;
  Size get logicalSize => _logicalSize;
  RenderRepaintBoundary? get backdropBox => _backdropBox;

  void captureFromBoundary(
    RenderRepaintBoundary boundary, {
    double devicePixelRatio = 1.0,
    double blurSigma = 14,
  }) {
    if (!boundary.attached || !boundary.hasSize) return;
    final logicalSize = boundary.size;
    if (logicalSize.isEmpty) return;
    final ratio = devicePixelRatio.clamp(1.0, 1.75).toDouble();
    ui.Image? raw;
    try {
      raw = boundary.toImageSync(pixelRatio: ratio);
    } catch (e) {
      debugPrint('捕获液态玻璃背景失败: $e');
      return;
    }
    ui.Image blurred;
    try {
      blurred = _blurImage(raw, blurSigma * ratio);
    } catch (e) {
      debugPrint('模糊液态玻璃背景失败: $e');
      raw.dispose();
      return;
    }
    raw.dispose();
    final old = _image;
    _image = blurred;
    _logicalSize = logicalSize;
    _backdropBox = boundary;
    notifyListeners();
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old.dispose();
      });
    }
  }

  ui.Image _blurImage(ui.Image source, double sigma) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..filterQuality = FilterQuality.low
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.clamp,
      );
    canvas.drawImage(source, Offset.zero, paint);
    final picture = recorder.endRecording();
    final result = picture.toImageSync(source.width, source.height);
    picture.dispose();
    return result;
  }

  void clear() {
    final old = _image;
    if (old == null) return;
    _image = null;
    _logicalSize = Size.zero;
    _backdropBox = null;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.dispose();
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    _logicalSize = Size.zero;
    _backdropBox = null;
    super.dispose();
  }
}

/// 将背景快照控制器共享给子树中的 GlassPanel
class GlassBackdropScope extends InheritedNotifier<GlassBackdropController> {
  final GlassBackdropController controller;

  const GlassBackdropScope({
    super.key,
    required this.controller,
    required Widget child,
  }) : super(notifier: controller, child: child);

  static GlassBackdropController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<GlassBackdropScope>()
        ?.controller;
  }
}
