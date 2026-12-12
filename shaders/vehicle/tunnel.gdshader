shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/vehicle/common.gdshaderinc"
// UV = (metres around the arch, distance); baked look of the tunnel lamps
uniform float arch_len = 24.0;
void fragment(){
	float a = UV.x / arch_len;
	float v = UV.y;
	float tile = step(0.03, fract(UV.x / 0.9)) * step(0.02, fract(v / 1.5));
	float wallness = step(a, 0.2) + step(0.8, a);
	vec3 base = mix(vec3(0.05, 0.05, 0.055), vec3(0.34, 0.33, 0.3) * tile, clamp(wallness, 0.0, 1.0));
	base *= 0.75 + 0.3 * fbm(vec2(UV.x, v) * 0.6);
	float pool = 0.35 + 0.65 * pow(0.5 + 0.5 * cos(v / 12.0 * 6.2832), 3.0);
	vec3 col = base * pool * vec3(1.0, 0.72, 0.42) * 1.3;
	float lamp = (1.0 - smoothstep(0.012, 0.016, min(abs(a - 0.33), abs(a - 0.67)))) * step(fract(v / 6.0), 0.4);
	col += vec3(1.0, 0.7, 0.35) * lamp * 5.0;
	float marker = (1.0 - smoothstep(0.003, 0.005, min(abs(a - 0.09), abs(a - 0.91)))) * step(fract(v / 8.0), 0.08);
	col += vec3(0.1, 1.0, 0.5) * marker * 3.0;
	ALBEDO = col;
}
