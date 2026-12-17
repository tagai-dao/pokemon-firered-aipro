shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.616,0.765,0.933);
varying vec3 p;
varying vec3 n;
varying float height;
void vertex(){
    p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    n = MODEL_NORMAL_MATRIX * NORMAL;
    height = p.y;
}
void fragment(){
    vec3 w = pow(abs(normalize(n)),vec3(4.0));
    w /= max(dot(w,vec3(1.0)),0.0001);
    vec3 q = p * 0.42;
    vec3 grain = texture(rock,q.zy).rgb*w.x + texture(rock,q.xz).rgb*w.y + texture(rock,q.xy).rgb*w.z;
    // The 2-unit wall occupies about 248 pixels in the reference dialogue.
    float rim = smoothstep(1.43,1.8,height);
    ALBEDO = grain*tint*mix(1.0,0.45,rim);
    ROUGHNESS = 0.98;
}
