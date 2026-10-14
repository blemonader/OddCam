# 照片滤镜 CPU 后处理实现计划

## Context（为什么做这个）

OddCam 的相机预览已有完整的 GPU 实时滤镜链：颜色矩阵（ColorFiltered）、反色（ColorFilter.mode + BlendMode.difference）、高斯模糊（ImageFiltered+blur）、卷积着色器（ImageFiltered+shader，3x3 浮雕/Sobel）。但 `takePicture()` 拿到的是原始 JPG，预览里的所有滤镜和卷积都没进照片——预览看一个样，拍出来是另一张原图。

用户已确认要"CPU 原图处理"：保留相机原生分辨率（4000+ 像素），拍下原图后用同样算法在 CPU 上重新处理一遍，输出高分辨率带滤镜的结果。

## 方案概览

引入 `image` 包（Dart 纯实现，可跑 isolate），新建 `lib/services/image_processor.dart` 做全流程 CPU 处理。滤镜/卷积算法 1:1 对齐预览端的 GPU 实现（复用 `color_matrix.dart` 的矩阵合并函数、复用 `convolution.frag` 的卷积核定义）。处理在 isolate 内执行，避免大图（12M 像素 × 9 邻域采样）卡 UI。

## 依赖与文件变更

### pubspec.yaml
dependencies 添加 `image: ^4.5.0`（最新稳定版，内置 JPG 解码/编码/gaussianBlur，纯 Dart 可在 isolate 运行）。

### 新建 lib/services/image_processor.dart

```dart
class ProcessConfig {
  final String srcPath;
  final double brightness, contrast, saturation, hue, blur;
  final List<double>? filterMatrix;       // 滤镜的 4x5 矩阵（null = 用混合模式）
  final Color? blendColor;               // 反色滤镜：white
  final BlendMode? blendMode;            // 反色滤镜：BlendMode.difference
  final double convKernelSize;           // 0 = 无卷积
  final double convIntensity;           // 0~100
  final double convType;                // 0=浮雕 1=Sobel
}

class ImageProcessor {
  static Future<Uint8List> process(ProcessConfig c) => compute(_run, c);
  static Uint8List _run(ProcessConfig c) {
    // 1. decodeJpg(srcPath)
    // 2. blur > 0 时：gaussianBlur(img, radius:(blur/10).round())
    // 3. 颜色矩阵：buildColorMatrix(...) 参数矩阵；若 filterMatrix!=null 用 multiplyColorMatrices(filter, param) 合并；每像素 r'=clamp(r*m[0]+g*m[1]+b*m[2]+a*m[3]+m[4]*255, 0, 255)
    // 4. 反色分支（filterMatrix==null && blendColor!=null && blendMode==BlendMode.difference）：r'=255-r，GBA 同
    // 5. 卷积（convKernelSize>0）：3x3 邻域采样（边界 clamp）
    //    - 浮雕(type=0)：result=-tl-t-l+c+r+b+br；result=result*0.5+0.5
    //    - Sobel(type=1)：gx=-tl-2l-bl+tr+2r+br；gy=-tl-2t-tr+bl+2b+br；result=sqrt(gx²+gy²)
    //    - 混合：final=c*(1-k)+result*k，k=convIntensity/100
    // 6. encodeJpg(img)
  }
}
```

### lib/pages/picture_preview_page.dart（StatelessWidget → StatefulWidget）

- 构造参数由 `String imagePath` 改为 `ProcessConfig config`
- `initState` 调 `ImageProcessor.process(config)`，期间显示 `CircularProgressIndicator`（带"处理中..."文字）
- 完成后用 `Image.memory(bytes)` 显示处理结果
- "保存"按钮：写 `bytes` 到 `(await getApplicationDocumentsDirectory()).path/IMG_${DateTime.now().millisecondsSinceEpoch}.jpg`，弹 SnackBar 返回完整路径
- "重拍"按钮：`Navigator.pop` 返回相机页

### lib/pages/camera_home_page.dart（_takePicture，L168-197）

- 复制 XFile 到临时路径后，构造 `ProcessConfig`：
  - 填入 5 个参数字段：`_brightness/_contrast/_saturation/_hue/_blur`
  - 从 `demoFilters[_selectedFilterIndex]` 取 `matrix/blendColor/blendMode`
  - 填入 3 个卷积字段：`_convKernelSize/_convIntensity/_convType`
- push `PicturePreviewPage(config: ...)` 而非 `PicturePreviewPage(imagePath: ...)`

## 复用清单（不要重写）

| 复用项 | 位置 | 用途 |
|---|---|---|
| `buildColorMatrix` | lib/adjustments/color_matrix.dart | 生成参数矩阵 |
| `multiplyColorMatrices` | lib/adjustments/color_matrix.dart | 合并滤镜矩阵与参数矩阵（与 GPU 路径同语义）|
| `demoFilters` + `FilterItem` | lib/filters/filter_data.dart | 取当前选中滤镜的 matrix/blendColor/blendMode |
| 卷积核定义 | lib/shaders/convolution.frag（注释）| CPU 卷积算法对照基准 |

## 流水线顺序（必须与预览一致）

参考 camera_preview_area.dart L218-271 的 `_applyLiveEffects` + L281 卷积外层：

```
blur → 颜色矩阵（或反色）→ 卷积
```

GPU 端是"嵌套包裹"（内层先画，外层后处理）；CPU 端顺序应用，等价语义。

## isolate 策略

`compute(_run, config)` 在 isolate 内完成 decodeJpg → 全流程处理 → encodeJpg。4000×3000 全开（blur+矩阵+卷积）预计 1-3s，必须后台跑。主线程只接 `Uint8List` 结果。注意 `Color`/`BlendMode` 是 Flutter 类，isolate 不能直接传，构造 `ProcessConfig` 时转成 `int blendColorValue` + `String blendModeName`（或仅支持 BlendMode.difference 一种，简化）。

## 验证步骤

1. **零效果基准**：选"原片"+ 所有参数 0，输出与原图像素 diff ≤ 1（JPG 重编码误差）
2. **反色滤镜**：选"反色"，CPU 输出像素 = 255 - 原图
3. **参数组合**：亮度 +50、对比度 +30、滤镜"暖调"，与预览视觉一致
4. **卷积**：浮雕 + 强度 100，边缘位置与预览对齐
5. **大图性能**：4000×3000 全开，UI 不卡顿，5 秒内出图，进度指示器正常显示
6. **保存**：点"保存"后到系统相册应用目录确认文件存在，可打开
