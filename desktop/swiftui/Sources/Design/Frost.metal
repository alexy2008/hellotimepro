// 「霜」着色器：SwiftUI .layerEffect 调用（macOS 14+ 的 Metal 着色器接口）。
//   amount  霜的厚度 0…1（0 = 清透玻璃）
//   light   光标位置（悬停时霜面跟着发亮），无光标时传到视图外
//   hole    化霜半径：-0.2 满霜，推到 1.3 化尽（开启动画从中心向外化开）
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float a = hash21(i), b = hash21(i + float2(1, 0)), c = hash21(i + float2(0, 1)), d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
    return v;
}

[[ stitchable ]] half4 frost(float2 pos, SwiftUI::Layer layer, float4 bounds, float amount, float2 light, float hole) {
    float2 size = bounds.zw;
    float2 uv = (pos - bounds.xy) / max(size, float2(1.0));

    // 化霜遮罩：hole 从 -0.2（满霜）推到 1.3（化尽），中心先化开
    float d = distance(uv, float2(0.5, 0.55));
    float k = clamp(amount * smoothstep(hole, hole + 0.18, d), 0.0, 1.0);
    half4 base = layer.sample(pos);
    if (k <= 0.001) { return base; }

    // 冰晶折射：按低频噪声偏移采样，再在两圈上取样做柔化（毛玻璃）
    float2 warp = (float2(vnoise(pos * 0.12), vnoise(pos * 0.12 + 9.1)) - 0.5) * 10.0 * k;
    half4 acc = half4(0.0);
    for (int i = 0; i < 12; i++) {
        float ang = float(i) * 0.5236;
        float r = ((i % 2) == 0 ? 4.0 : 9.0) * k;
        acc += layer.sample(pos + warp + float2(cos(ang), sin(ang)) * r);
    }
    acc /= 12.0;

    // 霜：均匀的白雾 + 细颗粒 + 少量冰花，越靠边越厚；光标处发亮。只提亮、不压暗，也不在透明处凭空长霜
    float grain = vnoise(pos * 0.8) * 0.5 + vnoise(pos * 1.9) * 0.5;
    float flower = smoothstep(0.55, 0.85, fbm(pos * 0.045));
    float edge = smoothstep(0.3, 0.75, distance(uv, float2(0.5)));
    float shine = exp(-distance(pos, light) / 120.0);
    float haze = k * (0.32 + 0.10 * grain + 0.18 * flower + 0.15 * edge + 0.25 * shine);
    half3 ice = half3(0.90, 0.96, 1.0);
    half3 col = mix(acc.rgb, ice * acc.a, half(clamp(haze, 0.0, 0.9)));
    return half4(col, acc.a);
}
