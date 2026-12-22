import 'dart:math' as math;
import 'package:image/image.dart';

// Uniform order matches distortion.frag. Presets supply defaults, while
// explicit user edits (including zero) take precedence across filter changes.
enum Dial {
  split('分色'),
  wave('波纹'),
  twist('旋涡'),
  mirror('镜折'),
  ghost('重影'),
  blocks('像素块'),
  scan('扫描线'),
  solar('曝光反转'),
  levels('断色'),
  tunnel('隧道'),
  tear('撕裂');

  const Dial(this.label);
  final String label;
}

typedef Dials = Map<Dial, double>;

/// Coordinates are relative to the cropped frame. Use its short edge for
/// displacement so that aspect ratio changes don't stretch the vortex.
Image distort(Image source, Dials values) {
  if (!values.values.any((v) => v > 0)) return source;
  double amount(Dial key) => (values[key] ?? 0) / 100;
  final w = source.width, h = source.height, side = math.min(w, h);
  final split = amount(Dial.split) * side * .055;
  final wave = amount(Dial.wave) * side * .09;
  final twist = amount(Dial.twist) * 5;
  final mirror = amount(Dial.mirror);
  final ghost = amount(Dial.ghost);
  final block = amount(Dial.blocks) * side * .075;
  final scan = amount(Dial.scan);
  final solar = amount(Dial.solar);
  final steps = 1 + (15 * math.pow(1 - amount(Dial.levels), 2)).round();
  final tunnel = amount(Dial.tunnel);
  final tear = amount(Dial.tear) * side;
  final out = Image(width: w, height: h);
  int column(double x) => x.floor().clamp(0, w - 1);
  for (int row = 0; row < h; row++) {
    final v = (row + .5) / h;
    // Deterministic tracking bands, also used in distortion.frag.
    final band = (v * 37).floor();
    final jump = band % 11 == 2
        ? .125
        : band % 7 == 4
        ? -.085
        : .01 * math.sin(band * 3.1);
    final ripple = wave * math.sin(v * 44) + tear * jump;
    final line = 1 - scan * (.4 + .4 * math.cos(v * 2 * math.pi * 128));
    for (int col = 0; col < w; col++) {
      double x = col + .5 - w * .5, y = row + .5 - h * .5;
      final r = math.sqrt(x * x + y * y) / side;
      if (twist != 0 && r < .6) {
        final angle = twist * (1 - r / .6) * (1 - r / .6);
        final c = math.cos(angle), s = math.sin(angle);
        final dx = c * x - s * y;
        y = s * x + c * y;
        x = dx;
      }
      // Fold a strip inward from the right. At 100% the left half is reflected.
      final seam = w * .5 * (1 - mirror);
      if (x > seam) x = 2 * seam - x;
      x += w * .5 + ripple;
      y += h * .5;
      if (block > 1) {
        x = ((x / block).floor() + .5) * block;
        y = ((y / block).floor() + .5) * block;
      }
      final sy = y.floor().clamp(0, h - 1);
      final center = source.getPixel(column(x), sy);
      final echo = ghost > 0
          ? source.getPixel(column(x - side * .12), sy)
          : center;
      final shade = line * (1 - tunnel * (r * r * 3).clamp(0, 1));
      int tone(num a, num b) {
        var t = (a + (b - a) * ghost * .5) / 255;
        t += solar * (1 - (2 * t - 1).abs() - t);
        if (steps < 16) t = (t * steps).round() / steps;
        return (255 * t * shade).round().clamp(0, 255);
      }

      out.setPixelRgb(
        col,
        row,
        tone(
          split > 0 ? source.getPixel(column(x + split), sy).r : center.r,
          echo.r,
        ),
        tone(center.g, echo.g),
        tone(
          split > 0 ? source.getPixel(column(x - split), sy).b : center.b,
          echo.b,
        ),
      );
    }
  }
  return out;
}
