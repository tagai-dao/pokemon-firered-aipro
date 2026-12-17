shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D slate : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform bool raised = false;
varying vec2 ground;
void vertex() {
    ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}
void fragment() {
    vec2 uv = mat2(vec2(0.8,0.6),vec2(-0.6,0.8)) * ground;
    vec3 rock = texture(grain,uv * 0.19).rgb;
    vec3 base = texture(slate,ground * 0.27 + rock.rg * 0.06).rgb;
    vec3 grit = texture(grain,ground * 0.65).rgb;
    ALBEDO = base * vec3(0.92,1.04,1.12) * (0.76 + rock * 0.7 + grit * 0.42);
    if (raised) {
        vec2 dist = min(UV,1.0-UV) / max(fwidth(UV),vec2(0.0001));
        float lip = 1.0 - smoothstep(0.4,2.2,min(dist.x,dist.y));
        ALBEDO *= mix(vec3(0.53,0.62,0.68),vec3(1.05,1.02,0.95),lip);
    }
    ROUGHNESS = 0.93;
}
