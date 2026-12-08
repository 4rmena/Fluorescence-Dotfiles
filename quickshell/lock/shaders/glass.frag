#version 440

// Glass glyphs for the lock clock.
//
// The model is the one the Hyprland glass plugins and Apple's material use:
// glass is a solid with a curved edge, not a blur. The interior is flat and
// passes the backdrop straight through; a fixed-width rim band bends it and
// catches a specular highlight. Displacement is therefore weighted by a mask
// that is exactly zero on the plateau, so a glyph's interior never smears.
//
// Three textures in:
//   maskSource  the glyphs at full opacity (a Text, hidden from the scene)
//   bandSource  the same glyphs blurred wide: a smooth 0..1 field that is 0.5
//               on the contour, i.e. a cheap signed-distance proxy. Sampling
//               the sharp mask with a few taps instead makes the rim mottled.
//   bgSource    the blurred wallpaper, i.e. what is actually behind the glyph
//
// Build after editing:  ./build.sh
// The compiled glass.frag.qsb is committed; qsb is not needed at runtime.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;          // this item, px
    vec2 origin;        // this item's top-left within the backdrop, px
    vec2 screenSize;    // backdrop size, px
    float band;         // rim band width, px — keep below stroke/4
    float refract;      // displacement depth, px
    float dispersion;   // chromatic split, fraction of the displacement
    float rim;          // rim highlight strength
    float tint;         // flat lift mixed into the glass
    float damp;         // scrim the backdrop already carries (1 - dim)
    vec2 lightDir;
} ubuf;

layout(binding = 1) uniform sampler2D maskSource;
layout(binding = 2) uniform sampler2D bandSource;
layout(binding = 3) uniform sampler2D bgSource;

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 tx = 1.0 / ubuf.size;

    float m = texture(maskSource, uv).a;
    if (m < 0.002) discard;               // outside the glyph: paint nothing

    // Rim band. b peaks near 0.5 on the contour, so 4b(1-b) is 1 there and 0
    // on the plateau and well outside: light lives on the edge, not the body.
    float b = texture(bandSource, uv).a;
    float w = smoothstep(0.0, 1.0, clamp(4.0 * b * (1.0 - b), 0.0, 1.0));

    // Gradient of the smooth field is a stable normal, unlike dFdx of the
    // sharp mask which is only defined over one pixel.
    float d = max(ubuf.band * 0.5, 1.0);
    float bx = texture(bandSource, uv + vec2(d * tx.x, 0.0)).a
             - texture(bandSource, uv - vec2(d * tx.x, 0.0)).a;
    float by = texture(bandSource, uv + vec2(0.0, d * tx.y)).a
             - texture(bandSource, uv - vec2(0.0, d * tx.y)).a;
    vec2 n = normalize(vec2(bx, by) + vec2(1e-7));   // points inward

    // Negative: the rim pulls backdrop in from beyond the contour, like a lens.
    vec2 off = -n * w * ubuf.refract * tx;

    // This item's uv -> backdrop uv. Kept as a uniform rather than made
    // full-screen so the textures stay the size of the clock.
    vec2 base = (uv * ubuf.size + ubuf.origin) / ubuf.screenSize;
    vec2 dbg  = off * ubuf.size / ubuf.screenSize;

    vec3 col;
    col.r = texture(bgSource, base + dbg * (1.0 + ubuf.dispersion)).r;
    col.g = texture(bgSource, base + dbg).g;
    col.b = texture(bgSource, base + dbg * (1.0 - ubuf.dispersion)).b;

    float lit = pow(clamp(dot(n, normalize(ubuf.lightDir)), 0.0, 1.0), 1.4);
    col += vec3(0.92, 0.96, 1.0) * w * (0.25 + 0.75 * lit) * ubuf.rim;

    col = mix(col, vec3(0.88, 0.92, 1.0), ubuf.tint);
    col *= ubuf.damp;                     // match whatever scrim is over the wallpaper

    fragColor = vec4(col * m, m) * ubuf.qt_Opacity;
}
