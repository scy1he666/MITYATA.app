shader_type canvas_item;

// Short transition for "На трассу": radial chromatic aberration and a vignette.
// Full-screen ColorRect in a top CanvasLayer. At amount = 0 the output equals the screen (pass-through).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float max_shift : hint_range(0.0, 0.08) = 0.02;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.6;
uniform float vignette_start : hint_range(0.0, 1.0) = 0.45;
uniform vec2 center = vec2(0.5, 0.5);

void fragment() {
	ivec2 ts = textureSize(screen_tex, 0);
	float aspect = float(ts.x) / float(max(ts.y, 1));

	vec2 dir = SCREEN_UV - center;
	vec2 off = dir * amount * max_shift;

	vec3 col;
	col.r = texture(screen_tex, SCREEN_UV + off).r;
	col.g = texture(screen_tex, SCREEN_UV).g;
	col.b = texture(screen_tex, SCREEN_UV - off).b;

	float dist = length(dir * vec2(aspect, 1.0)) * 1.4142;
	float vig = smoothstep(vignette_start, 1.0, dist);
	col *= 1.0 - vig * vignette_strength * amount;

	COLOR = vec4(col, 1.0);
}
