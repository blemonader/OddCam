// ============================================================
// OddCam —— 启动即进入拍照首页
//
// 本文件仅保留程序入口，业务逻辑已拆分到各模块：
//   models/        —— 数据模型（画幅枚举等）
//   adjustments/   —— 调节工具（颜色矩阵等）
//   filters/       —— 滤镜数据
//   widgets/       —— UI 组件（相机预览、控制面板、按钮、滑条等）
//   pages/         —— 页面（相机首页、拍照预览页）
// ============================================================

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pages/camera_home_page.dart';

// 来源：自己定义（Dart 程序入口）
Future<void> main() async {
  // Flutter 引擎初始化（确保异步插件能正常工作）
  WidgetsFlutterBinding.ensureInitialized();

  // 显式启用 edge-to-edge 模式：
  //   让 MediaQuery.padding.bottom 正确反映系统导航栏高度
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.edgeToEdge,
    overlays: SystemUiOverlay.values,
  );
  // 设置竖屏锁定（相机 app 常见做法）
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // 获取设备上所有可用的摄像头（前置 + 后置）
  final cameras = await availableCameras();

  runApp(OddCamApp(cameras: cameras));
}

class OddCamApp extends StatelessWidget {
  final List<CameraDescription> cameras;

  const OddCamApp({super.key, required this.cameras});

  // 来源：重写 StatelessWidget.build（Flutter SDK Widget 基类）
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OddCam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.grey),
        useMaterial3: true,
      ),
      home: CameraHomePage(cameras: cameras),
    );
  }
}
