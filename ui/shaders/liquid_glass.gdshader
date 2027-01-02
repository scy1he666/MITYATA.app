shader_type canvas_item;

// Liquid glass panel: blurred backdrop, refraction and chromatic aberration only at the rim,
// chamfered SDF mask (transparent corners), 1 px border, inner top highlight, accent glow, dither.
// Put on a ColorRect that covers the panel. Keep rect_size equal to the ColorRect size in pixels.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 rect_size = vec2(320.0, 480.0);
uniform float chamfer : hint_range(0.0, 64.0) = 18.0;
uniform float blur_lod : hint_range(0.0, 6.0) = 2.5;
uniform float refraction : hint_range(0.0, 40.0) = 10.0;
uniform float chromatic : hint_range(0.0, 12.0) = 2.5;
uniform vec4 tint : source_color = vec4(0.07, 0.10, 0.14, 0.45);
uniform vec4 border_color : source_color = vec4(1.0, 1.0, 1.0, 0.18);
uniform vec4 accent_glow : source_color = vec4(1.0, 0.122, 0.353, 1.0);
uniform float accent_amount : hint_range(0.0, 1.0) = 0.0;

const float EDGE_DEPTH = 28.0;
const float HIGHLIGHT_STRENGTH = 0.35;

// Signed distance to a box with all four corners chamfered by c. Negative inside.
float chamfer_sdf(vec2 p, vec2 half_size, float c) {
	vec2 q = abs(p) - half_size;
	float box = max(q.x, q.y);
	float cut = (abs(p.x) + abs(p.y) - (half_size.x + half_size.y - c)) * 0.70710678;
	return max(box, cut);
}

float dither_noise(vec2 frag) {
	return fract(sin(dot(frag, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = (UV - 0.5) * rect_size;
	float c = min(chamfer, min(half_size.x, half_size.y));

	float d = chamfer_sdf(p, half_size, c);
	float mask = 1.0 - smoothstep(-0.5, 0.5, d);
	if (mask <= 0.0) {
		COLOR = vec4(0.0);
		return;
	}

	// Outward normal from the SDF gradient (central differences).
	vec2 ex = vec2(1.0, 0.0);
	vec2 ey = vec2(0.0, 1.0);
	vec2 grad = vec2(
		chamfer_sdf(p + ex, half_size, c) - chamfer_sdf(p - ex, half_size, c),
		chamfer_sdf(p + ey, half_size, c) - chamfer_sdf(p - ey, half_size, c));
	vec2 n = grad / max(length(grad), 1e-5);

	// depth: distance in px from the rim, clamped to the edge band. edge: 1 at the rim, 0 inside.
	float depth = clamp(-d, 0.0, EDGE_DEPTH);
	float edge = 1.0 - smoothstep(0.0, EDGE_DEPTH, depth);

	// Refraction and chromatic offsets act only in the rim band.
	vec2 px = 1.0 / vec2(textureSize(screen_tex, 0));
	vec2 uv = SCREEN_UV - n * refraction * edge * px;
	vec2 ca = n * chromatic * edge * px;

	vec3 col;
	col.r = textureLod(screen_tex, uv + ca, blur_lod).r;
	col.g = textureLod(screen_tex, uv, blur_lod).g;
	col.b = textureLod(screen_tex, uv - ca, blur_lod).b;

	col = mix(col, tint.rgb, tint.a);

	// Inner highlight on top-facing rim.
	float top = smoothstep(0.3, 0.9, -n.y);
	float highlight = (1.0 - smoothstep(0.0, 3.0, depth)) * top * HIGHLIGHT_STRENGTH;
	col += vec3(highlight);

	// Accent glow along the rim.
	col += accent_glow.rgb * accent_glow.a * accent_amount * edge * 0.55;

	// 1 px border centred on the rim.
	float line = 1.0 - smoothstep(0.0, 1.0, abs(d + 1.0));
	col = mix(col, border_color.rgb, line * border_color.a);

	// Dither to break banding in the blur gradient.
	col += dither_noise(FRAGCOORD.xy) / 255.0;

	COLOR = vec4(col, mask);
}
