shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// Snow-laden conifer foliage. Vertex colour carries the snow mask painted by
// the tree builder: white on the upward faces, dark needles underneath.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 needle_color : source_color = vec3(0.075, 0.165, 0.115);
uniform vec3 snow_color : source_color = vec3(0.90, 0.93, 0.98);
uniform float snow_amount : hint_range(0.0, 1.0) = 0.85;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.4;

varying vec3 world_pos;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // COLOR.r stores the snow weight baked into the mesh.
    float snow = COLOR.r * snow_amount;
    float n = texture(grain, world_pos.xz * 2.7 + world_pos.y * 1.3).r;
    snow *= smoothstep(0.12, 0.55, n * 0.5 + 0.5);

    vec3 albedo = mix(needle_color * (0.8 + n * 0.4), snow_color, snow);
    ALBEDO = albedo;
    ROUGHNESS = mix(0.85, 0.65, snow);
    SPECULAR = 0.35;

    // Needle translucency plus soft glow on the snow cap.
    float back = pow(clamp(dot(NORMAL, -VIEW) * 0.5 + 0.5, 0.0, 1.0), 2.0);
    EMISSION = mix(vec3(0.0), vec3(0.05, 0.09, 0.05), back * sss_strength * (1.0 - snow));
    EMISSION += vec3(0.06, 0.08, 0.11) * snow * 0.35;
}