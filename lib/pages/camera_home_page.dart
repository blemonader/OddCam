// ============================================================
// 相机首页（StatefulWidget：相机控制器需要生命周期管理）
// 来源：自己定义
// ============================================================

import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/aspect_ratio_mode.dart';
import '../services/image_processor.dart';
import '../services/system_nav_service.dart';
import '../widgets/camera_preview_area.dart';
import '../widgets/control_panel.dart';
import '../widgets/action_buttons.dart';
import '../filters/filter_data.dart';
import 'picture_preview_page.dart';

/// 相机首页
class CameraHomePage extends StatefulWidget {
  final List<CameraDescription> cameras;

  const CameraHomePage({super.key, required this.cameras});

  // 来源：重写 StatefulWidget.createState（Flutter SDK Widget 基类）
  @override
  State<CameraHomePage> createState() => _CameraHomePageState();
}

class _CameraHomePageState extends State<CameraHomePage> {
  // ----------- 状态变量 -----------
  CameraController? _controller; // 相机控制器，负责启动预览、拍照等
  int _currentCameraIndex = 0; // 当前使用的摄像头索引（0=后置，1=前置）
  bool _isPermissionGranted = false; // 相机权限是否已授予
  bool _isInitialized = false; // 相机控制器是否已初始化完成
  bool _isTakingPicture = false; // 是否正在拍照（防止重复点击）
  FlashMode _flashMode = FlashMode.off; // 当前闪光灯模式
  AspectRatioMode _aspectMode = AspectRatioMode.full; // 当前画幅比例

  // ----------- 参数滑条状态（实时应用到预览画面） -----------
  double _brightness = 0; // 亮度：-100 ~ 100（0 = 不变）
  double _contrast = 0; // 对比度：-100 ~ 100（0 = 不变）
  double _saturation = 100; // 饱和度：0 ~ 200（100 = 不变）
  double _hue = 0; // 色调：-180 ~ 180 度（0 = 不变）
  double _blur = 0; // 模糊：0 ~ 100（0 = 不变，内部换算成高斯 sigma）

  // ---------- 卷积参数（浮雕 / 边缘检测，通过 GLSL 着色器实现）----------
  double _convKernelSize = 0; // 卷积核大小：0 = 无效果，>0 = 启用
  double _convIntensity = 100; // 卷积强度：0 ~ 100
  double _convType = 0; // 卷积类型：0 = 浮雕，1 = Sobel 边缘检测

  // 当前选中的滤镜索引（0 = 原片，对应 demoFilters 列表）
  int _selectedFilterIndex = 0;

  // 系统导航栏高度（从原生 Android 获取，单位：逻辑像素）
  double _navBarHeight = 0;

  // ----------- 生命周期 -----------
  // 来源：重写 State.initState（Flutter SDK State 基类）
  @override
  void initState() {
    super.initState();
    _initCamera(); // 异步初始化相机
    _loadNavBarHeight(); // 异步获取导航栏高度
  }

  // 来源：自己定义
  // 从原生 Android 获取系统导航栏真实高度（解决 vivo 等 ROM 不报告
  // WindowInsets 的问题）
  Future<void> _loadNavBarHeight() async {
    final height = await SystemNavService.getNavigationBarHeight();
    if (mounted) {
      setState(() => _navBarHeight = height);
    }
  }

  // 来源：重写 State.dispose（Flutter SDK State 基类）
  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // ----------- 初始化流程 -----------
  // 来源：自己定义
  Future<void> _initCamera() async {
    final status = await Permission.camera.request();
    if (status.isDenied || status.isPermanentlyDenied) {
      if (mounted) {
        setState(() => _isPermissionGranted = false);
        _showPermissionDialog();
      }
      return;
    }

    if (mounted) {
      setState(() => _isPermissionGranted = true);
    }

    await _setupController(_currentCameraIndex);
  }

  // 来源：自己定义
  // 初始化 / 重新初始化相机控制器
  Future<void> _setupController(int index) async {
    await _controller?.dispose();

    final camera = widget.cameras[index];
    _controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
    );

    try {
      await _controller!.initialize();
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _currentCameraIndex = index;
        });
      }
    } catch (e) {
      debugPrint('相机初始化失败: $e');
      if (mounted) {
        _showErrorSnackBar('相机启动失败: $e');
      }
    }
  }

  // 来源：自己定义
  // 切换画幅比例
  void _cycleAspectRatio() {
    setState(() => _aspectMode = _aspectMode.next);
  }

  // ----------- 功能方法 -----------

  // 来源：自己定义
  // 切换前后摄像头
  Future<void> _switchCamera() async {
    if (widget.cameras.length < 2) {
      _showErrorSnackBar('当前设备只有一个摄像头');
      return;
    }
    final newIndex = _currentCameraIndex == 0 ? 1 : 0;
    await _setupController(newIndex);
  }

  // 来源：自己定义
  // 切换闪光灯
  Future<void> _toggleFlash() async {
    final nextMode = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.off,
    };
    await _controller!.setFlashMode(nextMode);
    setState(() => _flashMode = nextMode);
  }

  // 来源：自己定义
  // 拍照
  Future<void> _takePicture() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (_isTakingPicture) return;

    setState(() => _isTakingPicture = true);

    try {
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}/${DateTime.now().millisecondsSinceEpoch}.jpg';

      final XFile image = await _controller!.takePicture();
      await File(image.path).copy(path);

      // ---- 构造 CPU 后处理配置 ----
      // 从当前选中滤镜取出 matrix / blendColor / blendMode
      final filter = demoFilters[_selectedFilterIndex];
      // 反色滤镜：blendColor 非空且 blendMode == BlendMode.difference
      final isInverse =
          filter.blendColor != null &&
          filter.blendMode == BlendMode.difference;

      final config = ProcessConfig(
        srcPath: path,
        brightness: _brightness,
        contrast: _contrast,
        saturation: _saturation,
        hue: _hue,
        blur: _blur,
        filterMatrix: filter.matrix, // null 时表示非矩阵滤镜
        isInverse: isInverse,
        convKernelSize: _convKernelSize,
        convIntensity: _convIntensity,
        convType: _convType,
      );

      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PicturePreviewPage(config: config),
          ),
        );
      }
    } catch (e) {
      debugPrint('拍照失败: $e');
      if (mounted) {
        _showErrorSnackBar('拍照失败: $e');
      }
    } finally {
      if (mounted) setState(() => _isTakingPicture = false);
    }
  }

  // ----------- UI 辅助方法 -----------

  // 来源：自己定义
  void _showErrorSnackBar(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  // 来源：自己定义
  void _showPermissionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('需要相机权限'),
        content: const Text('OddCam 需要使用相机才能拍照，请在设置中开启权限。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('退出'),
          ),
          TextButton(
            onPressed: () {
              openAppSettings();
              Navigator.of(ctx).pop();
            },
            child: const Text('去设置'),
          ),
        ],
      ),
    );
  }

  // ----------- 构建 UI -----------
  // 来源：重写 State.build（Flutter SDK State 基类）
  @override
  Widget build(BuildContext context) {
    // 权限未授权 → 提示页面
    if (!_isPermissionGranted) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('未获得相机权限', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    // 正在初始化 → 显示 Loading
    if (!_isInitialized || _controller == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    // 正常显示：上下分屏（上 2/3 相机区 + 下 1/3 参数/滤镜面板）
    // 布局顺序：先留出导航栏高度，剩余空间按 2:1 分配
    // 这样 1/3 是「避开导航栏之后的 1/3」，而非整屏的 1/3
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          // ---- 上半部分（剩余空间的 2/3）：相机取景区 ----
          Expanded(flex: 2, child: _buildCameraArea()),
          // ---- 下半部分（剩余空间的 1/3）：参数滑条 / 滤镜面板 ----
          Expanded(
            flex: 1,
            child: ControlPanel(
              brightness: _brightness,
              contrast: _contrast,
              saturation: _saturation,
              hue: _hue,
              blur: _blur,
              convKernelSize: _convKernelSize,
              convIntensity: _convIntensity,
              convType: _convType,
              selectedFilterIndex: _selectedFilterIndex,
              onBrightnessChanged: (v) => setState(() => _brightness = v),
              onContrastChanged: (v) => setState(() => _contrast = v),
              onSaturationChanged: (v) => setState(() => _saturation = v),
              onHueChanged: (v) => setState(() => _hue = v),
              onBlurChanged: (v) => setState(() => _blur = v),
              onConvKernelSizeChanged: (v) =>
                  setState(() => _convKernelSize = v),
              onConvIntensityChanged: (v) => setState(() => _convIntensity = v),
              onConvTypeChanged: (v) => setState(() => _convType = v),
              onFilterSelected: (index) =>
                  setState(() => _selectedFilterIndex = index),
            ),
          ),
          // ---- 底部：系统导航栏占位（不参与 3:1 分配）----
          // 原生查询高度优先，兜底 8px（手势导航设备）
          SizedBox(height: math.max(_navBarHeight, 8)),
        ],
      ),
    );
  }

  // 来源：自己定义
  // 上半部分：相机取景区
  Widget _buildCameraArea() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 相机预览画面（支持画幅切换 + 实时参数效果 + 滤镜）
        CameraPreviewArea(
          controller: _controller!,
          aspectMode: _aspectMode,
          brightness: _brightness,
          contrast: _contrast,
          saturation: _saturation,
          hue: _hue,
          blur: _blur,
          // 传入当前选中滤镜的颜色矩阵（原片 = 单位矩阵 = 无效果）
          filterMatrix: demoFilters[_selectedFilterIndex].matrix,
          // 混合模式滤镜参数（反色等用 ColorFilter.mode 实现）
          filterBlendColor: demoFilters[_selectedFilterIndex].blendColor,
          filterBlendMode: demoFilters[_selectedFilterIndex].blendMode,
          // 卷积参数（浮雕 / 边缘检测，GLSL 着色器实现）
          convKernelSize: _convKernelSize,
          convIntensity: _convIntensity,
          convType: _convType,
        ),

        // 顶部半透明遮罩 + 画幅切换按钮 + 标题
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.only(top: 40, bottom: 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(width: 48),
                const Text(
                  'OddCam  v1.1.0',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 18,
                    fontWeight: FontWeight.w300,
                    letterSpacing: 4,
                  ),
                ),
                AspectRatioButton(
                  aspectMode: _aspectMode,
                  onPressed: _cycleAspectRatio,
                ),
              ],
            ),
          ),
        ),

        // 底部操作栏（半透明背景）
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            height: 120,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                FlashButton(flashMode: _flashMode, onPressed: _toggleFlash),
                ShutterButton(
                  isTakingPicture: _isTakingPicture,
                  onPressed: _takePicture,
                ),
                SwitchCameraButton(onPressed: _switchCamera),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
