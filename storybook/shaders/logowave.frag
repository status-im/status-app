#version 440

// Playground (AnimatedLogoPage): a wave of light running along the logo, from
// its bottom left to its top right.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;    // 0..1, periodic
    float effect;   // 0: the plain logo, 1: the full effect
    float dimmed;   // opacity of the unlit part
    vec4 color;
};

layout(binding = 1) uniform sampler2D source;

const float pi = 3.14159265;
const float waveLength = 1.1;

void main()
{
    float along = 0.5 * (qt_TexCoord0.x + 1.0 - qt_TexCoord0.y);
    float light = 0.5 + 0.5 * cos(2.0 * pi * (along / waveLength - phase));
    float alpha = mix(1.0, mix(dimmed, 1.0, light * light * light), effect);

    fragColor = color * (texture(source, qt_TexCoord0).a * alpha * qt_Opacity);
}
