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
  final double brightness;
  final double contrast;
  final double saturation;
  final double hue;
  final double blur;

  // ---------- 卷积参数（浮雕 / 边缘检测）----------
  final double convKernelSize; // 卷积核大小（0 = 无效果）
  final double convIntensity; // 卷积强度（0 ~ 100）
  final double convType; // 卷积类型（0 = 浮雕，1 = 边缘检测）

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
  final ValueChanged<double> onConvTypeChanged;

  // 滤镜选中回调（点击滤镜时通知父组件更新预览）
  final ValueChanged<int> onFilterSelected;

  const ControlPanel({
    super.key,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.hue,
    required this.blur,
    required this.convKernelSize,
    required this.convIntensity,
    required this.convType,
    required this.selectedFilterIndex,
    required this.onBrightnessChanged,
    required this.onContrastChanged,
    required this.onSaturationChanged,
    required this.onHueChanged,
    required this.onBlurChanged,
    required this.onConvKernelSizeChanged,
    required this.onConvIntensityChanged,
    required this.onConvTypeChanged,
    required this.onFilterSelected,
  });

  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<ControlPanel> {
  // PageController 控制 1/4 面板的翻页：第 0 页=参数滑条，第 1 页=滤镜
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1E), // 深灰黑（iOS 风格面板色）
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Column(
        children: [
          // ---- 拖动把手（纯装饰，提示这里可以滑动） ----
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // ---- 页签：参数 | 滤镜（点击也可直接翻页） ----
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildTab(0, Icons.tune, '参数'),
              const SizedBox(width: 8),
              _buildTab(1, Icons.auto_awesome, '滤镜'),
            ],
          ),

          // ---- 翻页主体：第 0 页滑条，第 1 页滤镜 ----
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (index) => setState(() => _pageIndex = index),
              children: [_buildSlidersPage(), _buildFiltersPage()],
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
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
        SliderRow(
          label: '卷积核',
          value: widget.convKernelSize,
          min: 0,
          max: 9,
          divisions: 9, // 限制为整数 0~9
          onChanged: widget.onConvKernelSizeChanged,
          format: (v) => v.round() == 0 ? '关' : '${v.round()}×${v.round()}',
        ),
        // 卷积强度：0~100，控制卷积结果与原图的混合比例
        SliderRow(
          label: '卷积强度',
          value: widget.convIntensity,
          min: 0,
          max: 100,
          onChanged: widget.onConvIntensityChanged,
          format: (v) => '${v.round()}',
        ),
        // 卷积类型：0 = 浮雕（Emboss），1 = Sobel 边缘检测
        SliderRow(
          label: '卷积类型',
          value: widget.convType,
          min: 0,
          max: 1,
          divisions: 1, // 两档切换
          onChanged: widget.onConvTypeChanged,
          format: (v) => v.round() == 0 ? '浮雕' : '边缘',
        ),
      ],
    );
  }

  /// 第 1 页：滤镜列表（横向滚动，点击选中应用到预览）
  Widget _buildFiltersPage() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      itemCount: demoFilters.length,
      itemBuilder: (context, index) {
        final filter = demoFilters[index];
        // 判断当前滤镜是否被选中
        final isSelected = widget.selectedFilterIndex == index;
        return GestureDetector(
          onTap: () => widget.onFilterSelected(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              // 选中时用半透明白色背景 + 白色边框，未选中用深灰
              color: isSelected
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.5)
                    : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                // 左侧：滤镜色块预览
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: filter.colors,
                    ),
                  ),
                  child: Icon(
                    isSelected ? Icons.check : Icons.image_outlined,
                    color: Colors.white.withValues(alpha: 0.7),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                // 右侧：滤镜名 + 描述
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        filter.name,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.white70,
                          fontSize: 14,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      Text(
                        filter.desc,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
