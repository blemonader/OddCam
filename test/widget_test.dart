import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:odd_cam/models/odd_effect.dart';
import 'package:odd_cam/services/image_processor.dart';

ProcessConfig config(
  OddEffect effect, {
  double radius = 1,
  double strength = 100,
  double threshold = 50,
}) => ProcessConfig(
  srcPath: '',
  brightness: 0,
  contrast: 0,
  saturation: 100,
  hue: 0,
  blur: 0,
  filterMatrix: null,
  isInverse: false,
  convKernelSize: radius,
  convIntensity: strength,
  effect: effect,
  threshold: threshold,
);

img.Image row(List<int> values) {
  final image = img.Image(width: values.length, height: 1);
  for (final p in image) {
    final v = values[p.x];
    p.setRgb(v, v, v);
  }
  return image;
}

void main() {
  test('二值化按阈值分割，阈值可移动', () {
    final image = row([127, 128, 255]);
    ImageProcessor.applyEffect(image, config(OddEffect.binary));
    expect(image.map((p) => p.r), [0, 255, 255]);
    final dark = row([128]);
    ImageProcessor.applyEffect(dark, config(OddEffect.binary, threshold: 70));
    expect(dark.first.r, 0);
  });
  test('纯色浮雕中灰，边缘为黑，边界不越界', () {
    for (final effect in [OddEffect.emboss, OddEffect.edges]) {
      final image = row([90]);
      ImageProcessor.applyEffect(image, config(effect, radius: 9));
      expect(image.first.r, effect == OddEffect.emboss ? 128 : 0);
    }
  });
  test('采样间距改变边缘响应', () {
    final image = row([0, 0, 0, 255]);
    ImageProcessor.applyEffect(image, config(OddEffect.edges, radius: 2));
    expect(image.getPixel(1, 0).r, 255);
  });
  test('零强度保留原片', () {
    for (final effect in OddEffect.values) {
      final image = row([20, 90]);
      ImageProcessor.applyEffect(image, config(effect, strength: 0));
      expect(image.map((p) => p.r), [20, 90]);
    }
  });
  test('热像将暗部映射到蓝色，亮部映射到红色', () {
    final image = row([0, 255]);
    ImageProcessor.applyEffect(image, config(OddEffect.thermal));
    expect(image.first.b, 128);
    expect(image.last.r, 128);
  });
}
