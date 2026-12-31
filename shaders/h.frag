#include <flutter/runtime_effect.glsl>
precision highp float;
// Logodaki H: üst kısmı boş cam, alt kısmı sıvı dolu. Yüzey eğimi h_map dokusundan okunur.
uniform vec2 uSize;
uniform float uTime;
uniform float uLevel;   // 0 boş, 1 dolu
uniform vec2 uTilt;     // parmak ya da sayfa hareketi
uniform float uDark;
uniform float uWave;    // 0 durgun, 1 dalgalı
uniform sampler2D uMap; // r,g: eğim (kenarı Path çizer)
out vec4 frag;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 m = texture(uMap, uv);
  vec2 n = (m.rg - .5) * 2.;
  vec2 q = uv - .5;
  float swell = sin(uv.x * 5.5 + uTime * 1.1 + uTilt.x * 3.) * .011 + sin(uv.x * 11. - uTime * 1.7) * .005;
  swell *= uWave;
  float line = mix(.965, .035, clamp(uLevel, 0., 1.)) + swell + q.x * uTilt.x * .16;
  float px = 1.6 / uSize.y;
  float full = smoothstep(line - px, line + px, uv.y);

  // Sıvı: logonun ışığı (sol üst parlak, sağ alt derin)
  float lit = .60 + dot(n, normalize(vec2(-.75, -.66) + uTilt * .5)) * .46 - (q.x * .62 + q.y * .40);
  lit += sin(uv.x * 3.1 + uv.y * 4.3 + uTime * .35 + n.x * 1.4) * .035;
  vec3 deep = vec3(.36, .39, .80), mid = vec3(.706, .737, .98), hi = vec3(.975, .975, 1.);
  vec3 liquid = mix(deep, mid, smoothstep(.06, .66, lit));
  liquid = mix(liquid, hi, smoothstep(.60, 1.0, lit));
  float edge = clamp(dot(n, vec2(.62, .78)), 0., 1.);
  liquid = mix(liquid, vec3(.27, .29, .72), edge * edge * .55);
  float skin = exp(-pow((uv.y - line) * uSize.y / 5., 2.));
  liquid = mix(liquid, hi, skin * .55 * full);

  // Boş cam
  float rim = smoothstep(.12, .85, length(n));
  vec3 glass = mix(vec3(.035, .075, .27), vec3(.075, .125, .39), uDark);
  glass += vec3(.20, .24, .55) * rim * (.35 + .65 * clamp(dot(n, vec2(-.6, -.7)), 0., 1.));
  glass += vec3(.35, .40, .85) * exp(-pow((line - uv.y) * 13., 2.)) * .18;

  vec3 c = mix(glass, liquid, full);
  frag = vec4(c, 1.);
}
