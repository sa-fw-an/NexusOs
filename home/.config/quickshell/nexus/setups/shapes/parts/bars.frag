// Bars from the bottom edge, after the bar visualiser of end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0),
// modules/ii/background/widgets/visualizer/VisualizerWidget.qml. 24 levels are spread over the width.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float thick;
    float pitch;
    vec2 size;
    vec4 a0;
    vec4 a1;
    vec4 a2;
    vec4 a3;
    vec4 a4;
    vec4 a5;
    vec4 low;
    vec4 high;
    vec4 p0;
    vec4 p1;
    vec4 p2;
    vec4 p3;
    vec4 p4;
    vec4 p5;
    float base;
};
float at(int i, vec4 v0, vec4 v1, vec4 v2, vec4 v3, vec4 v4, vec4 v5) {
    i = clamp(i, 0, 23);
    vec4 v = i < 4 ? v0 : i < 8 ? v1 : i < 12 ? v2 : i < 16 ? v3 : i < 20 ? v4 : v5;
    int m = i - (i / 4) * 4;
    return m == 0 ? v.x : m == 1 ? v.y : m == 2 ? v.z : v.w;
}
float curve(float f, vec4 v0, vec4 v1, vec4 v2, vec4 v3, vec4 v4, vec4 v5) {
    int i = int(floor(f));
    float t = f - float(i), t2 = t * t, t3 = t2 * t;
    float a = at(i - 1, v0, v1, v2, v3, v4, v5), b = at(i, v0, v1, v2, v3, v4, v5);
    float c = at(i + 1, v0, v1, v2, v3, v4, v5), d = at(i + 2, v0, v1, v2, v3, v4, v5);
    return clamp(0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (3.0 * b - a - 3.0 * c + d) * t3), 0.0, 1.0);
}
float bar(vec2 q, float from, float to, float r) { // coverage of an upright bar with round ends
    float half_ = max((to - from) * 0.5, r);
    vec2 d = abs(q - vec2(0.0, from + half_)) - vec2(thick * 0.5, half_) + r;
    return clamp(0.5 - (length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r), 0.0, 1.0);
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    float n = floor(size.x / pitch);
    float k = floor(p.x / pitch);
    float f = clamp((k + 0.5) / n, 0.0, 1.0) * 23.0;
    float ripple = 0.78 + 0.22 * sin(k * 2.4);
    float v = curve(f, a0, a1, a2, a3, a4, a5) * ripple;
    bool mirrored = base > 0.0;
    float foot = mirrored ? base : 2.0;
    float room = size.y - foot - 6.0;
    float up = size.y - foot - p.y;
    float x = p.x - (k + 0.5) * pitch;
    vec4 col = mix(low, high, clamp(v * 1.4, 0.0, 1.0));
    float alpha;
    if (mirrored) {
        float h = max(3.0, v * room);
        alpha = bar(vec2(x, abs(up)), -4.0, h, 2.0);
        alpha *= mix(0.5, 1.0, smoothstep(0.0, 0.04, v));
        if (up < 0.0) alpha *= 0.32 * (1.0 + up / base);
        else {
            float top = curve(f, p0, p1, p2, p3, p4, p5) * ripple * room;
            if (top > h + 3.0) alpha = max(alpha, 0.8 * bar(vec2(x, up), top, top + 2.5, 1.0));
        }
    } else alpha = bar(vec2(x, up), 0.0, max(thick, v * room), thick * 0.5);
    fragColor = vec4(col.rgb, 1.0) * col.a * alpha * qt_Opacity;
}
