#version 440
// Gaussian blur, one direction, one sample per pixel: for a large radius, or one that is not a whole number of pixels.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float spread;
    vec2 dirstep;
    vec4 color;
    float thickness;
    float alphaOnly;
    float reach;
    float deviation;
};
layout(binding = 1) uniform sampler2D source;

void main()
{
    vec2 px = spread * dirstep;
    vec4 sum = vec4(0.0);
    float total = 0.0;
    int n = int(reach);
    for (int r = -n; r <= n; ++r) {
        float w = exp(-float(r * r) / (2.0 * deviation * deviation));
        total += w;
        sum += w * texture(source, qt_TexCoord0 + px * float(r));
    }
    sum /= total;
    fragColor = (alphaOnly > 0.5 ? mix(vec4(0.0), color, clamp(sum.a / thickness, 0.0, 1.0)) : sum) * qt_Opacity;
}
