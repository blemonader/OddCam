import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:odd_cam/adjustments/distortion.dart';
import 'package:odd_cam/filters/filter_data.dart';
import 'package:odd_cam/models/aspect_ratio_mode.dart';
import 'package:odd_cam/models/odd_effect.dart';
import 'package:odd_cam/pages/consent.dart';
import 'package:odd_cam/services/image_processor.dart';
import 'package:odd_cam/widgets/camera_preview_area.dart';
import 'widget_test.dart' show config;

class FakeController extends CameraController {
  FakeController()
    : super(
        const CameraDescription(
          name: 'test',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 90,
        ),
        ResolutionPreset.high,
        enableAudio: false,
      ) {
    value = value.copyWith(
      isInitialized: true,
      previewSize: const Size(640, 480),
    );
  }
  @override
  Widget buildPreview() => const ColoredBox(color: Colors.indigo);
}

void main() {
  testWidgets('滑条过零保持同一个相机预览节点', (tester) async {
    final key = GlobalKey();
    final controller = FakeController();
    Future<void> show(double v) => tester.pumpWidget(
      MaterialApp(
        home: CameraPreviewArea(
          controller: controller,
          aspectMode: AspectRatioMode.full,
          brightness: 0,
          contrast: 0,
          saturation: 100,
          hue: 0,
          blur: v,
          effect: OddEffect.off,
          threshold: 50,
          frameKey: key,
          program: null,
          distortion: null,
          dials: {Dial.wave: v},
        ),
      ),
    );
    await show(0);
    final original = tester.element(find.byType(CameraPreview));
    for (final v in [0.1, 1.0, 0.0]) {
      await show(v);
      expect(tester.element(find.byType(CameraPreview)), same(original));
    }
  });
  testWidgets('拒绝后仍可查看政策，不启动相机', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ConsentGate(directory: () async => throw Exception('no data')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('暂不同意'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未启用相机'), findsOneWidget);
    expect(find.byType(CameraPreview), findsNothing);
    await tester.tap(find.text('隐私政策'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
  });
  final input = img.Image(width: 96, height: 128);
  for (final p in input) {
    p.setRgb(p.x * 2, p.y * 2, (p.x * 7 + p.y * 9) % 255);
  }
  test('坏磁带提供独立矩阵与撕裂带', () {
    final tape = demoFilters.singleWhere((f) => f.name == '坏磁带');
    expect(tape.matrix, isNot(demoFilters.first.matrix));
    expect(tape.dials[Dial.tear], greaterThan(0));
    final torn = distort(input, {Dial.tear: 100});
    expect(torn.getPixel(20, 8).r, greaterThan(input.getPixel(20, 8).r));
    expect(torn.getPixel(20, 15).r, lessThan(input.getPixel(20, 15).r));
  });
  for (final effect in OddEffect.values.skip(8)) {
    test('${effect.label} 改变采样且处理边界', () {
      final out = img.Image.from(input);
      ImageProcessor.applyEffect(out, config(effect));
      expect(out.getBytes(), isNot(orderedEquals(input.getBytes())));
      ImageProcessor.applyEffect(
        img.Image(width: 1, height: 1),
        config(effect),
      );
    });
  }
}
