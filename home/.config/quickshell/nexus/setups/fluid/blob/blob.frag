#version 440
// From caelestia-dots/shell, plugin/src/Caelestia/Blobs/shaders/blob.frag (GPL-3.0).
// One pass for the whole frame instead of one per shape: no owner test, no pairs left out, and the soft shadow
// comes from the same distance field instead of a blurred layer.
// Build: qsb --glsl "300 es,150" -o blob.frag.qsb blob.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float smoothFactor;
    float invertedRadius;
    float shadowSize;
    float shadowStrength;
    vec4 color;
    vec4 screenBox;     // width, height
    vec4 invertedInner; // cx, cy, hw, hh
    vec4 invertedOuter;
    // One matrix per shape, by column: cx cy hw hh | inverse deform matrix | min eigenvalue, screen half size | radii tr br bl tl
    mat4 r0;
    mat4 r1;
    mat4 r2;
    mat4 r3;
    mat4 r4;
};

const int COUNT = 5;
const float FAR = 1e10;

float sdRoundedBox(vec2 p, vec2 center, vec2 halfSize, float radius) {
    vec2 d = abs(p - center) - halfSize + vec2(radius);
    return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}

float sdRoundedBox4(vec2 p, vec2 center, vec2 halfSize, vec4 r) {
    p -= center;
    r.xy = (p.x > 0.0) ? r.xy : r.wz;
    r.x = (p.y > 0.0) ? r.y : r.x;
    vec2 q = abs(p) - halfSize + r.x;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
}

float sdBox(vec2 p, vec2 center, vec2 halfSize) {
    vec2 d = abs(p - center) - halfSize;
    return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

// Circular smooth min: the fillet between two shapes is a true arc of radius k
float smin(float a, float b, float k) {
    return max(k, min(a, b)) - length(max(vec2(k) - vec2(a, b), vec2(0.0)));
}

// Circular smooth max that keeps a's boundary sharp, so the frame always fills to the screen's edge
float smaxSharpA(float a, float b, float k) {
    float sm = min(-k, max(a, b)) + length(max(vec2(a, b) + vec2(k), vec2(0.0)));
    return max(a, b) + (sm - max(a, b)) * smoothstep(0.0, k * 0.5, -a);
}

void main() {
    vec2 pixel = qt_TexCoord0 * screenBox.xy;
    float innerTop = invertedInner.y - invertedInner.w;
    float innerBot = invertedInner.y + invertedInner.w;
    float innerLeft = invertedInner.x - invertedInner.z;
    float innerRight = invertedInner.x + invertedInner.z;

    mat4 shapes[COUNT] = mat4[COUNT](r0, r1, r2, r3, r4);
    float dist[COUNT];
    bool any = false;

    for (int i = 0; i < COUNT; i++) {
        vec4 rect = shapes[i][0];
        vec4 inv = shapes[i][1];
        vec3 extra = shapes[i][2].xyz;
        dist[i] = FAR;
        if (rect.z <= 0.0 || rect.w <= 0.0)
            continue;
        vec2 center = rect.xy;
        vec2 screenHalf = extra.yz;
        vec2 extent = screenHalf + vec2(smoothFactor * 1.5);
        if (abs(pixel.x - center.x) > extent.x || abs(pixel.y - center.y) > extent.y)
            continue;

        vec2 p = center + mat2(inv.xy, inv.zw) * (pixel - center);
        float d = sdRoundedBox4(p, center, rect.zw, shapes[i][3]) * max(extra.x, 0.01);

        // Near a border the blend gets narrower on the axis that faces it, without a sharper edge
        float yProx = 1.0 - min(smoothstep(0.0, smoothFactor, center.y + screenHalf.y - innerTop),
                                smoothstep(0.0, smoothFactor, innerBot - center.y + screenHalf.y));
        float xProx = 1.0 - min(smoothstep(0.0, smoothFactor, center.x + screenHalf.x - innerLeft),
                                smoothstep(0.0, smoothFactor, innerRight - center.x + screenHalf.x));
        vec2 q = abs(pixel - center) - screenHalf;
        vec2 qp = max(q, vec2(0.0));
        float cornerLen = length(qp);
        float faceY = smoothstep(-4.0, 4.0, q.y - q.x);
        vec2 weight = mix(vec2(1.0 - faceY, faceY), qp / max(cornerLen, 0.001), smoothstep(0.0, 2.0, cornerLen));
        d *= 1.0 + (xProx * weight.x + yProx * weight.y) * 3.0;

        dist[i] = d;
        any = true;
    }

    float dInner = sdRoundedBox(pixel, invertedInner.xy, invertedInner.zw, invertedRadius);
    if (!any && dInner < -2.0 * smoothFactor)
        discard; // the empty middle of the screen

    float merged = FAR;
    for (int i = 0; i < COUNT; i++)
        merged = min(merged, dist[i]);
    for (int i = 0; i < COUNT; i++)
        for (int j = i + 1; j < COUNT; j++)
            if (max(dist[i], dist[j]) < smoothFactor)
                merged = min(merged, smin(dist[i], dist[j], smoothFactor));

    // The frame gives way where a shape sinks into it, or the shape would show as a bulge on the inner edge
    float outerTop = invertedOuter.y - invertedOuter.w;
    float outerBot = invertedOuter.y + invertedOuter.w;
    float outerLeft = invertedOuter.x - invertedOuter.z;
    float outerRight = invertedOuter.x + invertedOuter.z;
    float topZone = 1.0 - smoothstep(innerTop, innerTop + smoothFactor, pixel.y);
    float botZone = smoothstep(innerBot - smoothFactor, innerBot, pixel.y);
    float leftZone = 1.0 - smoothstep(innerLeft, innerLeft + smoothFactor, pixel.x);
    float rightZone = smoothstep(innerRight - smoothFactor, innerRight, pixel.x);
    float preOff = smoothFactor * (2.0 - sqrt(2.0)) * 0.5; // half the distance at which the circular blend closes a gap
    float reach = smoothFactor * 2.0;
    float sink = 0.0;
    for (int i = 0; i < COUNT; i++) {
        vec4 rect = shapes[i][0];
        if (rect.z <= 0.0 || rect.w <= 0.0)
            continue;
        vec2 ctr = rect.xy;
        vec2 sh = shapes[i][2].yz;
        float topPen = clamp(innerTop - (ctr.y + sh.y) - preOff, 0.0, innerTop - outerTop);
        float botPen = clamp((ctr.y - sh.y) - innerBot - preOff, 0.0, outerBot - innerBot);
        float leftPen = clamp(innerLeft - (ctr.x + sh.x) - preOff, 0.0, innerLeft - outerLeft);
        float rightPen = clamp((ctr.x - sh.x) - innerRight - preOff, 0.0, outerRight - innerRight);
        float hLat = 1.0 - smoothstep(0.0, reach, max(abs(pixel.x - ctr.x) - sh.x, 0.0));
        float vLat = 1.0 - smoothstep(0.0, reach, max(abs(pixel.y - ctr.y) - sh.y, 0.0));
        sink = max(sink, max(max(topPen * topZone, botPen * botZone) * hLat, max(leftPen * leftZone, rightPen * rightZone) * vLat));
    }
    dInner -= sink;

    float dOuter = sdBox(pixel, invertedOuter.xy, invertedOuter.zw) - 1.0;
    float thinnest = min(min(innerTop - outerTop, outerBot - innerBot), min(innerLeft - outerLeft, outerRight - innerRight));
    float kFrame = clamp(min(smoothFactor, thinnest - 1.0), 1.0, smoothFactor);
    merged = smin(merged, smaxSharpA(dOuter, -dInner, kFrame), smoothFactor);

    float fw = clamp(fwidth(merged), 0.001, 4.0); // the field jumps where the search above stops: no edge there
    float alpha = 1.0 - smoothstep(-fw, fw, merged);
    float shadow = shadowStrength * (1.0 - smoothstep(-shadowSize, shadowSize, merged));
    fragColor = vec4(color.rgb * alpha, alpha + shadow * (1.0 - alpha)) * qt_Opacity;
}
