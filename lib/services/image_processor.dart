import '../adjustments/distortion.dart';
import '../models/odd_effect.dart';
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
  final Dials dials;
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
  final OddEffect effect;
  final double threshold;
  final double? aspect;

  const ProcessConfig({
    this.dials = const {},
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
    required this.effect,
    required this.threshold,
    this.aspect,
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

    img = bakeOrientation(img);
    final aspect = c.aspect;
    if (aspect != null) {
      final width = math.min(img.width, (img.height * aspect).round());
      final height = math.min(img.height, (img.width / aspect).round());
      img = copyCrop(
        img,
        x: (img.width - width) ~/ 2,
        y: (img.height - height) ~/ 2,
        width: width,
        height: height,
      );
    }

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
      _applyColorMatrix(img, paramMatrix);
      _applyInverse(img);
    } else if (!_isIdentityMatrix(paramMatrix)) {
      // 无滤镜但有参数：应用参数矩阵
      _applyColorMatrix(img, paramMatrix);
    }

    img = distort(img, c.dials);
    applyEffect(img, c);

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

  // Apply the same normalized sampling map as convolution.frag. Keep the
  // source immutable to avoid feeding transformed pixels into later samples.
  static void _remap(Image image, OddEffect effect, double strength) {
    final original = Image.from(image);
    final w = image.width, h = image.height;
    final side = math.min(w, h);
    for (final pixel in image) {
      final u = (pixel.x + .5) / w, v = (pixel.y + .5) / h;
      final x = (u - .5) * w / side, y = (v - .5) * h / side;
      final r = math.sqrt(x * x + y * y);
      double sx = u, sy = v;
      switch (effect) {
        case OddEffect.kaleido:
          const wedge = math.pi / 3;
          final angle = ((math.atan2(y, x) + wedge / 2) % wedge - wedge / 2)
              .abs();
          final folded = .48 - (r % .96 - .48).abs();
          sx = .5 + folded * math.cos(angle) * side / w;
          sy = .5 + folded * math.sin(angle) * side / h;
        case OddEffect.bubble:
          final scale = .28 + .72 * (r * 2).clamp(0, 1);
          sx = .5 + (u - .5) * scale;
          sy = .5 + (v - .5) * scale;
        case OddEffect.tiles:
          sx = 1 - ((u * 3) % 2 - 1).abs();
          sy = 1 - ((v * 3) % 2 - 1).abs();
        case OddEffect.blinds:
          sx = u + (.5 - (u * 14) % 1) * .115;
          sy = v + math.sin((u * 14).floor() * 5) * .075;
        case OddEffect.rings:
          final scale = 1 + .13 * math.sin(r * 83);
          sx = .5 + (u - .5) * scale;
          sy = .5 + (v - .5) * scale;
        case OddEffect.slit:
          sx = u + .12 * math.sin((v * 20).floor() * 2.3);
          sy = v + (.5 - (v * 20) % 1) * .045;
        default:
          throw StateError('Missing spatial mapping');
      }
      final sample = original.getPixel(
        (sx * w).floor().clamp(0, w - 1),
        (sy * h).floor().clamp(0, h - 1),
      );
      int blend(num a, num b) => (a + (b - a) * strength).round();
      pixel.setRgb(
        blend(pixel.r, sample.r),
        blend(pixel.g, sample.g),
        blend(pixel.b, sample.b),
      );
    }
  }

  @visibleForTesting
  static void applyEffect(Image img, ProcessConfig config) {
    final effect = config.effect;
    final intensity = config.convIntensity / 100;
    if (effect == OddEffect.off || intensity == 0) return;
    if (effect.remap) {
      _remap(img, effect, intensity);
      return;
    }
    if (!effect.spatial) {
      for (final p in img) {
        final y = (299 * p.r + 587 * p.g + 114 * p.b) / 255000;
        int channel(num original, int peak) {
          final double value;
          switch (effect) {
            case OddEffect.matrix:
              final pitch = math.min(img.width, img.height) / 90;
              final x = ((p.x + .5) / pitch) % 1;
              final yy = ((p.y + .5) / pitch) % 1;
              value = yy < .86 && (x * 3).floor() == 3 - peak
                  ? original / 255
                  : 0;
            case OddEffect.woodcut:
              final stripe =
                  ((p.x + p.y + 1) * 72 / math.min(img.width, img.height)) % 1;
              value = stripe < y ? 1 : 0;
            case OddEffect.dots:
              final period = math.min(img.width, img.height) / 68;
              final dx = ((p.x + .5) / period) % 1 - .5;
              final dy = ((p.y + .5) / period) % 1 - .5;
              value = dx * dx + dy * dy < y * .42 ? 1 : 0;
            case OddEffect.contour:
              value = (y * 10 - (y * 10).round()).abs() < .105 ? 1 : 0;
            case OddEffect.prism:
              value =
                  .5 + .5 * math.cos(2 * math.pi * (y * 2 + (3 - peak) / 3));
            case OddEffect.binary:
              value = y >= config.threshold / 100 ? 1 : 0;
            default:
              value = (1.5 - (4 * y - peak).abs()).clamp(0.0, 1.0);
          }
          return _clamp(original * (1 - intensity) + 255 * value * intensity);
        }

        p
          ..r = channel(p.r, 3)
          ..g = channel(p.g, 2)
          ..b = channel(p.b, 1);
      }
      return;
    }
    final radius = config.convKernelSize.round();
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
          final tl = sample(x - radius, y - radius, ch).toDouble();
          final t = sample(x, y - radius, ch).toDouble();
          final tr = sample(x + radius, y - radius, ch).toDouble();
          final l = sample(x - radius, y, ch).toDouble();
          final r = sample(x + radius, y, ch).toDouble();
          final bl = sample(x - radius, y + radius, ch).toDouble();
          final b = sample(x, y + radius, ch).toDouble();
          final br = sample(x + radius, y + radius, ch).toDouble();

          double result;
          if (effect == OddEffect.emboss) {
            // 浮雕核
            result = -tl - t - l + r + b + br;
            result = result * 0.5 + 127.5; // 偏移到中灰（0~255 域）
          } else {
            // Sobel 边缘检测
            final gx = -tl - 2 * l - bl + tr + 2 * r + br;
            final gy = -tl - 2 * t - tr + bl + 2 * b + br;
            result = math.sqrt(gx * gx + gy * gy);
          }

          final blended =
              c * (1.0 - intensity) + result.clamp(0.0, 255.0) * intensity;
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
