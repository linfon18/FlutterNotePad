#version 460 core
#include <flutter/runtime_effect.glsl>

out vec4 fragColor;

// 前两个 uniform 由引擎自动注入：输入纹理尺寸与内容
uniform vec2 u_size;
uniform sampler2D u_texture;

// 自定义参数（由 GlassPanel 设置）
uniform float u_radius;     // 圆角半径 / 短边，0..0.5
uniform float u_refraction; // 边缘透镜折射强度
uniform float u_chroma;     // 边缘色散强度
uniform float u_rim;        // 边缘镜面高光强度

float sdRoundedBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec2 sampleUv(vec2 uv) {
  vec2 clamped = clamp(uv, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  clamped.y = 1.0 - clamped.y;
#endif
  return clamped;
}

void main() {
  vec2 size = max(u_size, vec2(1.0));
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / size;
  vec2 p = frag - size * 0.5;
  vec2 halfSize = size * 0.5;
  float minSide = min(size.x, size.y);
  float radius = clamp(u_radius, 0.0, 0.5) * minSide;

  float d = sdRoundedBox(p, halfSize, radius);
  // 0 在玻璃边缘，1 在内部；边缘厚度带约占短边 24%
  float edgeDist = clamp(-d / max(minSide * 0.24, 1.0), 0.0, 1.0);
  float rim = pow(1.0 - edgeDist, 2.4);

  // SDF 数值梯度作为外向法线，用于边缘透镜弯曲与高光方向
  vec2 eps = vec2(1.0, 0.0);
  vec2 grad = vec2(
    sdRoundedBox(p + eps.xy, halfSize, radius) -
        sdRoundedBox(p - eps.xy, halfSize, radius),
    sdRoundedBox(p + eps.yx, halfSize, radius) -
        sdRoundedBox(p - eps.yx, halfSize, radius)
  );
  vec2 normalDir = grad / max(length(grad), 0.0001);

  vec2 aspect = vec2(1.0, size.x / max(size.y, 1.0));
  // 边缘折射：越靠近玻璃边缘，采样偏移越大，模拟凸透镜边缘压缩/弯曲
  vec2 refractOffset =
      normalDir * (rim * u_refraction * 0.032) * aspect;
  vec2 baseUv = uv + refractOffset;

  // 色散：边缘处 R/B 通道按法线方向错位采样
  vec2 dispersion = normalDir * (rim * u_chroma * 0.0075) * aspect;
  vec3 refracted;
  refracted.r = texture(u_texture, sampleUv(baseUv + dispersion)).r;
  refracted.g = texture(u_texture, sampleUv(baseUv)).g;
  refracted.b = texture(u_texture, sampleUv(baseUv - dispersion)).b;

  // 玻璃边缘菲涅尔高光：左上方受光更亮
  vec2 lightDir = normalize(vec2(-0.6, -0.8));
  float fresnel = pow(rim, 1.7) * max(dot(normalDir, lightDir), 0.0);
  vec3 highlight = vec3(1.0, 0.995, 0.985) * (fresnel * u_rim * 0.55);

  // 边缘轻微厚度压暗 + 内沿提亮，让玻璃看起来有实体厚度
  vec3 color = refracted * (1.0 - rim * 0.055);
  color += highlight;
  color += vec3(1.0) * (pow(rim, 3.2) * u_rim * 0.16);

  fragColor = vec4(clamp(color, vec3(0.0), vec3(1.0)), 1.0);
}
