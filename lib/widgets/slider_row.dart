// ============================================================
// 单行滑条组件：名称 | 滑条 | 数值
// 来源：自己定义
// ============================================================

import 'package:flutter/material.dart';

/// 单行滑条组件
///
/// 用于参数调节面板，展示参数名、滑条和当前数值。
/// [isPlaceholder] 为 true 时表示该参数效果尚未实现（视觉上半透明）。
/// [divisions] 不为 null 时，滑条只允许停在离散档位上（如整数切换）。
class SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String Function(double) format;
  final bool isPlaceholder;
  final int? divisions;

  const SliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.format,
    this.isPlaceholder = false,
    this.divisions,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          // 参数名（固定宽度对齐）
          SizedBox(
            width: 60,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: isPlaceholder ? Colors.white38 : Colors.white70,
              ),
            ),
          ),
          // 滑条本体
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value,
                min: min,
                max: max,
                divisions: divisions,
                // 占位滑条视觉效果上不激活（拖动仍可看数值变化）
                inactiveColor: isPlaceholder ? Colors.white12 : Colors.white24,
                activeColor: isPlaceholder
                    ? Colors.white24
                    : const Color(0xffceff59),
                onChanged: onChanged,
              ),
            ),
          ),
          // 当前数值
          SizedBox(
            width: 46,
            child: Text(
              format(value),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                color: isPlaceholder ? Colors.white38 : const Color(0xffceff59),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
