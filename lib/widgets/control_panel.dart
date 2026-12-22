import '../adjustments/distortion.dart';
import '../models/odd_effect.dart';
// ============================================================
// 下方控制面板：参数滑条页 + 滤镜页（PageView 左右翻页）
// 来源：自己定义
// ============================================================

import 'package:flutter/material.dart';

import '../filters/filter_data.dart';
import 'slider_row.dart';

/// 下方面板，包含「参数」和「滤镜」两个分页
class ControlPanel extends StatefulWidget {
  // 调节参数（实时应用到预览）
  final Dials dials;
  final Set<Dial> edits;
  final void Function(Dial, double?) onEdit;
  final VoidCallback onShuffle, onReset;
  final double brightness;
  final double contrast;
  final double saturation;
  final double hue;
  final double blur;

  // ---------- 卷积参数（浮雕 / 边缘检测）----------
  final double convKernelSize; // 卷积核大小（0 = 无效果）
  final double convIntensity; // 卷积强度（0 ~ 100）
  final OddEffect effect;
  final double threshold;

  // 当前选中的滤镜索引（-1 = 原片/不应用滤镜）
  final int selectedFilterIndex;

  // 参数变化回调
  final ValueChanged<double> onBrightnessChanged;
  final ValueChanged<double> onContrastChanged;
  final ValueChanged<double> onSaturationChanged;
  final ValueChanged<double> onHueChanged;
  final ValueChanged<double> onBlurChanged;
  final ValueChanged<double> onConvKernelSizeChanged;
  final ValueChanged<double> onConvIntensityChanged;
  final ValueChanged<OddEffect> onEffectChanged;
  final ValueChanged<double> onThresholdChanged;

  // 滤镜选中回调（点击滤镜时通知父组件更新预览）
  final ValueChanged<int> onFilterSelected;

  const ControlPanel({
    super.key,
    required this.dials,
    required this.edits,
    required this.onEdit,
    required this.onShuffle,
    required this.onReset,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.hue,
    required this.blur,
    required this.convKernelSize,
    required this.convIntensity,
    required this.effect,
    required this.threshold,
    required this.selectedFilterIndex,
    required this.onBrightnessChanged,
    required this.onContrastChanged,
    required this.onSaturationChanged,
    required this.onHueChanged,
    required this.onBlurChanged,
    required this.onConvKernelSizeChanged,
    required this.onConvIntensityChanged,
    required this.onEffectChanged,
    required this.onThresholdChanged,
    required this.onFilterSelected,
  });

  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<ControlPanel> {
  // PageController 控制 1/4 面板的翻页：第 0 页=参数滑条，第 1 页=滤镜
  final PageController _pageController = PageController(initialPage: 1);
  int _pageIndex = 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xff141519), // 深灰黑（iOS 风格面板色）
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Column(
        children: [
          // ---- 拖动把手（纯装饰，提示这里可以滑动） ----
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Row(
              children: [
                IconButton(
                  onPressed: widget.onShuffle,
                  tooltip: '随机组合',
                  icon: const Icon(
                    Icons.casino_outlined,
                    color: Color(0xffceff59),
                  ),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        _buildTab(0, Icons.tune, '调节'),
                        _buildTab(1, Icons.auto_awesome, '滤镜'),
                        _buildTab(2, Icons.visibility, '怪效'),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onReset,
                  tooltip: '全部复原',
                  icon: const Icon(Icons.restart_alt, color: Colors.white70),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (index) => setState(() => _pageIndex = index),
              children: [_buildSlidersPage(), _buildFiltersPage(), _oddPage()],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建页签按钮（当前页高亮为白色，另一页半透明）
  Widget _buildTab(int pageIndex, IconData icon, String label) {
    final isActive = _pageIndex == pageIndex;
    return GestureDetector(
      onTap: () {
        _pageController.animateToPage(
          pageIndex,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white24 : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isActive ? Colors.white : Colors.white38,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isActive ? Colors.white : Colors.white38,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 第 0 页：参数滑条列表
  Widget _buildSlidersPage() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: [
        for (final d in Dial.values)
          Row(
            children: [
              Expanded(
                child: SliderRow(
                  label: d.label,
                  value: widget.dials[d] ?? 0,
                  min: 0,
                  max: 100,
                  onChanged: (v) => widget.onEdit(d, v),
                  format: (v) => '${v.round()}%',
                ),
              ),
              SizedBox(
                width: 36,
                height: 40,
                child: widget.edits.contains(d)
                    ? IconButton(
                        tooltip: '恢复${d.label}预设',
                        onPressed: () => widget.onEdit(d, null),
                        icon: const Icon(
                          Icons.undo,
                          size: 17,
                          color: Color(0xffceff59),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        const Divider(color: Colors.white24),
        SliderRow(
          label: '亮度',
          value: widget.brightness,
          min: -100,
          max: 100,
          onChanged: widget.onBrightnessChanged,
          format: (v) => '${v.round()}',
        ),
        SliderRow(
          label: '对比度',
          value: widget.contrast,
          min: -100,
          max: 100,
          onChanged: widget.onContrastChanged,
          format: (v) => '${v.round()}',
        ),
        SliderRow(
          label: '饱和度',
          value: widget.saturation,
          min: 0,
          max: 200,
          onChanged: widget.onSaturationChanged,
          format: (v) => '${v.round()}',
        ),
        SliderRow(
          label: '色调',
          value: widget.hue,
          min: -180,
          max: 180,
          onChanged: widget.onHueChanged,
          format: (v) => '${v.round()}°',
        ),
        SliderRow(
          label: '模糊',
          value: widget.blur,
          min: 0,
          max: 100,
          onChanged: widget.onBlurChanged,
          format: (v) => '${v.round()}',
        ),
        // 卷积核大小：0 = 关闭卷积，>0 = 启用（着色器以 3x3 邻域计算）
      ],
    );
  }

  Widget _oddPage() => ListView(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    children: [
      if (widget.effect == OddEffect.off)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            '选一种怪效试试，也可以叠加滤镜。',
            style: TextStyle(color: Colors.white60),
          ),
        ),
      if (widget.effect == OddEffect.binary)
        SliderRow(
          label: '阈值',
          value: widget.threshold,
          min: 0,
          max: 100,
          divisions: 100,
          onChanged: widget.onThresholdChanged,
          format: (v) => '${v.round()}%',
        ),
      if (widget.effect.spatial)
        SliderRow(
          label: '间距',
          value: widget.convKernelSize,
          min: 1,
          max: 9,
          divisions: 8,
          onChanged: widget.onConvKernelSizeChanged,
          format: (v) => '${v.round()}px',
        ),
      if (widget.effect != OddEffect.off)
        SliderRow(
          label: '强度',
          value: widget.convIntensity,
          min: 0,
          max: 100,
          onChanged: widget.onConvIntensityChanged,
          format: (v) => '${v.round()}%',
        ),
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final e in OddEffect.values)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: e == widget.effect
                    ? Colors.black
                    : Colors.white,
                backgroundColor: e == widget.effect
                    ? const Color(0xffceff59)
                    : Colors.white10,
              ),
              onPressed: () => widget.onEffectChanged(e),
              child: Text(e.label),
            ),
        ],
      ),
    ],
  );

  Widget _buildFiltersPage() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 66,
        crossAxisSpacing: 7,
        mainAxisSpacing: 7,
      ),
      itemCount: demoFilters.length,
      itemBuilder: (context, index) {
        final f = demoFilters[index];
        final active = index == widget.selectedFilterIndex;
        return Semantics(
          selected: active,
          button: true,
          child: InkWell(
            onTap: () => widget.onFilterSelected(index),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                border: Border.all(
                  color: active ? const Color(0xffceff59) : Colors.white12,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [
                    f.colors.first.withValues(alpha: .26),
                    f.colors.last.withValues(alpha: .13),
                  ],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 38,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: f.colors,
                      ),
                    ),
                    child: active
                        ? const Icon(
                            Icons.check_circle,
                            size: 18,
                            color: Colors.white,
                            shadows: [Shadow(blurRadius: 5)],
                          )
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: active
                                ? const Color(0xffceff59)
                                : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          f.desc,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
