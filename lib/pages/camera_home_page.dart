// ============================================================
// 相机首页（StatefulWidget：相机控制器需要生命周期管理）
// 来源：自己定义
// ============================================================

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import '../models/odd_effect.dart';
import '../adjustments/distortion.dart';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'package:permission_handler/permission_handler.dart';

import '../models/aspect_ratio_mode.dart';
import '../services/image_processor.dart';
import '../services/gallery.dart';
import '../services/system_nav_service.dart';
import '../widgets/camera_preview_area.dart';
import '../widgets/control_panel.dart';
import '../widgets/action_buttons.dart';
import '../filters/filter_data.dart';
import 'picture_preview_page.dart';

/// 相机首页
class CameraHomePage extends StatefulWidget {
  final List<CameraDescription> cameras;
  final VoidCallback onPolicies;
  Widget get policyButton => IconButton(
    tooltip: '协议与隐私',
    icon: const Icon(Icons.info_outline, color: Colors.white),
    onPressed: onPolicies,
  );

  const CameraHomePage({
    super.key,
    required this.cameras,
    required this.onPolicies,
  });

  // 来源：重写 StatefulWidget.createState（Flutter SDK Widget 基类）
  @override
  State<CameraHomePage> createState() => _CameraHomePageState();
}

class _CameraHomePageState extends State<CameraHomePage>
    with WidgetsBindingObserver {
  final _frameKey = GlobalKey();
  static const _video = MethodChannel('oddcam/video');
  bool _recording = false,
      _changing = false,
      _failed = false,
      _background = false;
  Timer? _timer;
  int _seconds = 0;
  ui.FragmentProgram? _program;
  ui.FragmentProgram? _distortion;
  final Dials _edits = {};
  Dials get _dials => {...demoFilters[_selectedFilterIndex].dials, ..._edits};
  bool get _missingPreview =>
      (_effect != OddEffect.off && _program == null) ||
      (_distortion == null && _dials.values.any((v) => v > 0));

  void _resetLook() {
    _edits.clear();
    _selectedFilterIndex = 0;
    _effect = OddEffect.off;
    _brightness = _contrast = _hue = _blur = 0;
    _saturation = _convIntensity = 100;
    _convKernelSize = 2;
    _threshold = 50;
  }

  void _shuffleLook() {
    final rng = math.Random();
    final last = _selectedFilterIndex;
    _resetLook();
    do {
      _selectedFilterIndex = 1 + rng.nextInt(strangeFilters.length);
    } while (_selectedFilterIndex == last && strangeFilters.length > 1);
    final extra = Dial.values.where((d) => !_dials.containsKey(d)).toList()
      ..shuffle(rng);
    for (final dial in extra.take(2)) {
      _edits[dial] = 15 + rng.nextDouble() * 42;
    }
    if (rng.nextBool()) {
      _effect = OddEffect.values[1 + rng.nextInt(OddEffect.values.length - 1)];
      _convIntensity = 38 + rng.nextDouble() * 38;
    }
  }

  OddEffect _effect = OddEffect.off;
  double _threshold = 50;

  Future<void> _loadEffects() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      final distortion = await ui.FragmentProgram.fromAsset(
        'lib/shaders/distortion.frag',
      );
      if (mounted) setState(() => _distortion = distortion);
    } catch (e) {
      debugPrint('调节着色器加载失败 $e');
    }
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'lib/shaders/convolution.frag',
      );
      if (mounted) setState(() => _program = program);
    } catch (e) {
      debugPrint('特效加载失败 $e');
    }
  }

  Rect get _frame {
    final box = _frameKey.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _toggleVideo() async {
    if (_changing || _isTakingPicture) return;
    final stopping = _recording;
    if (!stopping && _missingPreview) {
      _showErrorSnackBar('实时特效不可用，仍可拍摄特效照片');
      return;
    }
    _timer?.cancel();
    setState(() {
      _changing = true;
      _recording = true;
    });
    try {
      if (stopping) {
        final file = await _video.invokeMethod<String>('stop');
        final path = await publishCapture(file!);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('录像已保存到 $path')));
        }
      } else {
        ScaffoldMessenger.of(context).clearSnackBars();
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!mounted || _background) return;
        final rect = _frame;
        final ratio = View.of(context).devicePixelRatio;
        await _video.invokeMethod<void>('start', {
          'left': (rect.left * ratio).ceil(),
          'top': (rect.top * ratio).ceil(),
          'right': (rect.right * ratio).floor(),
          'bottom': (rect.bottom * ratio).floor(),
        });
        if (!mounted || _background) {
          await _video.invokeMethod<String>('stop');
          return;
        }
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
          setState(() => _seconds = timer.tick);
          final error = await _video.invokeMethod<String>('status');
          if (error != null && timer.isActive) await _toggleVideo();
        });
      }
    } catch (e) {
      if (mounted) _showErrorSnackBar('录像失败 $e');
    } finally {
      if (mounted) {
        setState(() {
          _changing = false;
          _recording = _timer?.isActive ?? false;
          _seconds = 0;
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _background = true;
      if (_recording && !_changing) _toggleVideo();
      final old = _controller;
      _controller = null;
      _isInitialized = false;
      old?.dispose();
    } else if (state == AppLifecycleState.resumed && _background) {
      _background = false;
      _initCamera();
    }
  }

  // ----------- 状态变量 -----------
  late List<CameraDescription> _cameras = widget.cameras;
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
  double _convKernelSize = 2;
  double _convIntensity = 100; // 卷积强度：0 ~ 100

  // 当前选中的滤镜索引（0 = 原片，对应 demoFilters 列表）
  int _selectedFilterIndex = 0;

  // 系统导航栏高度（从原生 Android 获取，单位：逻辑像素）
  double _navBarHeight = 0;

  // ----------- 生命周期 -----------
  // 来源：重写 State.initState（Flutter SDK State 基类）
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadEffects();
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
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_recording && !_changing) {
      _video.invokeMethod<String>('stop').catchError((Object e) {
        debugPrint('$e');
        return null;
      });
    }
    final old = _controller;
    _controller = null;
    old?.dispose();
    super.dispose();
  }

  // ----------- 初始化流程 -----------
  // 来源：自己定义
  Future<void> _initCamera() async {
    final status = Platform.isIOS
        ? PermissionStatus.granted
        : await Permission.camera.request();
    if (!mounted || _background) return;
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
    setState(() {
      _failed = false;
      _isInitialized = false;
    });
    final old = _controller;
    _controller = null;
    await old?.dispose();
    if (!mounted || _background) return;
    if (_cameras.isEmpty) {
      try {
        _cameras = await availableCameras();
      } on CameraException catch (e) {
        debugPrint('$e');
      }
      if (!mounted || _background) return;
    }
    if (_cameras.isEmpty) {
      setState(() => _failed = true);
      return;
    }

    final camera = _cameras[index];
    final controller = _controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
    );

    try {
      await controller.initialize();
      if (controller != _controller) return;
      _flashMode = controller.value.flashMode;
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _currentCameraIndex = index;
        });
      }
    } catch (e) {
      if (controller != _controller) return;
      _failed = true;
      if (mounted) setState(() {});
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
    if (_cameras.length < 2) {
      _showErrorSnackBar('当前设备只有一个摄像头');
      return;
    }
    final facing = _cameras[_currentCameraIndex].lensDirection;
    final opposite = _cameras.indexWhere(
      (camera) => camera.lensDirection != facing,
    );
    final newIndex = opposite < 0
        ? (_currentCameraIndex + 1) % _cameras.length
        : opposite;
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
    try {
      await _controller!.setFlashMode(nextMode);
      if (mounted) setState(() => _flashMode = nextMode);
    } catch (e) {
      if (mounted) _showErrorSnackBar('闪光灯不可用');
    }
  }

  // 来源：自己定义
  // 拍照
  Future<void> _takePicture() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (_isTakingPicture) return;

    setState(() => _isTakingPicture = true);

    try {
      final aspect = _frame.size.aspectRatio;
      final capture = _controller!.takePicture();
      // ---- 构造 CPU 后处理配置 ----
      // 从当前选中滤镜取出 matrix / blendColor / blendMode
      final filter = demoFilters[_selectedFilterIndex];
      // 反色滤镜：blendColor 非空且 blendMode == BlendMode.difference
      final isInverse =
          filter.blendColor != null && filter.blendMode == BlendMode.difference;

      final config = ProcessConfig(
        dials: _dials,
        srcPath: (await capture).path,
        aspect: aspect,
        brightness: _brightness,
        contrast: _contrast,
        saturation: _saturation,
        hue: _hue,
        blur: _blur,
        filterMatrix: filter.matrix, // null 时表示非矩阵滤镜
        isInverse: isInverse,
        convKernelSize: _convKernelSize,
        convIntensity: _convIntensity,
        effect: _effect,
        threshold: _threshold,
      );

      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => PicturePreviewPage(config: config)),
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
    if (_failed && _isPermissionGranted) {
      return Scaffold(
        appBar: AppBar(actions: [widget.policyButton]),
        backgroundColor: Colors.black,
        body: Center(
          child: TextButton(
            onPressed: _initCamera,
            child: const Text('相机不可用，点击重试'),
          ),
        ),
      );
    }
    // 权限未授权 → 提示页面
    if (!_isPermissionGranted) {
      return Scaffold(
        appBar: AppBar(actions: [widget.policyButton]),
        backgroundColor: Colors.black,
        body: Center(
          child: TextButton(
            onPressed: _initCamera,
            child: const Text('请求相机权限'),
          ),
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
          if (_recording)
            Expanded(
              child: Center(
                child: FilledButton.icon(
                  onPressed: _changing ? null : _toggleVideo,
                  icon: const Icon(Icons.stop_circle, color: Colors.red),
                  label: Text(
                    _changing
                        ? '处理中…'
                        : '停止录像  ${_seconds}s · ${demoFilters[_selectedFilterIndex].name}',
                  ),
                ),
              ),
            )
          else
            // ---- 下半部分（剩余空间的 1/3）：参数滑条 / 滤镜面板 ----
            Expanded(
              flex: 1,
              child: IgnorePointer(
                ignoring: _isTakingPicture,
                child: ControlPanel(
                  edits: _edits.keys.toSet(),
                  dials: _dials,
                  onEdit: (dial, value) => setState(() {
                    if (value == null) {
                      _edits.remove(dial);
                    } else {
                      _edits[dial] = value;
                    }
                  }),
                  onReset: () => setState(_resetLook),
                  onShuffle: () => setState(_shuffleLook),
                  brightness: _brightness,
                  contrast: _contrast,
                  saturation: _saturation,
                  hue: _hue,
                  blur: _blur,
                  convKernelSize: _convKernelSize,
                  convIntensity: _convIntensity,
                  effect: _effect,
                  threshold: _threshold,
                  selectedFilterIndex: _selectedFilterIndex,
                  onBrightnessChanged: (v) => setState(() => _brightness = v),
                  onContrastChanged: (v) => setState(() => _contrast = v),
                  onSaturationChanged: (v) => setState(() => _saturation = v),
                  onHueChanged: (v) => setState(() => _hue = v),
                  onBlurChanged: (v) => setState(() => _blur = v),
                  onConvKernelSizeChanged: (v) =>
                      setState(() => _convKernelSize = v),
                  onConvIntensityChanged: (v) =>
                      setState(() => _convIntensity = v),
                  onThresholdChanged: (v) => setState(() => _threshold = v),
                  onEffectChanged: (v) {
                    setState(() => _effect = v);
                    if (v != OddEffect.off && _program == null) {
                      _showErrorSnackBar('实时特效不可用，特效将在拍照后应用');
                    }
                  },
                  onFilterSelected: (index) =>
                      setState(() => _selectedFilterIndex = index),
                ),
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
          frameKey: _frameKey,
          dials: _dials,
          distortion: _distortion,
          program: _program,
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
          effect: _effect,
          threshold: _threshold,
        ),

        if (!_recording)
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
                  if (Platform.isAndroid)
                    IconButton(
                      tooltip: '静音录像',
                      onPressed: _isTakingPicture ? null : _toggleVideo,
                      icon: const Icon(Icons.videocam, color: Colors.redAccent),
                    )
                  else
                    const SizedBox(width: 48),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'OddCam',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 3,
                          ),
                        ),
                        Text(
                          _missingPreview
                              ? '部分效果仅在照片中可见'
                              : [
                                  demoFilters[_selectedFilterIndex].name,
                                  if (_edits.isNotEmpty) '手调 ${_edits.length}',
                                  if (_effect != OddEffect.off) _effect.label,
                                ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xffceff59),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_isTakingPicture) widget.policyButton,
                  AspectRatioButton(
                    aspectMode: _aspectMode,
                    onPressed: _isTakingPicture ? () {} : _cycleAspectRatio,
                  ),
                ],
              ),
            ),
          ),

        if (!_recording)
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
                  SwitchCameraButton(
                    onPressed: _isTakingPicture ? () {} : _switchCamera,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
