shader_type spatial;
// آخر محطة - LED dot-matrix panel. overlay=false: glowing backing with scanning wave + dead-pixel flicker.
// overlay=true: dark gaps between the dots, placed in front of a Label3D so the text reads as LEDs.
render_mode cull_back, shadows_disabled;

uniform vec3 led_color : source_color = vec3(1.0, 0.6, 0.1);
uniform bool overlay = false;
uniform vec2 grid = vec2(96.0, 24.0);
uniform float energy = 1.6;
uniform float gap_alpha : hint_range(0.0, 1.0) = 0.85;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 g = UV * grid;
	vec2 cell = floor(g);
	float dotm = smoothstep(0.5, 0.3, length(fract(g) - 0.5));
	if (overlay) {
		ALBEDO = vec3(0.0);
		ALPHA = (1.0 - dotm) * gap_alpha;
		ROUGHNESS = 0.4;
	} else {
		float scan = 0.8 + 0.2 * sin(UV.x * 8.0 - TIME * 2.2);
		float fl = hash21(cell + floor(TIME * 6.0)) > 0.997 ? 0.3 : 1.0;
		ALBEDO = vec3(0.01);
		ALPHA = 1.0;
		ROUGHNESS = 0.3;
		EMISSION = led_color * dotm * energy * 0.22 * scan * fl;
	}
}
