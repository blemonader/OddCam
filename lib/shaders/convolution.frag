#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform float radius;
uniform float strength;
uniform float effect;
uniform float threshold;
uniform sampler2D child;
out vec4 fragColor;

vec3 sampleAt(vec2 uv) {
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(child, clamp(uv, 0.5 / size, 1.0 - 0.5 / size)).rgb;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / size;
  vec3 c = sampleAt(uv);
  float y = dot(c, vec3(0.299, 0.587, 0.114));
  vec3 result;
  float side=min(size.x,size.y);
  vec2 p=(uv-0.5)*size/side;
  float r0=length(p);
  if(effect>14.5){
    float stripe=fract((uv.x*size.x+uv.y*size.y)*72.0/side);
    result=vec3(1.0-step(y,stripe));
  } else if(effect>13.5){
    vec2 cell=fract(uv*size*90.0/side);
    float sub=floor(cell.x*3.0);
    result=c*(1.0-step(0.86,cell.y))*(1.0-step(vec3(0.5),abs(vec3(0.0,1.0,2.0)-sub)));
  } else if(effect>12.5){
    result=sampleAt(uv+vec2(0.12*sin(floor(uv.y*20.0)*2.3),(0.5-fract(uv.y*20.0))*0.045));
  } else if(effect>11.5){
    result=sampleAt(0.5+(uv-0.5)*(1.0+0.13*sin(r0*83.0)));
  } else if(effect>10.5){
    result=sampleAt(uv+vec2((0.5-fract(uv.x*14.0))*0.115,sin(floor(uv.x*14.0)*5.0)*0.075));
  } else if(effect>9.5){
    result=sampleAt(1.0-abs(mod(uv*3.0,2.0)-1.0));
  } else if(effect>8.5){
    result=sampleAt(0.5+(uv-0.5)*(0.28+0.72*min(1.0,r0*2.0)));
  } else if(effect>7.5){
    float a=abs(mod(atan(p.y,p.x+0.000001)+0.52359878,1.04719755)-0.52359878);
    float folded=0.48-abs(mod(r0,0.96)-0.48);
    result=sampleAt(0.5+folded*vec2(cos(a),sin(a))*side/size);
  } else if (effect < 1.5) {
    result = vec3(step(threshold, y));
  } else if (effect > 6.5) {
    result = 0.5+0.5*cos(6.2831853*(2.0*y+vec3(0.0,0.33333333,0.66666667)));
  } else if (effect > 5.5) {
    result = vec3(1.0-step(0.105,abs(fract(y*10.0+0.5)-0.5)));
  } else if (effect > 4.5) {
    vec2 q = fract(FlutterFragCoord().xy*68.0/min(size.x,size.y))-0.5;
    result = vec3(1.0-step(y*0.42,dot(q,q)));
  } else if (effect > 3.5) {
    result = clamp(1.5 - abs(4.0*y - vec3(3.0,2.0,1.0)),0.0,1.0);
  } else {
    vec2 x = vec2(radius / size.x, 0.0);
    vec2 d = vec2(0.0, radius / size.y);
    vec3 tl = sampleAt(uv-x-d), t = sampleAt(uv-d), tr = sampleAt(uv+x-d);
    vec3 l = sampleAt(uv-x), r = sampleAt(uv+x);
    vec3 bl = sampleAt(uv-x+d), b = sampleAt(uv+d), br = sampleAt(uv+x+d);
    if (effect < 2.5) {
      result = 0.5 + 0.5 * (r+b+br-tl-t-l);
    } else {
      vec3 gx = tr+2.0*r+br-tl-2.0*l-bl;
      vec3 gy = bl+2.0*b+br-tl-2.0*t-tr;
      result = sqrt(gx*gx+gy*gy);
    }
  }
  fragColor = vec4(mix(c,clamp(result,0.0,1.0),strength),1.0);
}
