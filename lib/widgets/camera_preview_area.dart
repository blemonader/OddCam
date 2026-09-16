// ============================================================
// 相机预览区组件：包含画幅切换的预览画面 + 实时效果（颜色矩阵+模糊+卷积）
// 来源：自己定义
// ============================================================

import 'dart:ui' show FragmentProgram, FragmentShader, ImageFilter;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/aspect_ratio_mode.dart';
import '../adjustments/color_matrix.dart';

/// 相机预览区
///
/// 根据当前画幅模式渲染相机预览画面，并应用实时效果（亮度/对比度/
/// 饱和度/色调/模糊/滤镜/卷积）。非全屏画幅下画面完整显示、不裁剪。
///
/// 卷积效果（浮雕/边缘检测）通过自定义 GLSL 片段着色器实现，
/// 使用 BackdropFilter + ImageFilter.shader 对已渲染的相机画面做卷积。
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

  /// 卷积类型（0 = 浮雕 Emboss，1 = Sobel 边缘检测）
  final double convType;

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
    this.convType = 0,
  });

  // 来源：重写 StatefulWidget.createState（Flutter SDK Widget 基类）
  @override
  State<CameraPreviewArea> createState() => _CameraPreviewAreaState();
}

class _CameraPreviewAreaState extends State<CameraPreviewArea> {
  // 已加载的片段着色器程序（异步加载，加载完成前 _program 为 null）
  FragmentProgram? _program;

  // 来源：重写 State.initState（Flutter SDK State 基类）
  @override
  void initState() {
    super.initState();
    _loadShaderProgram(); // 异步加载卷积着色器
  }

  // 来源：自己定义
  // 加载 GLSL 片段着色器程序（从 pubspec.yaml 注册的资产中读取）
  Future<void> _loadShaderProgram() async {
    try {
      // FragmentProgram.fromAsset 会编译 .frag 文件为 GPU 可执行的着色器
      // 注意：路径需与 pubspec.yaml 中 flutter.shaders 注册的完全一致（含 lib/ 前缀）
      final program = await FragmentProgram.fromAsset(
        'lib/shaders/convolution.frag',
      );
      if (mounted) {
        setState(() => _program = program);
      }
    } catch (e) {
      debugPrint('加载卷积着色器失败: $e');
    }
  }

  // 来源：重写 State.build（Flutter SDK State 基类）
  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [_buildCameraPreview()]);
  }

  /// 构建相机预览画面（含画幅适配和实时效果）
  Widget _buildCameraPreview() {
    // 全屏模式：直接铺满
    if (widget.aspectMode == AspectRatioMode.full) {
      // 用 LayoutBuilder 获取预览区尺寸，供卷积着色器设置 size uniform
      return Positioned.fill(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return _applyConvolution(
              _applyLiveEffects(CameraPreview(widget.controller)),
              size,
            );
          },
        ),
      );
    }

    // 特定比例模式：完全手动计算尺寸，给 CameraPreview 明确的 width/height
    // ---------------------------------------------------------------
    // 关键：
    // 1. CameraController.value.aspectRatio 返回相机传感器「横向」比例（如1.78）。
    //    竖屏下 CameraPreview 内部自动旋转画面，实际显示是竖向（1/1.78≈0.56）。
    //    必须根据屏幕方向取倒数，否则会把竖向画面塞进横向框 → 压扁。
    // 2. 画幅比例也要根据屏幕方向取倒数（竖屏 16:9 = 9:16，4:3 = 3:4）。
    // 3. 用 cover 模式（填满画幅框，裁剪超出部分），这样切换画幅能看到
    //    不同比例的画面（标准相机 app 行为）。
    // ---------------------------------------------------------------
    final cameraSensorAspect = widget.controller.value.aspectRatio;

    return Positioned.fill(
      child: Container(
        color: Colors.black, // 黑色背景 = 留黑边的底色
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 取景区（外层 Stack 区域）的实际宽高
            final areaW = constraints.maxWidth;
            final areaH = constraints.maxHeight;

            // 判断屏幕方向：areaW < areaH = 竖屏
            final isPortrait = areaW < areaH;
            // 竖屏下相机实际显示比例 = 传感器比例取倒数（横向变竖向）
            final cameraDisplayAspect = isPortrait
                ? 1.0 / cameraSensorAspect
                : cameraSensorAspect;
            // 画幅比例也要根据屏幕方向取倒数（竖屏 16:9 = 9:16）
            final targetAspectRatio = isPortrait
                ? 1.0 / widget.aspectMode.value
                : widget.aspectMode.value;

            // ---- 第 1 步：计算目标画幅框尺寸（在取景区内居中 contain） ----
            double boxW, boxH;
            if (areaW / areaH > targetAspectRatio) {
              boxH = areaH;
              boxW = boxH * targetAspectRatio;
            } else {
              boxW = areaW;
              boxH = boxW / targetAspectRatio;
            }

            // ---- 第 2 步：在目标画幅框内，相机画面 cover 填满（裁剪超出） ----
            double previewW, previewH;
            if (boxW / boxH > cameraDisplayAspect) {
              previewW = boxW;
              previewH = previewW / cameraDisplayAspect;
            } else {
              previewH = boxH;
              previewW = previewH * cameraDisplayAspect;
            }

            // ---- 第 3 步：计算画幅框位置（取景区内居中） ----
            final boxLeft = (areaW - boxW) / 2;
            final boxTop = (areaH - boxH) / 2;

            // 相机预览的实际渲染尺寸（cover 后的尺寸），卷积着色器需要它
            final previewSize = Size(previewW, previewH);

            return Stack(
              children: [
                Positioned(
                  left: boxLeft,
                  top: boxTop,
                  width: boxW,
                  height: boxH,
                  child: ClipRect(
                    child: OverflowBox(
                      minWidth: previewW,
                      maxWidth: previewW,
                      minHeight: previewH,
                      maxHeight: previewH,
                      alignment: Alignment.center,
                      child: _applyConvolution(
                        _applyLiveEffects(CameraPreview(widget.controller)),
                        previewSize,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 把实时效果层（颜色矩阵 + 模糊）包裹在预览画面外
  /// 叠加顺序（从内到外）：相机画面 → 模糊 → 参数矩阵 → 滤镜
  ///
  /// 滤镜分两种：
  ///   1. 矩阵滤镜（filterMatrix）：与参数矩阵合并成一个 ColorFilter.matrix
  ///   2. 混合模式滤镜（filterBlendColor/filterBlendMode，如反色）：
  ///      先应用参数矩阵，再在外层套 ColorFilter.mode
  Widget _applyLiveEffects(Widget child) {
    // 模糊层：ImageFilter.blur 是 GPU 高斯模糊（sigma 越大越模糊）
    Widget result = child;
    if (widget.blur > 0) {
      final sigma = widget.blur / 10;
      result = ImageFiltered(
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
      result = ColorFiltered(
        colorFilter: ColorFilter.matrix(combined),
        child: result,
      );
    } else if (widget.filterBlendColor != null &&
        widget.filterBlendMode != null) {
      // ---- 混合模式滤镜（反色等）----
      // 先应用参数矩阵，再在外层用 ColorFilter.mode 实现反色/混合
      result = ColorFiltered(
        colorFilter: ColorFilter.matrix(paramMatrix),
        child: result,
      );
      result = ColorFiltered(
        colorFilter: ColorFilter.mode(
          widget.filterBlendColor!,
          widget.filterBlendMode!,
        ),
        child: result,
      );
    } else {
      // ---- 无滤镜：只应用参数矩阵 ----
      result = ColorFiltered(
        colorFilter: ColorFilter.matrix(paramMatrix),
        child: result,
      );
    }

    return result;
  }

  /// 应用卷积效果（浮雕 / 边缘检测）
  ///
  /// 使用 ImageFiltered + ImageFilter.shader，直接对相机预览画面做卷积。
  /// 注意：不能用 BackdropFilter，因为 CameraPreview 是 Android 平台视图
  /// （独立 Surface），BackdropFilter 无法捕获它作为背景。
  /// 当 [convKernelSize] <= 0 或着色器未加载完成时，直接返回原图（无效果）。
  ///
  /// [previewSize] 是相机预览画面的像素尺寸，用于着色器计算纹素大小。
  Widget _applyConvolution(Widget child, Size previewSize) {
    // 卷积核大小为 0 → 不应用卷积
    if (widget.convKernelSize <= 0) return child;
    // 着色器程序尚未加载完成 → 不应用卷积
    if (_program == null) return child;

    // 创建一个新的 FragmentShader 实例，并设置 uniforms
    //
    // uniforms 索引规则：
    //   sampler2D 类型的 uniform（child）不占用 setFloat 索引
    //   其余 float/vec2 按声明顺序从 0 开始连续编号
    //
    //   索引 0 → size.x（画布宽度）
    //   索引 1 → size.y（画布高度）
    //   索引 2 → uKernel（卷积核大小）
    //   索引 3 → uIntensity（强度，0~1）
    //   索引 4 → uType（类型：0=浮雕 1=边缘检测）
    final FragmentShader shader = _program!.fragmentShader();
    shader.setFloat(0, previewSize.width);
    shader.setFloat(1, previewSize.height);
    shader.setFloat(2, widget.convKernelSize);
    shader.setFloat(3, widget.convIntensity / 100.0);
    shader.setFloat(4, widget.convType);

    // ImageFiltered 直接对 child（相机预览）应用 ImageFilter.shader。
    // 卷积结果与原图的混合由着色器内部 mix(c, result, uIntensity) 控制。
    return ImageFiltered(imageFilter: ImageFilter.shader(shader), child: child);
  }
}
