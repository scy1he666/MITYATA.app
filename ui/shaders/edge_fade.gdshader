shader_type canvas_item;

// Soft gradient into darkness. Transparent at the left edge of the ColorRect, fade_color at the right.
// Place the ColorRect so its right edge meets the panel (right garage panel).

uniform vec4 fade_color : source_color = vec4(0.004, 0.012, 0.024, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	float t = smoothstep(0.0, 1.0, UV.x);
	t = t * t * (3.0 - 2.0 * t);
	COLOR = vec4(fade_color.rgb, fade_color.a * t * strength);
}
