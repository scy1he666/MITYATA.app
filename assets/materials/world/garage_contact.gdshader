shader_type spatial;
render_mode unshaded, depth_draw_never;
void fragment() {
    vec2 p = abs(UV-0.5)*vec2(4.35,7.0);
    vec2 d = max(p-vec2(0.53,1.56),vec2(0));
    float body = exp(-dot(d,d)*2.1);
    vec2 w = (p-vec2(0.765,1.34))*vec2(5.0,3.8);
    ALBEDO = vec3(0.0015,0.003,0.007);
    ALPHA = clamp(0.75*body+0.38*exp(-dot(w,w)),0.0,0.97);
}
