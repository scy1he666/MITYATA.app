shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D numerals : repeat_disable, filter_linear_mipmap;
uniform bool markings = true;
uniform int surface_id = 0;
uniform vec3 car_center = vec3(0.0, 10.0, 0.0);
uniform vec2 car_back = vec2(0.0, 1.0);
uniform vec3 asphalt : source_color = vec3(0.232, 0.273, 0.343);
uniform vec3 rain : source_color = vec3(0.120, 0.173, 0.235);
uniform vec3 powder : source_color = vec3(0.836, 0.891, 0.95);
uniform vec3 frost : source_color = vec3(0.413, 0.620, 0.770);
uniform vec3 chalk : source_color = vec3(0.956, 0.967, 0.954);
uniform vec3 ink : source_color = vec3(0.122, 0.237, 0.382);
uniform vec3 amber : source_color = vec3(1.0, 0.658, 0.125);
uniform vec3 rust : source_color = vec3(0.995, 0.292, 0.066);

varying vec2 point;

void vertex() {
    point = VERTEX.xz;
}

float footprint(vec2 p, vec2 extent, float penumbra) {
    vec2 d = abs(p) - extent + 0.24;
    float edge = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - 0.24;
    return 1.0 - smoothstep(-penumbra, penumbra, edge);
}

// Separate tyre contact and soft projected silhouettes also occlude sky reflections.
vec2 car_shadow(vec2 delta) {
    vec2 right = vec2(car_back.y, -car_back.x);
    vec2 local = vec2(dot(delta, right), dot(delta, car_back));
    float lift = car_center.y;
    vec2 sun = vec2(0.90, -0.55);
    vec2 projected = vec2(dot(sun, right), dot(sun, car_back));
    float penumbra = 0.075 + lift * 0.22;
    float body = footprint(local - projected * (0.67 + lift), vec2(0.96, 2.15), penumbra);
    vec2 upper = local - vec2(0.0, 0.14) - projected * (1.25 + lift);
    float roof = footprint(upper, vec2(0.76, 1.05), penumbra + 0.055);
    float projected_body = max(body, roof) * (1.0 - smoothstep(0.03, 3.2, lift));
    vec2 tyre = (abs(local) - vec2(0.775, 1.325)) * vec2(1.0, 0.74);
    float wheel = 1.0 - smoothstep(0.085, 0.29, length(tyre));
    float underside = footprint(local, vec2(0.89, 2.08), 0.34 + 0.6 * lift);
    float contact = max(0.94 * wheel, 0.78 * underside) * (1.0 - smoothstep(0.02, 0.81, lift));
    return vec2(contact, projected_body);
}

// All paint is evaluated on the driving plane so that tyre decals can sit above it.
float stripe(float distance_to_line, float radius, float pixel_size) {
    float edge = max(0.002, 0.56 * pixel_size);
    return smoothstep(-edge, edge, radius - abs(distance_to_line))
           * min(1.0, radius / edge + 0.1);
}

vec2 test_lines(vec2 p, vec2 aa) {
    vec2 grid = abs(mod(p + 5.0, 10.0) - 5.0);
    float white = 0.17 * max(stripe(grid.x, 0.020, aa.x), stripe(grid.y, 0.020, aa.y));
    float gold = 0.0;
    float x = abs(p.x);
    float z = p.y;
    float pad = length(p);
    vec2 eight = vec2(abs(p.x - 96.0) - 22.0, z);
    float rad_aa = dot(abs(p), aa) / max(pad, 0.1);
    float loop_aa = dot(abs(eight), aa) / max(length(eight), 0.1);
    float circle = min(abs(pad - 15.0), min(abs(pad - 30.0), abs(pad - 60.0)));
    white = max(white, 0.70 * stripe(circle, 0.105, rad_aa));
    gold = max(gold, 0.76 * stripe(circle - 0.38, 0.035, rad_aa));
    gold = max(gold, 0.88 * stripe(length(eight) - 22.0, 0.13, loop_aa));

    if (x < 8.0 && z < 94.0 && z > -386.0) {
        float runway = 1.0 - smoothstep(410.0, 431.0, 45.0 - z);
        gold = max(gold, runway * stripe(x - 3.2, 0.115, aa.x));
        white = max(white, runway * stripe(x - 3.52, 0.046, aa.x));
        if (z < 39.0 && mod(39.0 - z, 6.0) < 2.45) {
            white = max(white, 0.72 * runway * stripe(x, 0.076, aa.x));
        }
        // Corner ticks of the launch box and the two striped shoulder zones.
        float box_z = abs(z - 45.0);
        if (box_z < 3.35 && x < 1.87 && x > 1.02 && box_z > 2.18) {
            white = max(white, max(stripe(x - 1.79, 0.083, aa.x), stripe(box_z - 3.27, 0.081, aa.y)));
        }
        if (box_z < 3.35 && x > 2.17 && x < 2.83) {
            float hatch = mod(z + 0.77 * x, 0.90) - 0.45;
            white = max(white, 0.75 * stripe(hatch, 0.19, aa.y));
        }
        if (x > 3.43 && x < 4.65 && z < 45.0) {
            white = max(white, stripe(mod(z, 10.0) - 5.0, 0.095, aa.y));
        }
        if (z < 0.0 && z >= -360.0) {
            float dz = mod(30.0 + z, 50.0) - 25.0;
            if (x > 3.20 && x < 7.30) {
                gold = max(gold, stripe(dz, 0.14, aa.y));
            }
            vec2 uv = vec2((p.x + 7.30) / 3.66, (dz - 0.35) / 2.9);
            if (all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
                vec2 atlas = vec2(uv.x, (floor((70.0 - z) / 50.0) - 1.0 + uv.y) / 8.0);
                white = max(white, textureGrad(numerals, atlas, vec2(aa.x / 3.66, 0.0), vec2(0.0, aa.y / 23.2)).r);
            }
        }
    }
    return vec2(white, gold);
}

void fragment() {
    vec2 p = point;
    vec2 aa = fwidth(point);
    vec4 chip = texture(grain, p / 4.1, -0.4) - 0.5;
    vec4 grit = texture(grain, p / 17.7) - 0.5;
    vec4 vein = texture(grain, p / 194.0) - 0.5;
    vec4 fade = texture(grain, p / 1370.0) - 0.5;
    float aggregate = 1.0 + dot(chip, vec4(0.39, 0.23, 0.14, 0.085))
                      + dot(grit.rg, vec2(0.16, 0.09)) + vein.g * 0.082 + fade.b * 0.108;

    vec3 pavement = asphalt * aggregate;
    float gloss = 0.88;
    float highlight = 0.22;
    if (surface_id == 1) {
        float puddle = smoothstep(-0.15, 0.39, fade.r + vein.b * 0.60 + grit.b * 0.14);
        pavement = rain * mix(aggregate, 0.81, puddle);
        gloss = mix(0.45, 0.10, puddle);
        highlight = 0.75;
    } else if (surface_id == 2) {
        float snow = 1.0 + 0.060 * vein.b + 0.09 * fade.g;
        pavement = powder * mix(aggregate, snow, 0.77);
        gloss = 0.99;
    } else if (surface_id == 3) {
        float seam = abs(fade.g + vein.b * 0.24 + grit.a * 0.04);
        float fissure = 1.0 - smoothstep(0.0, 0.018, seam);
        pavement = mix(frost * (1.0 + vein.a * 0.14 + fade.r * 0.29), powder, 0.56 * fissure);
        gloss = 0.18 + fissure * 0.50;
        highlight = 0.62;
    }

    float extent = max(abs(p.x), abs(p.y));
    if (markings && extent < 1000.0) {
        vec2 paint = test_lines(p, aa);
        float wear = clamp(0.90 + chip.g * 0.37 + grit.a * 0.10 + vein.r * 0.18, 0.4, 1.0);
        pavement = mix(pavement, surface_id > 1 ? ink : chalk, paint.x * wear);
        pavement = mix(pavement, surface_id > 1 ? rust : amber, paint.y * wear);
        gloss = mix(gloss, 0.65, max(paint.x, paint.y));
    }
    if (extent > 993.0 && extent < 997.0) {
        float hazard = step(3.0, mod(p.x + p.y, 6.0));
        pavement = mix(ink, amber, hazard) * aggregate;
    }
    vec2 delta = p - car_center.xz;
    if (dot(delta, delta) < 49.0 && car_center.y < 3.2) {
        vec2 shade = car_shadow(delta);
        pavement *= (1.0 - shade.x) * mix(vec3(1.0), vec3(0.44, 0.52, 0.67), shade.y);
        highlight *= (1.0 - shade.x) * (1.0 - shade.y * 0.84);
        gloss = mix(gloss, 0.96, max(shade.x, shade.y * 0.63));
    }
    float distance_fade = smoothstep(120.0, 940.0, length(VERTEX));
    ALBEDO = mix(pavement, vec3(0.56, 0.67, 0.85), distance_fade * 0.55);
    ROUGHNESS = gloss;
    SPECULAR = highlight;
}
