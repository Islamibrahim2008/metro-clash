shader_type spatial;
// آخر محطة - far skyline buildings (procedural Egyptian blocks + glb skyline models).
// Lit by the moon/ambient + baked-night self glow from the atlas, city-haze at the bottom, fog-aware.
render_mode cull_disabled;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float brightness = 0.85;
uniform float albedo_k = 0.55;
uniform float self_glow = 0.4;
uniform vec3 haze_color : source_color = vec3(0.34, 0.2, 0.12);
uniform float haze_amount : hint_range(0.0, 1.0) = 0.35;
uniform float haze_height = 55.0;
uniform float ground_y = -1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 t = texture(atlas, UV).rgb * COLOR.rgb * tint * brightness;
	float h = clamp((wpos.y - ground_y) / haze_height, 0.0, 1.0);
	float haze = (1.0 - h) * haze_amount;
	vec3 col = mix(t, haze_color * (0.4 + dot(t, vec3(0.33))), haze * 0.55);
	ALBEDO = col * albedo_k;
	EMISSION = col * self_glow + haze_color * haze * 0.12;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
