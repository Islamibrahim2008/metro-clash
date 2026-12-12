shader_type spatial;
// آخر محطة - car / shop glass. Premultiplied alpha: the diffuse fades, the reflection never does.
render_mode blend_premul_alpha, cull_back;

global uniform float rain_amt;

uniform vec4 tint : source_color = vec4(0.04, 0.07, 0.09, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.22;
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.0;
uniform float glass_roughness : hint_range(0.0, 1.0) = 0.03;
uniform float grime : hint_range(0.0, 1.0) = 0.25;

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
	float dirt = vnoise(wpos.xz * 6.0 + wpos.y * 4.0) * 0.6 + vnoise(wpos.xz * 23.0 + wpos.y * 17.0) * 0.4;
	float streaks = vnoise(vec2(wpos.x * 30.0 + wpos.z * 30.0, wpos.y * 2.0 - TIME * 0.4)) * rain_amt;
	ALBEDO = tint.rgb * (1.0 - 0.35 * dirt * grime);
	ALPHA = clamp(base_alpha + fres * 0.65 + dirt * grime * 0.18 + streaks * 0.12, 0.0, 1.0);
	ROUGHNESS = clamp(glass_roughness + dirt * grime * 0.3 + streaks * 0.1, 0.0, 1.0);
	METALLIC = 0.0;
	SPECULAR = 1.0;
}
