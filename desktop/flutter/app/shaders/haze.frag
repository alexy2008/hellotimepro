#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 size;
uniform float time;
uniform float dark;
out vec4 fragColor;
void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 uv = px / size;
  float a=exp(-3.8*length((uv-vec2(.18+.14*sin(time),.08))*vec2(1.,.85)));
  float b=exp(-3.*length(uv-vec2(.92,.72+.12*cos(time))));
  float grain=fract(sin(dot(mod(px,512.),vec2(12.9898,78.233)))*4375.5453)-.5;
  vec3 base=mix(vec3(.965,.941,.90),vec3(.079,.067,.052),dark);
  vec3 haze=mix(base,vec3(.90,.60,.23),a*mix(.23,.21,dark));
  haze=mix(haze,vec3(.36,.48,.85),b*.18);
  fragColor=vec4(haze+grain*.018,1.);
}