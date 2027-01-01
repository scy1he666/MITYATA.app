shader_type spatial;
render_mode specular_schlick_ggx;

// Winter asphalt: dark wet-looking tarmac with baked drift lines, packed snow
// patches near the edges and icy glare in the corners. Everything is projected
// from world XZ, so the road mesh needs no UVs.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 asphalt : source_color = vec3(0.085, 0.095, 0.115);
uniform vec3 drift_line : source_color = vec3(0.035, 0.038, 0.045);
uniform vec3 packed_snow : source_color = vec3(0.62, 0.68, 0.80);
uniform float tire_width = 0.24;
uniform float edge_snow : hint_range(0.0, 1.0) = 0.55;
uniform float ice_amount : hint_range(0.0, 1.0) = 0.35;

varying vec3 world_pos;
varying vec2 road_uv;   // x: distance across the road in metres, y: distance along it.

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    road_uv = VERTEX.xz;
}

float band(float x, float half_width, float feather) {
    return 1.0 - smoothstep(half_width - feather, half_width + feather, abs(x));
}

void fragment() {
    vec2 p = road_uv;
    vec4 chip = texture(grain, p * 0.42) - 0.5;
    vec4 grit = texture(grain, p * 0.045) - 0.5;
    vec4 patch = texture(grain, p * 0.006) - 0.5;

    // Base tarmac with aggregate speckle.
    vec3 col = asphalt * (1.0 + dot(chip, vec4(0.35, 0.22, 0.12, 0.06)));
    float rough = 0.62 + grit.g * 0.18;
    float spec = 0.5;

    // Two dark drift trajectories, slightly wandering, plus a wide polished band.
    float wander = sin(p.y * 0.11) * 0.9 + sin(p.y * 0.031 + 2.0) * 1.6;
    float lane_a = band(p.x - (1.35 + wander * 0.35), tire_width, 0.16);
    float lane_b = band(p.x + (1.35 - wander * 0.3), tire_width, 0.16);
    float polish = band(p.x - wander * 0.2, 1.9, 1.2);
    float tracks = clamp(lane_a + lane_b, 0.0, 1.0) * smoothstep(0.2, 0.7, grit.r + 0.5);
    col = mix(col, drift_line, tracks * 0.8);
    col *= 1.0 - polish * 0.12;
    rough = mix(rough, 0.38, polish * 0.7);
    spec = mix(spec, 0.85, polish * 0.6);

    // Packed snow creeps in from the shoulders; the shader-side edge is soft.
    float across = abs(p.x);
    float snow_edge = smoothstep(2.6, 3.55, across + patch.b * 0.5);
    float snow_noise = smoothstep(0.35, 0.75, grit.a * 0.5 + patch.r * 0.5 + 0.35);
    float snow = clamp(snow_edge * snow_noise, 0.0, 1.0) * edge_snow;
    col = mix(col, packed_snow * (0.9 + chip.g * 0.2), snow);
    rough = mix(rough, 0.85, snow);

    // Thin ice film in the low spots: mirror-like and cold.
    float ice = smoothstep(0.55, 0.85, patch.g + grit.b * 0.2) * ice_amount * (1.0 - snow);
    col = mix(col, vec3(0.55, 0.68, 0.85), ice * 0.5);
    rough = mix(rough, 0.12, ice);
    spec = mix(spec, 1.0, ice);

    // Wet sheen near the drift lines.
    rough = mix(rough, 0.5, tracks * 0.3);

    ALBEDO = col;
    ROUGHNESS = rough;
    SPECULAR = spec;
    NORMAL_MAP = vec3((chip.r - 0.5) * 0.3, (grit.b - 0.5) * 0.3, 1.0);
    NORMAL_MAP = normalize(NORMAL_MAP);
}