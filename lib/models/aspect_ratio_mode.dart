// ============================================================
// 画幅比例模式枚举
// 来源：自己定义
// ============================================================

/// 画幅比例模式
/// [full]    全屏铺满（默认，画面可能被裁剪）
/// [ratio16x9] 16:9 宽屏（视频标准比例）
/// [ratio4x3]  4:3 传统照片比例（相机传感器原生比例，画质最高）
/// [ratio1x1]  1:1 方形（Instagram 风格）
enum AspectRatioMode {
  full(0),
  ratio16x9(16 / 9),
  ratio4x3(4 / 3),
  ratio1x1(1.0);

  /// 对应的数值比例，full 用 0 标记（特殊处理）
  final double value;
  const AspectRatioMode(this.value);

  /// 获取下一个画幅模式（循环切换：full → 16:9 → 4:3 → 1:1 → full）
  AspectRatioMode get next => switch (this) {
        AspectRatioMode.full => AspectRatioMode.ratio16x9,
        AspectRatioMode.ratio16x9 => AspectRatioMode.ratio4x3,
        AspectRatioMode.ratio4x3 => AspectRatioMode.ratio1x1,
        AspectRatioMode.ratio1x1 => AspectRatioMode.full,
      };

  /// 获取画幅显示文字
  String get label => switch (this) {
        AspectRatioMode.full => '全屏',
        AspectRatioMode.ratio16x9 => '16:9',
        AspectRatioMode.ratio4x3 => '4:3',
        AspectRatioMode.ratio1x1 => '1:1',
      };
}
