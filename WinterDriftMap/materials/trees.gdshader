shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler2D spray : repeat_disable, filter_linear_mipmap;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
varying vec3 pos;

void vertex() {
    pos = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
    vec4 tuft = texture(spray,UV);
    vec2 bark_uv = vec2(pos.x+pos.z*0.87,pos.y*0.19);
    float grain = texture(detail,bark_uv*0.71).r;
    // A trunk has blue vertex channel 1, all other vertices are sprays.
    bool trunk = COLOR.b>0.5;
    float frost = smoothstep(0.11,0.74,tuft.r*COLOR.r+0.10*grain);
    vec3 spruce = mix(vec3(0.007,0.021,0.023),vec3(0.053,0.104,0.080),tuft.g);
    vec3 bark = mix(vec3(0.032,0.021,0.019),vec3(0.10,0.065,0.045),grain*grain);
    ALBEDO = trunk ? bark : mix(spruce,vec3(0.71,0.80,0.89)*(0.55+0.53*grain),frost)*COLOR.g;
    ROUGHNESS = 0.86;
    SPECULAR = 0.2;
    ALPHA = trunk ? 1.0 : tuft.a;
    ALPHA_SCISSOR_THRESHOLD = 0.27;
}
