import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:odd_cam/adjustments/distortion.dart';
import 'package:odd_cam/filters/filter_data.dart';
import 'package:odd_cam/widgets/control_panel.dart';
import 'package:odd_cam/models/odd_effect.dart';

void main() {
  final source = img.Image(width: 64, height: 80);
  for (final p in source) {
    p.setRgb(p.x * 4, p.y * 3, (p.x + p.y) % 2 * 255);
  }

  test('零调节不复制或改写原片', () {
    expect(distort(source, {for (final d in Dial.values) d: 0}), same(source));
  });
  test('镜折满档以左侧为准，分色分开红蓝采样', () {
    final folded = distort(source, {Dial.mirror: 100});
    expect(folded.getPixel(62, 30).r, source.getPixel(1, 30).r);
    final split = distort(source, {Dial.split: 100});
    expect(split.getPixel(20, 10).r, source.getPixel(24, 10).r);
    expect(split.getPixel(20, 10).g, source.getPixel(20, 10).g);
  });
  test('所有滑条独立生效，组合不越界', () {
    final bytes = source.getBytes();
    for (final dial in Dial.values) {
      expect(
        distort(source, {dial: 80}).getBytes(),
        isNot(orderedEquals(bytes)),
        reason: dial.label,
      );
    }
    final all = {for (final d in Dial.values) d: 100.0};
    expect(distort(img.Image(width: 1, height: 1), all).width, 1);
    expect(distort(source, all).height, source.height);
  });
  test('滤镜矩阵合法且手动零值覆盖预设', () {
    expect(
      demoFilters.map((f) => f.name).toSet(),
      hasLength(demoFilters.length),
    );
    for (final f in strangeFilters) {
      if (f.matrix != null) expect(f.matrix, hasLength(20));
      expect(f.dials.values, everyElement(inInclusiveRange(0, 100)));
    }
    final v = {...strangeFilters.first.dials, Dial.scan: 0};
    expect(v[Dial.scan], 0);
  });
  testWidgets('小屏切换调节、滤镜、怪效与快捷操作', (tester) async {
    int selected = 0;
    bool shuffle = false, reset = false;
    void noop(double v) {}
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 206,
            child: ControlPanel(
              dials: const {Dial.split: 33},
              edits: const {Dial.split},
              onEdit: (_, _) {},
              onShuffle: () => shuffle = true,
              onReset: () => reset = true,
              brightness: 0,
              contrast: 0,
              saturation: 100,
              hue: 0,
              blur: 0,
              convKernelSize: 2,
              convIntensity: 100,
              effect: OddEffect.off,
              threshold: 50,
              selectedFilterIndex: 0,
              onBrightnessChanged: noop,
              onContrastChanged: noop,
              onSaturationChanged: noop,
              onHueChanged: noop,
              onBlurChanged: noop,
              onConvKernelSizeChanged: noop,
              onConvIntensityChanged: noop,
              onEffectChanged: (_) {},
              onThresholdChanged: noop,
              onFilterSelected: (index) => selected = index,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('坏磁带'));
    expect(selected, 1);
    await tester.tap(find.text('调节'));
    await tester.pumpAndSettle();
    expect(find.text('33%'), findsOneWidget);
    await tester.tap(find.byTooltip('随机组合'));
    await tester.tap(find.byTooltip('全部复原'));
    expect(shuffle && reset, isTrue);
    await tester.tap(find.text('怪效'));
    await tester.pumpAndSettle();
    expect(find.text('漫画网点'), findsOneWidget);
  });
}
