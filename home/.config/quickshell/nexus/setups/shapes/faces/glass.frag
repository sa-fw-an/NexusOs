// A piece of the wallpaper behind a rounded card: softened, tinted, with a faint edge.
// After FrostedGlass and FastBlurred of end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), without a pass of their own.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float share;
    float soft;
    vec2 size;
    vec2 origin;
    vec2 view;
    vec2 crop;
    vec4 tint;
    vec4 rim;
};
layout(binding = 1) uniform sampler2D wall;
void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 uv = 0.5 + ((origin + p) / view - 0.5) * crop;
    vec2 s = soft * crop / view;
    vec3 c = texture(wall, uv).rgb * 4.0;
    c += (texture(wall, uv + vec2(s.x, 0.0)).rgb + texture(wall, uv - vec2(s.x, 0.0)).rgb
        + texture(wall, uv + vec2(0.0, s.y)).rgb + texture(wall, uv - vec2(0.0, s.y)).rgb) * 2.0;
    c += texture(wall, uv + s).rgb + texture(wall, uv - s).rgb + texture(wall, uv + vec2(s.x, -s.y)).rgb + texture(wall, uv + vec2(-s.x, s.y)).rgb;
    c /= 16.0;
    vec2 q = abs(p - size * 0.5) - size * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    c = mix(c, tint.rgb, share);
    float edge = clamp(1.5 + d, 0.0, 1.0);
    c = c * (1.0 - rim.a * edge) + rim.rgb * edge;
    fragColor = vec4(c, 1.0) * clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
}
