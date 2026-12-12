// lights up windows on imported building models at night
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
#include "res://shaders/vehicle/common.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	VERTEX += NORMAL * 0.001;
}
void fragment(){
	if (night < 0.02 || abs(wn.y) > 0.3) discard;
	vec2 t = normalize(vec2(-wn.z, wn.x));
	vec2 g = vec2(dot(wp.xz, t) / 2.4, wp.y / 3.0);
	vec2 c = floor(g);
	vec2 f = fract(g);
	float win = step(0.22, f.x) * step(f.x, 0.78) * step(0.28, f.y) * step(f.y, 0.78);
	float r = hash21(c + floor(wp.xz / 30.0) * 13.0);
	float lit = step(0.6, r) * win;
	if (lit < 0.5) discard;
	ALBEDO = mix(vec3(1.0, 0.6, 0.22), vec3(0.7, 0.85, 1.0), step(0.88, r)) * night * (0.5 + fract(r * 17.0));
}
