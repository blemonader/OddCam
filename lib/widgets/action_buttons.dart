// ============================================================
// 操作按钮组件：闪光灯、拍照、切换摄像头、画幅切换
// 来源：自己定义
// ============================================================

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/aspect_ratio_mode.dart';

/// 闪光灯按钮
class FlashButton extends StatelessWidget {
  final FlashMode flashMode;
  final VoidCallback onPressed;

  const FlashButton({
    super.key,
    required this.flashMode,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final icon = switch (flashMode) {
      FlashMode.off => Icons.flash_off,
      FlashMode.auto => Icons.flash_auto,
      FlashMode.always => Icons.flash_on,
      _ => Icons.flash_off,
    };
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, size: 28),
    );
  }
}

/// 拍照按钮（圆形，白色外圈 + 白色内圆）
class ShutterButton extends StatelessWidget {
  final bool isTakingPicture;
  final VoidCallback onPressed;

  const ShutterButton({
    super.key,
    required this.isTakingPicture,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isTakingPicture ? null : onPressed,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: Container(
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isTakingPicture ? Colors.grey : Colors.white,
          ),
        ),
      ),
    );
  }
}

/// 切换前后摄像头按钮
class SwitchCameraButton extends StatelessWidget {
  final VoidCallback onPressed;

  const SwitchCameraButton({
    super.key,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: const Icon(Icons.flip_camera_ios, color: Colors.white, size: 28),
    );
  }
}

/// 画幅切换按钮（显示当前比例文字，点击循环切换）
class AspectRatioButton extends StatelessWidget {
  final AspectRatioMode aspectMode;
  final VoidCallback onPressed;

  const AspectRatioButton({
    super.key,
    required this.aspectMode,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black38,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24, width: 1),
        ),
        child: Text(
          aspectMode.label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
