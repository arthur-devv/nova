#version 320 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec2 res = vec2(2560.0, 1440.0);
    float radius = 24.0; // corner radius in px
    vec2 pixel = v_texcoord * res;
    vec4 color = texture(tex, v_texcoord);

    // distance to the nearest horizontal/vertical screen edge
    vec2 cd = min(pixel, res - pixel);
    if (cd.x < radius && cd.y < radius) {
        float d = length(vec2(radius) - cd);
        float aa = 1.0 - smoothstep(radius - 1.5, radius + 0.5, d);
        color.rgb *= aa;
    }
    fragColor = color;
}
