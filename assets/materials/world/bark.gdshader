shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Rough pine bark with snow dusting on the upward-facing side.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 bark_dark : source_color = vec3(0.16, 0.10, 0.07);
uniform vec3 bark_light : source_color = vec3(0.32, 0.22, 0.15);
uniform vec3 snow_color : source_color = vec3(0.88, 0.92, 0.97);
uniform float scale : hint_range(0.1, 10.0) = 2.0;

varying vec3 world_pos;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // Stretched noise reads as vertical bark grooves.
    float grooves = texture(grain, vec2(world_pos.x * 6.0, world_pos.z * 6.0) + world_pos.y * scale).r;
    float plates = texture(grain, world_pos.xz * 1.4 + world_pos.y * 0.2).g;
    vec3 col = mix(bark_dark, bark_light, grooves * 0.7 + plates * 0.3);
    float rough = 0.9 - grooves * 0.15;

    // Snow settles on the windward side of the trunk.
    float up = clamp(NORMAL.y * 0.5 + 0.55, 0.0, 1.0);
    float dust = smoothstep(0.55, 0.85, plates * 0.5 + 0.5) * up;
    col = mix(col, snow_color, dust * 0.75);
    rough = mix(rough, 0.7, dust);

    ALBEDO = col;
    ROUGHNESS = rough;
    SPECULAR = 0.25;
    NORMAL_MAP = vec3((grooves - 0.5) * 0.8, (plates - 0.5) * 0.4, 1.0);
    NORMAL_MAP = normalize(NORMAL_MAP);
}