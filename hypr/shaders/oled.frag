#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec4 c = texture(tex, v_texcoord);
    float l = max(c.r, max(c.g, c.b));
    // Fade only the darkest range toward pure black.
    // Above the threshold the factor is exactly 1.0, so colors are unchanged.
    float k = smoothstep(0.0, 0.07, l);
    fragColor = vec4(c.rgb * k, c.a);
}