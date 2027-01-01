shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D gravel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D gravel_r : repeat_enable, filter_linear_mipmap;
uniform sampler2D powder : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D powder_r : repeat_enable, filter_linear_mipmap;
uniform bool is_road = false;
uniform int surface_id = 2;
uniform float run_length = 1.0;
uniform vec3 car_center = vec3(0.0, -20.0, 0.0);
uniform vec2 car_back = vec2(0.0, 1.0);
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
               mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float track(float d, float width) {
    return 1.0-smoothstep(0.0,width+min(fwidth(d),0.32),abs(d));
}
void fragment() {
    vec2 xz = world.xz;
    vec2 st = xz*0.132 + vec2(world.y*0.03);
    float broad = noise(xz*0.13);
    float clump = noise(xz*1.35);
    vec3 snow = texture(powder, st).rgb;
    vec3 ns = texture(powder_n,st).rgb;
    float rs = texture(powder_r,st).r;
    vec3 col = mix(vec3(0.45,0.56,0.70),vec3(0.86,0.93,1.0),0.37*broad+0.12*clump+0.5*smoothstep(-0.02,0.92,world.y));
    col *= clamp(snow.b*0.53+0.62,0.64,1.05);
    float rough = 0.57+0.34*rs;
    float spec = 0.23;
    vec3 nm = mix(vec3(0.5,0.5,1.0),ns,0.64);
    float cover = 1.0;
    if (is_road) {
        // UVs in metres along the spline. Both axles leave paired arcs, with
        // varying pressure, lateral displacement and a feathered footprint.
        float x = UV.x;
        float z = UV.y;
        vec2 g = UV * vec2(0.29,0.31);
        vec3 rock = texture(gravel,g).rgb;
        float grit = texture(gravel_r,g).r;
        vec3 ng = texture(gravel_n,g).rgb;
        float ice = smoothstep(0.51,0.84,0.56*broad+0.32*clump+0.12*grit);
        float swerve = 1.4*sin(z*0.052)+0.54*sin(z*0.13);
        float a = abs(x-swerve)-0.765;
        float b = abs(x+swerve*0.86-0.60*sin(0.075*z))-0.78;
        float pressure = smoothstep(0.12,0.77,noise(vec2(x*0.75,z*0.23))+0.17*(grit-0.5));
        float marks = (track(a,0.23)+track(b,0.18)*0.82)*pressure;
        float traffic = min(1.0,track(a,0.9)+0.64*track(b,0.86));
        float sides = smoothstep(3.1,5.75,abs(x) + 1.35*(clump-0.5)+0.66*(grit-0.5));
        float dust = surface_id==2 ? 0.29 : (surface_id==3 ? 0.32 : 0.04);
        cover = clamp(dust*(0.52+0.32*clump+0.34*(grit-0.5)+0.48*(broad-0.5)) + sides*0.97-traffic*dust*0.24-marks*0.16,0.0,1.0);
        cover = max(cover,smoothstep(5.36,6.0,abs(x)));
        cover = max(cover,1.0-smoothstep(0.0,5.0,min(z,run_length-z)));
        vec3 base = vec3(0.032,0.045,0.057) + min(rock,vec3(0.8))*0.18;
        base *= 1.0-0.14*traffic-0.20*min(1.0,marks);
        if (surface_id==1) { base *= 0.49; }
        if (surface_id==3) { base = mix(base,vec3(0.18,0.27,0.35),0.62); }
        float gloss = surface_id==3 ? 0.92 : (surface_id==1 ? 0.72 : ice*0.61);
        col = mix(base,col,cover);
        nm = mix(mix(vec3(0.5,0.5,1.0),ng,0.57-0.32*gloss),nm,cover);
        rough = mix(mix(0.48+0.25*grit-0.14*traffic,0.13,gloss),rough,cover);
        spec = mix(0.42+gloss*0.18,spec,cover);
    }
    vec2 delta = xz-car_center.xz;
    vec2 q = vec2(dot(delta,car_back.yx*vec2(1,-1)),dot(delta,car_back));
    float ao = exp(-dot(q*q,vec2(0.70,0.19))) * (1.0-smoothstep(0.2,1.3,abs(car_center.y-world.y)));
    ALBEDO = col*(1.0-0.86*ao);
    ROUGHNESS = rough;
    SPECULAR = spec;
    NORMAL_MAP = nm;
    SSS_STRENGTH = cover*0.08;
}
