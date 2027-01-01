shader_type canvas_item;

// Old printed map look over the 3D view: warm grade with sepia shadows, soft
// bloom on light areas, faint animated grain, light chromatic aberration at the
// edges and a soft vignette. Runs on a CanvasLayer below the HUD.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.35;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;
uniform float aberration : hint_range(0.0, 0.01) = 0.0025;
uniform float warmth : hint_range(0.0, 1.0) = 0.5;
uniform float sepia_shadows : hint_range(0.0, 1.0) = 0.25;
uniform float bloom_strength : hint_range(0.0, 1.0) = 0.25;
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.75;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - vec2(0.5);
	float r = length(d) * 1.414;

	// Chromatic aberration: red pushed out, blue pulled in, stronger at the edges.
	vec2 off = d * aberration * (0.5 + r);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;

	// Warm grade with sepia in the shadows.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 sepia = vec3(lum * 1.08 + 0.04, lum * 0.92 + 0.02, lum * 0.72);
	float shadow_mix = (1.0 - smoothstep(0.15, 0.6, lum)) * sepia_shadows;
	col = mix(col, sepia, shadow_mix);
	col.r *= 1.0 + 0.04 * warmth;
	col.b *= 1.0 - 0.05 * warmth;

	// Cheap bloom: average the bright parts of a ring of neighbouring samples.
	vec3 glow = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		vec3 s = texture(screen_tex, uv + vec2(cos(a), sin(a)) * 0.006).rgb;
		glow += max(s - vec3(bloom_threshold), vec3(0.0));
	}
	col += glow / 8.0 * bloom_strength * 2.0;

	// Fine animated grain.
	float n = fract(sin(dot(uv * 1000.0 + vec2(fract(TIME), 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain_strength;

	// Vignette.
	col *= 1.0 - vignette_strength * smoothstep(0.35, 0.95, r);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
