// ============================================================
// 卷积效果片段着色器（浮雕 / Sobel 边缘检测）
// 来源：自己定义
//
// 该着色器用于 Flutter 的 ImageFiltered + ImageFilter.shader，
// 对相机预览画面进行卷积运算，实现浮雕或边缘检测效果。
//
// uniforms 说明（由 Flutter 端通过 FragmentShader 设置）：
//   child      —— 输入纹理（ImageFiltered 自动绑定的子组件渲染结果）
//   size       —— 画布像素尺寸（用于计算纹素大小）
//   uKernel    —— 卷积核大小（0 = 无效果，>0 = 启用卷积）
//   uIntensity —— 效果强度（0~1，与原图混合）
//   uType      —— 卷积类型（0 = 浮雕 Emboss，1 = Sobel 边缘检测）
// ============================================================

// Flutter 运行时效果头文件，提供 FlutterFragCoord() 等函数
// 注意：不要加 #version 和 precision，由 include 自动处理
#include <flutter/runtime_effect.glsl>

// ---- uniforms：由 Flutter 端传入 ----
uniform sampler2D child; // 输入纹理
uniform vec2 size;       // 画布尺寸（像素）
uniform float uKernel;   // 核大小（0 = 无效果）
uniform float uIntensity; // 强度 0~1
uniform float uType;     // 类型（0=浮雕 1=边缘检测）

// 片元输出颜色
out vec4 fragColor;

/// 主函数：对每个像素执行卷积
void main() {
  // 当前像素的 UV 坐标（0~1）
  // FlutterFragCoord() 返回当前片元在画布上的像素坐标（左下角为原点）
  vec2 uv = FlutterFragCoord().xy / size;

  // ---- 核大小为 0 → 直接输出原图，不做任何处理 ----
  if (uKernel < 0.5) {
    fragColor = texture(child, uv);
    return;
  }

  // 单个纹素（texel）的 UV 尺寸 = 1 / 画布像素尺寸
  vec2 texel = 1.0 / size;

  // ---- 采样 3x3 邻域的 9 个像素 ----
  // 命名规则：t=top, b=bottom, l=left, r=right, c=center
  vec4 c  = texture(child, uv);
  vec4 tl = texture(child, uv + texel * vec2(-1.0, -1.0));
  vec4 t  = texture(child, uv + texel * vec2( 0.0, -1.0));
  vec4 tr = texture(child, uv + texel * vec2( 1.0, -1.0));
  vec4 l  = texture(child, uv + texel * vec2(-1.0,  0.0));
  vec4 r  = texture(child, uv + texel * vec2( 1.0,  0.0));
  vec4 bl = texture(child, uv + texel * vec2(-1.0,  1.0));
  vec4 b  = texture(child, uv + texel * vec2( 0.0,  1.0));
  vec4 br = texture(child, uv + texel * vec2( 1.0,  1.0));

  // 卷积结果
  vec4 result;

  if (uType < 0.5) {
    // ========== 浮雕（Emboss）==========
    // 浮雕核（光源从左上照射）：
    //   [-1, -1,  0]
    //   [-1,  1,  1]
    //   [ 0,  1,  1]
    // 原理：突出左上→右下方向的边缘差异，产生凹凸立体感。
    result = -tl - t - l + c + r + b + br;
    // 浮雕输出范围约 -1~1，加 0.5 偏移并缩放到 0~1，让中灰色作为基底
    result = result * 0.5 + 0.5;
  } else {
    // ========== Sobel 边缘检测 ==========
    // 水平梯度 Gx 核：
    //   [-1, 0, 1]
    //   [-2, 0, 2]
    //   [-1, 0, 1]
    vec4 gx = -tl - 2.0 * l - bl + tr + 2.0 * r + br;
    // 垂直梯度 Gy 核：
    //   [-1, -2, -1]
    //   [ 0,  0,  0]
    //   [ 1,  2,  1]
    vec4 gy = -tl - 2.0 * t - tr + bl + 2.0 * b + br;
    // 梯度幅值 = sqrt(Gx² + Gy²)，边缘越明显幅值越大
    result = sqrt(gx * gx + gy * gy);
  }

  // ---- 强度混合：原图 与 卷积结果 按 uIntensity 线性混合 ----
  // mix(a, b, t) = a * (1-t) + b * t
  fragColor = mix(c, result, uIntensity);
}
