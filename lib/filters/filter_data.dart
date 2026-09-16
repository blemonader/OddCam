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

/// 单个滤镜的数据模型
class FilterItem {
  /// 滤镜名（显示用）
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

/// 预设滤镜列表
final List<FilterItem> demoFilters = [
  // 1. 原片 —— 不做任何处理
  FilterItem(
    name: '原片',
    desc: '无效果',
    colors: [Color(0xFF9E9E9E), Color(0xFF616161)],
    matrix: _identityMatrix,
  ),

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
