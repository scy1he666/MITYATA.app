shader_type sky;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 horizon : source_color = vec3(1.0, 0.92, 0.80);
uniform vec3 clear_sky : source_color = vec3(0.30, 0.73, 0.91);
uniform vec3 zenith : source_color = vec3(0.074, 0.30, 0.65);
uniform vec3 shade : source_color = vec3(0.80, 0.88, 0.98);
uniform vec3 cloud_white : source_color = vec3(1.0, 0.99, 0.95);

float billows(vec2 p) {
    float base = textureLod(grain, p * 0.005, 0.0).r;
    base += 0.55 * textureLod(grain, p * 0.011, 0.0).g;
    base += 0.30 * textureLod(grain, p * 0.028, 0.0).a;
    base += 0.13 * textureLod(grain, p * 0.075, 0.0).b;
    return base;
}

void sky() {
    float altitude = clamp(EYEDIR.y, 0.0, 1.0);
    float warmth = max(0.0, dot(EYEDIR, normalize(vec3(-0.74, 0.82, 0.45))));
    vec3 blue = mix(clear_sky, zenith, smoothstep(0.14, 0.98, altitude));
    vec3 air = mix(horizon, blue, smoothstep(-0.07, 0.31, altitude));
    air = mix(air, cloud_white, 0.26 * pow(warmth, 5.0));
    if (altitude > 0.01) {
        vec2 uv = EYEDIR.xz / (altitude + 0.06);
        float field = billows(uv * vec2(0.98, 1.64));
        float wisp = smoothstep(1.05, 1.30, field);
        float body = smoothstep(1.18, 1.29, field);
        vec3 cloud = mix(shade, cloud_white, smoothstep(1.18, 1.47, field));
        float layer = (0.25 * wisp + 0.66 * body) * smoothstep(0.01, 0.15, altitude);
        air = mix(air, cloud, layer);
    }
    air += pow(warmth, 100.0) * 0.33 + smoothstep(0.9995, 0.9997, warmth);
    COLOR = mix(zenith * 0.31, air, smoothstep(-0.18, 0.01, EYEDIR.y));
}
