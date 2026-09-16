// ============================================================
// 拍照预览页面：显示刚拍的照片，提供"重拍"和"保存"按钮
// 来源：自己定义
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';

/// 拍照预览页面
class PicturePreviewPage extends StatelessWidget {
  final String imagePath;

  const PicturePreviewPage({super.key, required this.imagePath});

  // 来源：重写 StatelessWidget.build（Flutter SDK Widget 基类）
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 全屏显示照片
          Image.file(File(imagePath), fit: BoxFit.cover),
          // 底部操作按钮
          Positioned(
            bottom: 60,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 重拍
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 30,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('重拍'),
                ),
                // 保存（目前只保留在临时目录，后续可接入相册保存）
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 30,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onPressed: () {
                    _showToast(context, '已保存: $imagePath');
                    Navigator.of(context).pop();
                  },
                  child: const Text('保存'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 来源：自己定义
  void _showToast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
