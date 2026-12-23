#version 440
// Gaussian blur, one direction. Two pixels are read with one sample between them (linear filtering), as in
// Qt5Compat's GaussianBlur; the positions and weights come from GaussianBlur.qml.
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
    float pairs;    // how many mirrored sample pairs are in use, 0 to 16
    vec4 centre;    // position and weight of the one or two samples in the middle
    mat4 pairPos;
    mat4 pairWeight;
};
layout(binding = 1) uniform sampler2D source;

void main()
{
    vec2 px = spread * dirstep;
    vec4 sum = centre.y * texture(source, qt_TexCoord0 + px * centre.x);
    if (centre.w > 0.0)
        sum += centre.w * texture(source, qt_TexCoord0 + px * centre.z);
    int n = int(pairs);
    for (int i = 0; i < 16; ++i) {
        if (i >= n)
            break;
        vec2 d = px * pairPos[i / 4][i % 4];
        sum += pairWeight[i / 4][i % 4] * (texture(source, qt_TexCoord0 + d) + texture(source, qt_TexCoord0 - d));
    }
    fragColor = (alphaOnly > 0.5 ? mix(vec4(0.0), color, clamp(sum.a / thickness, 0.0, 1.0)) : sum) * qt_Opacity;
}
