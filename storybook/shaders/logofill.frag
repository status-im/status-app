#version 440

// Playground (AnimatedLogoPage): the logo fills with a liquid from the bottom,
// then empties from the bottom as well.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;    // 0..1, periodic
    float effect;   // 0: the plain logo, 1: the full effect
    float dimmed;   // opacity of the empty part
    float pixel;    // height of a device pixel in texture coordinates
    vec4 color;
};

layout(binding = 1) uniform sampler2D source;

const float pi = 3.14159265;
const float waveHeight = 0.045;

// How much of the pixel is below the surface at the given progress (0..1)
float below(float height, float progress, float wave)
{
    float margin = waveHeight + pixel;
    float surface = mix(-margin, 1.0 + margin, smoothstep(0.0, 1.0, progress)) + wave;
    return clamp((surface - height) / pixel + 0.5, 0.0, 1.0);
}

void main()
{
    float height = 1.0 - qt_TexCoord0.y;
    // whole periods of the phase, so that the loop has no seam
    float wave = waveHeight * sin(2.0 * pi * (qt_TexCoord0.x * 1.1 + 3.0 * phase));

    float filled = below(height, clamp(2.0 * phase, 0.0, 1.0), wave);
    float emptied = below(height, clamp(2.0 * phase - 1.0, 0.0, 1.0), wave);
    float alpha = mix(1.0, mix(dimmed, 1.0, filled * (1.0 - emptied)), effect);

    fragColor = color * (texture(source, qt_TexCoord0).a * alpha * qt_Opacity);
}
