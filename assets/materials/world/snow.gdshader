shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Procedural snow: soft drifts, sparkle glints and a wrapped-light term that
// stands in for subsurface scattering. Triplanar so any mesh works without UVs.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 snow_color : source_color = vec3(0.905, 0.935, 0.985);
uniform vec3 deep_color : source_color = vec3(0.760, 0.820, 0.930);
uniform float sparkle_density = 0.055;
uniform float sparkle_strength = 0.9;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.35;
uniform float scale : hint_range(0.01, 2.0) = 0.35;
uniform float relief = 0.55;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 n, float s) {
    vec3 blend = pow(abs(normalize(vec3(n.x, 0.0, n.z) + vec3(0.0001))) + vec3(0.2), vec3(3.0));
    blend /= (blend.x + blend.y + blend.z);
    vec3 sx = texture(tex, p.zy * s).rgb;
    vec3 sy = texture(tex, p.xz * s).rgb;
    vec3 sz = texture(tex, p.xy * s).rgb;
    return sx * blend.x + sy * blend.y + sz * blend.z;
}

// Sparse, high-frequency cells that flash only when they reflect the sun.
float glints(vec3 p) {
    vec3 cell = floor(p * 90.0);
    float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    return step(1.0 - sparkle_density, h);
}

void fragment() {
    vec3 p = world_pos;
    vec3 broad = triplanar(grain, p, world_normal, scale * 0.06);
    vec3 fine = triplanar(grain, p, world_normal, scale * 0.9);
    float drift = broad.r * 0.62 + fine.g * 0.38;

    vec3 albedo = mix(deep_color, snow_color, smoothstep(0.25, 0.75, drift));
    float rough = mix(0.72, 0.94, drift);

    // Wind ripples and tiny sastrugi across the surface.
    float ripple = sin(p.x * 3.1 + p.z * 1.7 + broad.b * 14.0) * 0.5 + 0.5;
    rough = mix(rough, 0.55, ripple * 0.25 * fine.b);
    float height = drift * 0.7 + ripple * 0.3 * fine.r;
    NORMAL_MAP = vec3((fine.r - 0.5) * relief, (drift - 0.5) * relief, 0.0) * 2.0;
    NORMAL_MAP = normalize(NORMAL_MAP + vec3(0.0, 0.0, 1.0));

    ALBEDO = albedo;
    ROUGHNESS = rough;
    SPECULAR = 0.45;

    // Cold wrapped light: a hint of transmission through the snow crust.
    float wrap = clamp((dot(NORMAL, VIEW) + 0.6) / 1.6, 0.0, 1.0);
    EMISSION = mix(vec3(0.0), vec3(0.10, 0.13, 0.20), (1.0 - wrap) * sss_strength);

    // Sun glints: only a few crystals catch the light at a time.
    float g = glints(p + fine.rgb * 0.4);
    float sun_face = clamp(dot(NORMAL, vec3(0.35, 0.8, 0.45)), 0.0, 1.0);
    EMISSION += vec3(1.0, 0.98, 0.92) * g * sparkle_strength * sun_face * 0.6;
}