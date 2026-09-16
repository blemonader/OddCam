// ============================================================
// 颜色矩阵工具：亮度/对比度/饱和度/色调 全部用 4x5 颜色矩阵表达
// 来源：自己定义
//
// Flutter 的 ColorFilter.matrix 接收 20 个数字（4 行 x 5 列，行优先）
// 每行格式：[R系数, G系数, B系数, A系数, 偏移量]
// 颜色计算：新R = R*R系数 + G*G系数 + B*B系数 + A*A系数 + 偏移量
// 多个效果可以用「矩阵乘法」合并成一个矩阵，只需一层 ColorFiltered
// ============================================================

import 'dart:math' as math;

/// 两个 4x5 颜色矩阵相乘（效果叠加）
/// 数学原理：把 4x5 扩展成 5x5（补一行 [0,0,0,0,1]），做普通矩阵乘法，
/// 再取前 4 行。先应用 [a] 的效果，再应用 [b] 的效果时传 multiply(b, a)。
List<double> multiplyColorMatrices(List<double> a, List<double> b) {
  // 转成 5x5 二维数组方便计算
  // 来源：自己定义（局部函数）
  List<List<double>> to5(List<double> m) => [
    [m[0], m[1], m[2], m[3], m[4]],
    [m[5], m[6], m[7], m[8], m[9]],
    [m[10], m[11], m[12], m[13], m[14]],
    [m[15], m[16], m[17], m[18], m[19]],
    [0, 0, 0, 0, 1], // 补齐的齐次坐标行
  ];
  final ma = to5(a);
  final mb = to5(b);
  final out = List<double>.filled(20, 0);
  // 标准 5x5 矩阵乘法，只取前 4 行结果
  for (int r = 0; r < 4; r++) {
    for (int c = 0; c < 5; c++) {
      double sum = 0;
      for (int k = 0; k < 5; k++) {
        sum += ma[r][k] * mb[k][c];
      }
      out[r * 5 + c] = sum;
    }
  }
  return out;
}

/// 把所有调节参数合并成一个颜色矩阵（GPU 实时渲染，零依赖）
///
/// 参数说明：
///   [brightness] 亮度：-100 ~ 100（0 = 不变）
///   [contrast]   对比度：-100 ~ 100（0 = 不变）
///   [saturation] 饱和度：0 ~ 200（100 = 不变）
///   [hue]        色调：-180 ~ 180 度（0 = 不变）
List<double> buildColorMatrix({
  required double brightness,
  required double contrast,
  required double saturation,
  required double hue,
}) {
  // ---- 1. 亮度矩阵：三个颜色通道各加一个偏移量 ----
  // 滑条 -100~100 → 偏移 -0.5~0.5（颜色值域是 0~1）
  final b = brightness / 200;
  final brightnessM = <double>[
    1, 0, 0, 0, b, // R 行
    0, 1, 0, 0, b, // G 行
    0, 0, 1, 0, b, // B 行
    0, 0, 0, 1, 0, // A 行（透明度不动）
  ];

  // ---- 2. 对比度矩阵：以中灰 0.5 为中心拉伸 ----
  // 系数 f = 1 + 对比度，偏移 = 0.5 * (1 - f)，保证 0 对比度时矩阵是单位阵
  final f = 1.0 + contrast / 100;
  final off = 0.5 * (1.0 - f);
  final contrastM = <double>[
    f, 0, 0, 0, off,
    0, f, 0, 0, off,
    0, 0, f, 0, off,
    0, 0, 0, 1, 0,
  ];

  // ---- 3. 饱和度矩阵：按人眼感光权重（0.213/0.715/0.072）混灰 ----
  // s=1 时是单位阵；s=0 全灰（黑白）；s=2 艳丽
  final s = saturation / 100;
  const lr = 0.213, lg = 0.715, lb = 0.072; // 感光权重
  final saturationM = <double>[
    lr * (1 - s) + s, lg * (1 - s), lb * (1 - s), 0, 0,
    lr * (1 - s), lg * (1 - s) + s, lb * (1 - s), 0, 0,
    lr * (1 - s), lg * (1 - s), lb * (1 - s) + s, 0, 0,
    0, 0, 0, 1, 0,
  ];

  // ---- 4. 色调矩阵：标准色相旋转公式（围绕灰轴旋转） ----
  // 滑条 -180~180 度 → 弧度；0 度时 cos=1, sin=0，矩阵退化为单位阵
  final angle = hue * math.pi / 180.0;
  final cosA = math.cos(angle);
  final sinA = math.sin(angle);
  final hueM = <double>[
    0.213 + cosA * 0.787 - sinA * 0.213, 0.715 - cosA * 0.715 - sinA * 0.715,
    0.072 - cosA * 0.072 + sinA * 0.928, 0, 0,
    0.213 - cosA * 0.213 + sinA * 0.143, 0.715 + cosA * 0.285 + sinA * 0.140,
    0.072 - cosA * 0.072 - sinA * 0.283, 0, 0,
    0.213 - cosA * 0.213 - sinA * 0.787, 0.715 - cosA * 0.715 + sinA * 0.715,
    0.072 + cosA * 0.928 + sinA * 0.072, 0, 0,
    0, 0, 0, 1, 0,
  ];

  // ---- 5. 依次叠加：先亮度 → 对比度 → 饱和度 → 色调 ----
  var m = hueM;
  m = multiplyColorMatrices(m, saturationM);
  m = multiplyColorMatrices(m, contrastM);
  m = multiplyColorMatrices(m, brightnessM);
  return m;
}
