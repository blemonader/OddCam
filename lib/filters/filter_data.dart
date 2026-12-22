// ============================================================
// 滤镜数据模型 + 预设滤镜列表（含 4x5 颜色矩阵）
// 来源：自己定义
//
// 每个滤镜用一个 4x5 颜色矩阵（List<double>，长度 20）表达效果。
// 矩阵格式（行优先）：
//   [R系数, G系数, B系数, A系数, R偏移量]  ← Red 行
//   [G系数, G系数, B系数, A系数, G偏移量]  ← Green 行
//   [B系数, G系数, B系数, A系数, B偏移量]  ← Blue 行
//   [A系数, G系数, B系数, A系数, A偏移量]  ← Alpha 行（透明度，一般不动）
//
// 计算公式：新R = R*R系数 + G*G系数 + B*B系数 + A*A系数 + R偏移量
// 颜色值域 0~1，偏移量正值=提亮，负值=压暗。
// ============================================================

import 'package:flutter/material.dart';
import '../adjustments/distortion.dart';

/// 单个滤镜的数据模型
class FilterItem {
  /// 滤镜名（显示用）
  final Dials dials;
  final String name;

  /// 说明文字（显示用）
  final String desc;

  /// 用于占位色块渐变的颜色（UI 装饰，不影响实际效果）
  final List<Color> colors;

  /// 4x5 颜色矩阵（20 个数字），应用到画面上产生滤镜效果
  /// null = 不使用矩阵方式
  final List<double>? matrix;

  /// 颜色混合模式滤镜（用于反色等矩阵无法表达或 GPU 不兼容的效果）
  /// 当 [matrix] 为 null 且 [blendColor] 不为 null 时使用 ColorFilter.mode
  final Color? blendColor;
  final BlendMode? blendMode;

  const FilterItem({
    this.dials = const {},
    required this.name,
    required this.desc,
    required this.colors,
    this.matrix,
    this.blendColor,
    this.blendMode,
  });
}

// ============================================================
// 预设滤镜列表
// 来源：自己定义（颜色矩阵基于经典图像处理公式）
// ============================================================

/// 单位矩阵（原片 = 无效果）
const List<double> _identityMatrix = [
  1, 0, 0, 0, 0, //
  0, 1, 0, 0, 0, //
  0, 0, 1, 0, 0, //
  0, 0, 0, 1, 0, //
];

// Map a luminance interval onto two ink colors, retaining some original
// chroma for palettes that are meant to work with RGB separation.
FilterItem _ink(
  String name,
  String desc,
  int low,
  int high,
  Dials dials, {
  double chroma = 0,
}) {
  final matrix = <double>[];
  for (final shift in [16, 8, 0]) {
    final a = ((low >> shift) & 255) / 255;
    final b = ((high >> shift) & 255) / 255;
    final gain = (b - a) * 1.25;
    matrix.addAll([
      gain * .299 + (shift == 16 ? chroma : 0),
      gain * .587 + (shift == 8 ? chroma : 0),
      gain * .114 + (shift == 0 ? chroma : 0),
      0,
      a - gain * .125,
    ]);
  }
  matrix.addAll([0, 0, 0, 1, 0]);
  return FilterItem(
    name: name,
    desc: desc,
    colors: [Color(low), Color(high)],
    matrix: matrix,
    dials: dials,
  );
}

final strangeFilters = <FilterItem>[
  FilterItem(
    name: '坏磁带',
    desc: '信号漂移 · 红蓝脱轨',
    colors: const [Color(0xff15eeee), Color(0xffff145f)],
    // Tint survives even on devices without runtime shader support.
    matrix: const [
      1.17,
      -.16,
      .04,
      0,
      .04,
      -.09,
      1.07,
      .1,
      0,
      -.035,
      .08,
      .06,
      1.05,
      0,
      .035,
      0,
      0,
      0,
      1,
      0,
    ],
    dials: const {
      Dial.tear: 85,
      Dial.wave: 24,
      Dial.split: 43,
      Dial.scan: 66,
      Dial.ghost: 38,
    },
  ),
  _ink('夜视菌落', '夜光绿 · 视野收窄', 0xff010708, 0xff92ff62, {
    Dial.tunnel: 86,
    Dial.scan: 38,
    Dial.levels: 34,
  }),
  _ink('深海来电', '深靛到电青 · 水波回声', 0xff10052e, 0xff35f6fb, {
    Dial.wave: 38,
    Dial.ghost: 64,
    Dial.tunnel: 40,
  }),
  _ink('血月', '黑红双色 · 镜面祭坛', 0xff100310, 0xffff3042, {
    Dial.mirror: 100,
    Dial.tunnel: 73,
    Dial.levels: 38,
  }),
  _ink('骨瓷', '象牙白底 · 暗部翻白', 0xfffff3d7, 0xff20162d, {
    Dial.levels: 58,
    Dial.ghost: 26,
  }),
  _ink('虫洞', '紫外旋涡 · 镜头坍缩', 0xff230044, 0xffff8df5, {
    Dial.twist: 88,
    Dial.tunnel: 86,
    Dial.split: 16,
  }, chroma: .12),
  _ink('街机幽灵', '低分辨率 · 糖果色块', 0xff360555, 0xff57ffd1, {
    Dial.blocks: 26,
    Dial.levels: 72,
    Dial.scan: 30,
  }, chroma: .32),
  _ink('过期底片', '焦橙底片 · 高光反转', 0xff420b28, 0xffffc340, {
    Dial.solar: 84,
    Dial.split: 12,
  }, chroma: .2),
  _ink('复印事故', '蓝黑油墨 · 重复套印', 0xff080d46, 0xfffffbe3, {
    Dial.ghost: 92,
    Dial.levels: 92,
  }),
  FilterItem(
    name: '神经串线',
    desc: '红取绿 · 绿取蓝 · 蓝取红',
    colors: const [Color(0xffbcff16), Color(0xff491aff)],
    matrix: const [
      0,
      1.2,
      0,
      0,
      -.1,
      0,
      0,
      1.2,
      0,
      -.1,
      1.2,
      0,
      0,
      0,
      -.1,
      0,
      0,
      0,
      1,
      0,
    ],
    dials: const {Dial.split: 50, Dial.mirror: 54},
  ),
  FilterItem(
    name: '酸性梦境',
    desc: '通道相减 · 彩色日蚀',
    colors: const [Color(0xffff2cb4), Color(0xffa0ff00)],
    matrix: const [
      1.6,
      -.8,
      .3,
      0,
      .05,
      -.4,
      1.8,
      -.6,
      0,
      .08,
      .6,
      -1,
      1.7,
      0,
      .1,
      0,
      0,
      0,
      1,
      0,
    ],
    dials: const {Dial.solar: 64, Dial.twist: 38},
  ),
  FilterItem(
    name: '平行房间',
    desc: '对折现实 · 错位分身',
    colors: const [Color(0xff9396ad), Color(0xffebdbfc)],
    dials: const {Dial.mirror: 100, Dial.ghost: 48, Dial.split: 10},
  ),
];

final List<FilterItem> demoFilters = [
  // 1. 原片 —— 不做任何处理
  FilterItem(
    name: '原片',
    desc: '无效果',
    colors: [Color(0xFF9E9E9E), Color(0xFF616161)],
    matrix: _identityMatrix,
  ),
  ...strangeFilters,

  // 2. 黑白 —— 标准灰度转换（按人眼感光权重 0.299/0.587/0.114）
  //    三行都是同样的灰度权重，RGB 三通道输出相同值 → 黑白
  FilterItem(
    name: '黑白',
    desc: '经典黑白',
    colors: [Color(0xFFEEEEEE), Color(0xFF424242)],
    matrix: [
      0.299, 0.587, 0.114, 0, 0, //
      0.299, 0.587, 0.114, 0, 0, //
      0.299, 0.587, 0.114, 0, 0, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 3. 复古 —— 棕褐色（Sepia），经典胶片冲印色调
  //    标准 Sepia 公式，偏暖黄棕色
  FilterItem(
    name: '复古',
    desc: '棕褐怀旧',
    colors: [Color(0xFFD7A86E), Color(0xFF8D6E63)],
    matrix: [
      0.393, 0.769, 0.189, 0, 0, //
      0.349, 0.686, 0.168, 0, 0, //
      0.272, 0.534, 0.131, 0, 0, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 4. 胶片 —— 低对比 + 偏冷 + 略降饱和，模拟电影胶片质感
  FilterItem(
    name: '胶片',
    desc: '电影质感',
    colors: [Color(0xFF90A4AE), Color(0xFF455A64)],
    matrix: [
      0.90, 0.00, -0.05, 0, 0.02, //
      0.00, 0.85, 0.00, 0, 0.01, //
      -0.03, 0.00, 0.95, 0, 0.03, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 5. 冷调 —— 增加蓝色通道，减少红色通道，整体偏青蓝
  FilterItem(
    name: '冷调',
    desc: '青蓝清冷',
    colors: [Color(0xFF81D4FA), Color(0xFF1565C0)],
    matrix: [
      0.85, 0.00, 0.00, 0, 0.00, //
      0.00, 0.95, 0.00, 0, 0.00, //
      0.10, 0.05, 1.15, 0, 0.02, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 6. 暖调 —— 增加红黄通道，减少蓝色通道，整体偏暖橙
  FilterItem(
    name: '暖调',
    desc: '暖橙夕阳',
    colors: [Color(0xFFFFAB91), Color(0xFFD84315)],
    matrix: [
      1.15, 0.05, 0.00, 0, 0.02, //
      0.05, 1.05, 0.00, 0, 0.01, //
      0.00, 0.00, 0.85, 0, 0.00, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 7. 高饱和 —— 饱和度提升到 1.4，颜色更鲜艳
  //    用感光权重 0.213/0.715/0.072，s=1.4
  FilterItem(
    name: '艳丽',
    desc: '高饱和艳丽',
    colors: [Color(0xFFFF1744), Color(0xFFD500F9)],
    matrix: [
      0.213 * (1 - 1.4) + 1.4, 0.715 * (1 - 1.4), 0.072 * (1 - 1.4), 0, 0, //
      0.213 * (1 - 1.4), 0.715 * (1 - 1.4) + 1.4, 0.072 * (1 - 1.4), 0, 0, //
      0.213 * (1 - 1.4), 0.715 * (1 - 1.4), 0.072 * (1 - 1.4) + 1.4, 0, 0, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 8. 淡雅 —— 低饱和 + 轻微提亮，柔和清新
  //    饱和度降到 0.7，亮度 +0.08
  FilterItem(
    name: '淡雅',
    desc: '柔和清新',
    colors: [Color(0xFFCE93D8), Color(0xFF7E57C2)],
    matrix: [
      0.213 * 0.3 + 0.7, 0.715 * 0.3, 0.072 * 0.3, 0, 0.08, //
      0.213 * 0.3, 0.715 * 0.3 + 0.7, 0.072 * 0.3, 0, 0.08, //
      0.213 * 0.3, 0.715 * 0.3, 0.072 * 0.3 + 0.7, 0, 0.08, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 9. 暗调 —— 压暗画面，营造低沉氛围
  FilterItem(
    name: '暗调',
    desc: '低沉暗调',
    colors: [Color(0xFF424242), Color(0xFF212121)],
    matrix: [
      0.80, 0, 0, 0, -0.05, //
      0, 0.80, 0, 0, -0.05, //
      0, 0, 0.80, 0, -0.05, //
      0, 0, 0, 1, 0, //
    ],
  ),

  // 10. 反色 —— 颜色取反（RGB 值翻转），产生负片效果
  //     注意：不用 ColorFilter.matrix（负系数在部分 GPU 上黑屏），
  //     改用 ColorFilter.mode(白色, difference) 实现反色，兼容性更好
  FilterItem(
    name: '反色',
    desc: '负片效果',
    colors: [Color(0xFF00E676), Color(0xFF1DE9B6)],
    blendColor: Colors.white,
    blendMode: BlendMode.difference,
  ),
];
