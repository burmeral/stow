#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec4 color = texture(tex, v_texcoord);

    float gray = dot(color.rgb, vec3(0.299, 0.587, 0.114));

    // keep a fraction of the original color (0.0 = the grayscale picom look, 1.0 = full color)
    vec3 col = mix(vec3(gray), color.rgb, 0.5);

    // same paper tint as the picom shader
    vec3 paper = vec3(1.0, 0.97, 0.90);

    fragColor = vec4(col * paper, color.a);
}
