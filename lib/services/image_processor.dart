// ============================================================
// 图片 CPU 后处理器
// 来源：自己定义
//
// 用途：拍下原始高分辨率 JPG 后，在 CPU 上重新应用与预览完全一致的
// 滤镜链（模糊 → 颜色矩阵/反色 → 卷积），输出带效果的高分辨率 JPG。
//
// 算法对齐基准：
//   - 颜色矩阵 → lib/adjustments/color_matrix.dart（buildColorMatrix + multiplyColorMatrices）
//   - 卷积核   → lib/shaders/convolution.frag（浮雕/Sobel 定义）
//   - 反色     → 预览端 ColorFilter.mode(Colors.white, BlendMode.difference)
//
// 流水线顺序与预览一致（lib/widgets/camera_preview_area.dart
// 的 _applyLiveEffects + _applyConvolution 嵌套语义）：
//   blur → 颜色矩阵（或反色）→ 卷积
// ============================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart';

import '../adjustments/color_matrix.dart';

/// 处理配置（全原始类型，可在 isolate 间传递）
///
/// 设计说明：不使用 Flutter 的 Color/BlendMode 类，因为 isolate
/// 不能直接访问 Flutter 绑定。当前只支持反色一种混合模式
/// （BlendMode.difference + Colors.white），用 [isInverse] 标志简化。
class ProcessConfig {
  final String srcPath; // 原始 JPG 文件路径

  // ---- 参数滑条（与预览端 State 字段一一对应）----
  final double brightness; // -100 ~ 100（0 = 不变）
  final double contrast; // -100 ~ 100（0 = 不变）
  final double saturation; // 0 ~ 200（100 = 不变）
  final double hue; // -180 ~ 180 度（0 = 不变）
  final double blur; // 0 ~ 100（0 = 不变）

  // ---- 滤镜 ----
  final List<double>? filterMatrix; // 4x5 矩阵（null = 用反色或不应用滤镜矩阵）
  final bool isInverse; // 是否反色（对应 BlendMode.difference + white）

  // ---- 卷积参数 ----
  final double convKernelSize; // 0 = 无卷积
  final double convIntensity; // 0 ~ 100
  final double convType; // 0 = 浮雕，1 = Sobel 边缘检测

  const ProcessConfig({
    required this.srcPath,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.hue,
    required this.blur,
    required this.filterMatrix,
    required this.isInverse,
    required this.convKernelSize,
    required this.convIntensity,
    required this.convType,
  });
}

/// 图片 CPU 处理器（静态方法，所有处理在 isolate 中执行）
class ImageProcessor {
  /// 入口：在后台 isolate 中处理图片，返回处理后的 JPG 字节
  ///
  /// 使用 [compute] 自动在 isolate 中执行 [_run]，避免大图处理卡 UI
  static Future<Uint8List> process(ProcessConfig config) {
    return compute(_run, config);
  }

  /// 实际处理函数（在 isolate 中执行）
  /// 来源：自己定义
  static Uint8List _run(ProcessConfig c) {
    // ---- 1. 解码原始 JPG ----
    final bytes = File(c.srcPath).readAsBytesSync();
    Image? img = decodeImage(bytes);
    if (img == null) {
      throw StateError('图片解码失败: ${c.srcPath}');
    }

    // decodeImage 返回的 JPG 已是 RGBA 8-bit 格式，无需转换

    // ---- 2. 模糊 ----
    // 与 GPU 端一致：blur 滑条 0~100 → sigma=blur/10
    // image 包的 [gaussianBlur] 函数原地修改 Image，radius ≈ sigma
    if (c.blur > 0) {
      final radius = (c.blur / 10).round();
      if (radius > 0) {
        img = gaussianBlur(img, radius: radius);
      }
    }

    // ---- 3. 颜色矩阵或反色 ----
    // 优先级：矩阵滤镜 > 反色滤镜 > 仅参数矩阵 > 无
    final paramMatrix = buildColorMatrix(
      brightness: c.brightness,
      contrast: c.contrast,
      saturation: c.saturation,
      hue: c.hue,
    );

    if (c.filterMatrix != null) {
      // 矩阵滤镜：与参数矩阵合并（与 GPU 端 multiplyColorMatrices 语义一致）
      final combined = multiplyColorMatrices(c.filterMatrix!, paramMatrix);
      _applyColorMatrix(img, combined);
    } else if (c.isInverse) {
      // 反色滤镜：对应预览端 ColorFilter.mode(white, BlendMode.difference)
      // 公式：result = |pixel - white| = |pixel - 255| = 255 - pixel
      _applyInverse(img);
    } else if (!_isIdentityMatrix(paramMatrix)) {
      // 无滤镜但有参数：应用参数矩阵
      _applyColorMatrix(img, paramMatrix);
    }

    // ---- 4. 卷积（浮雕 / Sobel 边缘检测）----
    if (c.convKernelSize > 0) {
      _applyConvolution(
        img,
        type: c.convType.round(),
        intensity: c.convIntensity / 100.0,
      );
    }

    // ---- 5. 编码为 JPG 返回 ----
    return encodeJpg(img, quality: 95);
  }

  // ============================================================
  // 以下为局部处理函数
  // ============================================================

  /// 应用 4x5 颜色矩阵（与 GPU 的 ColorFilter.matrix 语义一致）
  ///
  /// 矩阵格式（行优先）：
  ///   [R系数, G系数, B系数, A系数, 偏移量]
  ///
  /// 计算公式（颜色值域 0~255）：
  ///   R' = clamp(R*m[0] + G*m[1] + B*m[2] + A*m[3] + m[4]*255, 0, 255)
  ///   G' = clamp(R*m[5] + G*m[6] + B*m[7] + A*m[8] + m[9]*255, 0, 255)
  ///   B' = clamp(R*m[10] + G*m[11] + B*m[12] + A*m[13] + m[14]*255, 0, 255)
  ///   A' = A（保持 alpha 通道不变）
  ///
  /// 偏移量乘 255 是因为矩阵用 0~1 归一化值，而 image 包像素是 0~255 字节
  static void _applyColorMatrix(Image img, List<double> m) {
    final w = img.width;
    final h = img.height;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final p = img.getPixel(x, y);
        final r = p.r.toDouble();
        final g = p.g.toDouble();
        final b = p.b.toDouble();
        final a = p.a.toDouble();

        final newR = _clamp(
          r * m[0] + g * m[1] + b * m[2] + a * m[3] + m[4] * 255,
        );
        final newG = _clamp(
          r * m[5] + g * m[6] + b * m[7] + a * m[8] + m[9] * 255,
        );
        final newB = _clamp(
          r * m[10] + g * m[11] + b * m[12] + a * m[13] + m[14] * 255,
        );

        // 直接修改像素引用（image 4.x Pixel 是可变引用）
        p
          ..r = newR
          ..g = newG
          ..b = newB;
        // alpha 不变
      }
    }
  }

  /// 反色：R/G/B 三通道各做 255 - 值
  /// 对应预览端 ColorFilter.mode(Colors.white, BlendMode.difference)
  /// 公式：|pixel - white| = |pixel - 255| = 255 - pixel
  static void _applyInverse(Image img) {
    final w = img.width;
    final h = img.height;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final p = img.getPixel(x, y);
        p
          ..r = 255 - p.r
          ..g = 255 - p.g
          ..b = 255 - p.b;
      }
    }
  }

  /// 3x3 卷积（浮雕 / Sobel 边缘检测）
  ///
  /// 算法对齐 lib/shaders/convolution.frag：
  ///   - 边界处理：clamp 坐标（与 GLSL texture 默认 clamp 一致）
  ///   - 浮雕核(type=0)：[-1,-1,0; -1,1,1; 0,1,1]
  ///     result = -tl - t - l + c + r + b + br
  ///     输出 = result * 0.5 + 0.5（偏移到中灰）
  ///   - Sobel(type=1)：水平梯度 Gx + 垂直梯度 Gy
  ///     Gx = -tl - 2l - bl + tr + 2r + br
  ///     Gy = -tl - 2t - tr + bl + 2b + br
  ///     result = sqrt(Gx² + Gy²)
  ///   - 强度混合：final = c * (1 - k) + result * k
  ///
  /// RGBA 四通道独立运算，与 GLSL vec4 语义一致
  static void _applyConvolution(
    Image img, {
    required int type,
    required double intensity,
  }) {
    final w = img.width;
    final h = img.height;

    // 用可变 Pixel 数组缓存原图（避免读到已修改的值）
    // image 4.x 用 PixelIterator 遍历最方便，但直接 getPixel 也可
    // 复制原始 RGBA 到独立缓冲，确保采样的是未修改数据
    final orig = Uint8List(w * h * 4);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final p = img.getPixel(x, y);
        final idx = (y * w + x) * 4;
        orig[idx] = p.r.toInt();
        orig[idx + 1] = p.g.toInt();
        orig[idx + 2] = p.b.toInt();
        orig[idx + 3] = p.a.toInt();
      }
    }

    // 局部函数：从缓存读取像素（边界 clamp）
    // 来源：自己定义（局部函数）
    int sample(int x, int y, int channel) {
      if (x < 0) {
        x = 0;
      } else if (x >= w) {
        x = w - 1;
      }
      if (y < 0) {
        y = 0;
      } else if (y >= h) {
        y = h - 1;
      }
      return orig[(y * w + x) * 4 + channel];
    }

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        // 采样 3x3 邻域（每个通道独立）
        // 命名：tl=top-left, t=top, tr=top-right, l=left, c=center,
        //       r=right, bl=bottom-left, b=bottom, br=bottom-right
        for (int ch = 0; ch < 3; ch++) {
          final c = sample(x, y, ch).toDouble();
          final tl = sample(x - 1, y - 1, ch).toDouble();
          final t = sample(x, y - 1, ch).toDouble();
          final tr = sample(x + 1, y - 1, ch).toDouble();
          final l = sample(x - 1, y, ch).toDouble();
          final r = sample(x + 1, y, ch).toDouble();
          final bl = sample(x - 1, y + 1, ch).toDouble();
          final b = sample(x, y + 1, ch).toDouble();
          final br = sample(x + 1, y + 1, ch).toDouble();

          double result;
          if (type == 0) {
            // 浮雕核
            result = -tl - t - l + c + r + b + br;
            result = result * 0.5 + 128.0; // 偏移到中灰（0~255 域）
          } else {
            // Sobel 边缘检测
            final gx = -tl - 2 * l - bl + tr + 2 * r + br;
            final gy = -tl - 2 * t - tr + bl + 2 * b + br;
            result = math.sqrt(gx * gx + gy * gy);
          }

          final blended = c * (1.0 - intensity) + result * intensity;
          final p = img.getPixel(x, y);
          if (ch == 0) {
            p.r = _clamp(blended);
          } else if (ch == 1) {
            p.g = _clamp(blended);
          } else {
            p.b = _clamp(blended);
          }
        }
      }
    }
  }

  /// 把数值 clamp 到 0~255 范围（图像字节域）
  static int _clamp(double v) {
    if (v < 0) return 0;
    if (v > 255) return 255;
    return v.round();
  }

  /// 判断矩阵是否为单位阵（避免无意义的逐像素运算）
  static bool _isIdentityMatrix(List<double> m) {
    // 单位 4x5 矩阵：[1,0,0,0,0, 0,1,0,0,0, 0,0,1,0,0, 0,0,0,1,0]
    const eps = 1e-6;
    final expected = [
      1,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
    for (int i = 0; i < 20; i++) {
      if ((m[i] - expected[i]).abs() > eps) return false;
    }
    return true;
  }
}
