#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform float splitAmount;
uniform float wave;
uniform float twist;
uniform float mirrorAmount;
uniform float ghost;
uniform float blocks;
uniform float scan;
uniform float solar;
uniform float levels;
uniform float tunnel;
uniform float tear;
uniform sampler2D child;
out vec4 fragColor;

vec3 readPixel(vec2 p) {
  vec2 uv = clamp(p, vec2(0.5), size-0.5)/size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(child,uv).rgb;
}

void main() {
  float side = min(size.x,size.y);
  vec2 p = FlutterFragCoord().xy;
  float v = p.y / size.y;
  p -= size*0.5;
  float r = length(p)/side;
  if (twist>0.0 && r<0.6) {
    float k = 1.0-r/0.6;
    float a = twist*5.0*k*k;
    p = mat2(cos(a),sin(a),-sin(a),cos(a))*p;
  }
  float seam = size.x*0.5*(1.0-mirrorAmount);
  if (p.x>seam) p.x=2.0*seam-p.x;
  p += size*0.5;
  float band=floor(v*37.0);
  float jump=mod(band,11.0)==2.0 ? 0.125 : (mod(band,7.0)==4.0 ? -0.085 : 0.01*sin(band*3.1));
  p.x += side*(wave*0.09*sin(v*44.0)+tear*jump);
  float block = blocks*side*0.075;
  if (block>1.0) p=(floor(p/block)+0.5)*block;
  vec3 c = readPixel(p);
  if (splitAmount>0.0) {
    vec2 delta = vec2(splitAmount*side*0.055,0.0);
    c.r=readPixel(p+delta).r;
    c.b=readPixel(p-delta).b;
  }
  if (ghost>0.0) c=mix(c,readPixel(p-vec2(side*0.12,0.0)),ghost*0.5);
  c=mix(c,1.0-abs(2.0*c-1.0),solar);
  float steps=1.0+floor(15.0*(1.0-levels)*(1.0-levels)+0.5);
  if (steps<16.0) c=floor(c*steps+0.5)/steps;
  c*=1.0-scan*(0.4+0.4*cos(v*804.24772));
  c*=1.0-tunnel*clamp(r*r*3.0,0.0,1.0);
  fragColor=vec4(c,1.0);
}
