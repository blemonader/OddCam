import '../adjustments/distortion.dart';
import 'dart:ui' show FragmentProgram, ImageFilter;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/aspect_ratio_mode.dart';
import '../models/odd_effect.dart';
import '../adjustments/color_matrix.dart';

class CameraPreviewArea extends StatefulWidget {
  final CameraController controller;
  final AspectRatioMode aspectMode;

  // 调节参数（实时应用到预览）
  final double brightness;
  final double contrast;
  final double saturation;
  final double hue;
  final double blur;

  // 当前选中的滤镜矩阵（null = 不使用矩阵滤镜）
  final List<double>? filterMatrix;

  // 滤镜的混合模式（用于反色等非矩阵滤镜）
  final Color? filterBlendColor;
  final BlendMode? filterBlendMode;

  // ---------- 卷积参数（浮雕 / 边缘检测）----------
  /// 卷积核大小（0 = 无效果，>0 = 启用卷积着色器）
  final double convKernelSize;

  /// 卷积强度（0 ~ 100，着色器内部换算为 0~1）
  final double convIntensity;

  final OddEffect effect;
  final double threshold;
  final GlobalKey frameKey;
  final Dials dials;
  final FragmentProgram? distortion;
  final FragmentProgram? program;

  const CameraPreviewArea({
    super.key,
    required this.controller,
    required this.aspectMode,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.hue,
    required this.blur,
    this.filterMatrix,
    this.filterBlendColor,
    this.filterBlendMode,
    this.convKernelSize = 0,
    this.convIntensity = 100,
    required this.effect,
    required this.threshold,
    required this.frameKey,
    required this.program,
    required this.distortion,
    required this.dials,
  });

  // 来源：重写 StatefulWidget.createState（Flutter SDK Widget 基类）
  @override
  State<CameraPreviewArea> createState() => _CameraPreviewAreaState();
}

class _CameraPreviewAreaState extends State<CameraPreviewArea> {
  @override
  Widget build(BuildContext context) {
    final sensor = widget.controller.value.previewSize!;
    Widget preview = _applyLiveEffects(CameraPreview(widget.controller));
    preview = ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: sensor.height,
          height: sensor.width,
          child: preview,
        ),
      ),
    );
    // Keep the Texture and its ancestors mounted across zero crossings.
    // The shader receives a neutral set of uniforms when nothing is dialled in.
    if (widget.distortion != null) {
      final shader = widget.distortion!.fragmentShader();
      for (final dial in Dial.values) {
        shader.setFloat(2 + dial.index, (widget.dials[dial] ?? 0) / 100);
      }
      preview = ImageFiltered(
        imageFilter: ImageFilter.shader(shader),
        child: preview,
      );
    }
    if (widget.program != null) {
      // Impeller supplies the first two floats (texture size).
      final shader = widget.program!.fragmentShader()
        ..setFloat(2, widget.convKernelSize)
        ..setFloat(3, widget.convIntensity / 100)
        ..setFloat(4, widget.effect.index.toDouble())
        ..setFloat(5, widget.threshold / 100);
      preview = ImageFiltered(
        enabled: widget.effect != OddEffect.off,
        imageFilter: ImageFilter.shader(shader),
        child: preview,
      );
    }
    final frame = ClipRect(key: widget.frameKey, child: preview);
    if (widget.aspectMode == AspectRatioMode.full) return frame;
    return Center(
      child: AspectRatio(
        aspectRatio: 1 / widget.aspectMode.value,
        child: frame,
      ),
    );
  }

  ColorFilter _matrix(List<double> values) {
    final bytes = List<double>.of(values);
    for (int i = 4; i < 20; i += 5) {
      bytes[i] *= 255;
    }
    return ColorFilter.matrix(bytes);
  }

  Widget _applyLiveEffects(Widget child) {
    // 模糊层：ImageFilter.blur 是 GPU 高斯模糊（sigma 越大越模糊）
    Widget result = child;
    {
      final sigma = widget.blur / 10;
      result = ImageFiltered(
        enabled: widget.blur > 0,
        imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: result,
      );
    }

    // ---- 颜色矩阵层 ----
    // 1. 先构建参数矩阵（亮度/对比度/饱和度/色调）
    final paramMatrix = buildColorMatrix(
      brightness: widget.brightness,
      contrast: widget.contrast,
      saturation: widget.saturation,
      hue: widget.hue,
    );

    if (widget.filterMatrix != null) {
      // ---- 矩阵滤镜：把滤镜矩阵与参数矩阵合并成一个矩阵 ----
      // multiplyColorMatrices(a, b) = 先应用 b，再应用 a
      // 想让滤镜效果在参数之后叠加，所以传 multiply(filterMatrix, paramMatrix)
      final combined = multiplyColorMatrices(widget.filterMatrix!, paramMatrix);
      result = ColorFiltered(colorFilter: _matrix(combined), child: result);
    } else if (widget.filterBlendColor != null &&
        widget.filterBlendMode != null) {
      // ---- 混合模式滤镜（反色等）----
      // 先应用参数矩阵，再在外层用 ColorFilter.mode 实现反色/混合
      result = ColorFiltered(colorFilter: _matrix(paramMatrix), child: result);
      result = ColorFiltered(
        colorFilter: ColorFilter.mode(
          widget.filterBlendColor!,
          widget.filterBlendMode!,
        ),
        child: result,
      );
    } else {
      // ---- 无滤镜：只应用参数矩阵 ----
      result = ColorFiltered(colorFilter: _matrix(paramMatrix), child: result);
    }

    return result;
  }
}
