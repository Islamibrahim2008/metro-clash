shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/vehicle/common.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.12, 0.28, 0.1);
uniform float sway = 0.12;
varying vec3 lp;
void vertex(){
	lp = VERTEX;
	vec3 o = MODEL_MATRIX[3].xyz;
	float k = clamp(VERTEX.y + 1.0, 0.0, 3.0) * sway * (1.0 + rain_amt * 1.5);
	VERTEX.x += sin(TIME * 1.7 + o.x * 0.3 + o.z * 0.2) * k * 0.5;
	VERTEX.z += cos(TIME * 1.3 + o.z * 0.31) * k * 0.3;
}
void fragment(){
	float n = vnoise(lp.xy * 6.0 + lp.z * 3.0);
	ALBEDO = base_color * (0.65 + 0.7 * n) * (1.0 - 0.25 * wetness);
	ROUGHNESS = mix(0.95, 0.4, wetness);
	BACKLIGHT = base_color * 0.6;
}
