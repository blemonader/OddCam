// ============================================================
// 拍照预览页面
// 来源：自己定义
//
// 改造说明：
//   - StatelessWidget → StatefulWidget（需要在 initState 异步处理图片）
//   - 接收 ProcessConfig 而非 imagePath（带全部滤镜/卷积参数）
//   - initState 调 ImageProcessor.process() 在 isolate 中处理原图
//   - 处理中显示 CircularProgressIndicator（避免用户以为卡死）
//   - 处理完用 Image.memory 显示带效果的结果
//   - "保存"按钮把处理后的字节写入应用文档目录
// ============================================================

import 'dart:io';
import '../services/gallery.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../services/image_processor.dart';

/// 拍照预览页面（处理+显示+保存）
class PicturePreviewPage extends StatefulWidget {
  // 拍照处理配置：包含原图路径和全部滤镜/卷积参数
  final ProcessConfig config;

  const PicturePreviewPage({super.key, required this.config});

  // 来源：重写 State.createState（Flutter SDK StatefulWidget 基类）
  @override
  State<PicturePreviewPage> createState() => _PicturePreviewPageState();
}

class _PicturePreviewPageState extends State<PicturePreviewPage> {
  // 处理后的 JPG 字节（null = 正在处理中）
  Uint8List? _processedBytes;

  // 处理过程的错误信息（null = 未出错）
  String? _error;

  // 来源：重写 State.initState（Flutter SDK State 基类）
  @override
  void initState() {
    super.initState();
    _processImage(); // 异步处理图片
  }

  // 来源：自己定义
  // 在 isolate 中处理原图，应用全部滤镜/卷积
  Future<void> _processImage() async {
    try {
      final bytes = await ImageProcessor.process(widget.config);
      if (mounted) {
        setState(() => _processedBytes = bytes);
      }
    } catch (e) {
      debugPrint('图片处理失败: $e');
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      // The camera plugin owns a temporary capture, not a gallery original.
      try {
        await File(widget.config.srcPath).delete();
      } on FileSystemException {
        debugPrint('原片缓存清理失败');
      }
    }
  }

  // 来源：重写 State.build（Flutter SDK State 基类）
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 主内容区：根据状态切换"处理中"/"处理完显示"/"出错"
          _buildContent(),
          const Positioned(
            top: 32,
            left: 12,
            child: BackButton(color: Colors.white),
          ),
          // 底部操作按钮（只在处理完成后显示）
          if (_processedBytes != null)
            Positioned(
              bottom: 60,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // 重拍：返回相机页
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
                  // 保存：把处理后的 JPG 写入应用文档目录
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
                    onPressed: _saveToDisk,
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
  // 根据状态显示对应内容（处理中/完成/出错）
  Widget _buildContent() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '处理失败：$_error',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_processedBytes == null) {
      // 处理中：显示进度指示器
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 16),
            Text(
              '处理中...',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      );
    }

    // 处理完：显示带效果的图片
    return Image.memory(_processedBytes!, fit: BoxFit.contain);
  }

  // 来源：自己定义
  // 把处理后的 JPG 字节保存到应用文档目录
  Future<void> _saveToDisk() async {
    if (_processedBytes == null) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final filename = 'IMG_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final path = '${dir.path}/$filename';
      final file = File(path);
      await file.writeAsBytes(_processedBytes!);
      final location = await publishCapture(path);
      if (mounted) {
        _showToast('已保存: $location');
        Navigator.of(context).pop();
      }
    } catch (e) {
      debugPrint('保存失败: $e');
      if (mounted) {
        _showToast('保存失败: $e');
      }
    }
  }

  // 来源：自己定义
  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }
}
