shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// far mountain silhouettes, faded into the horizon haze
uniform vec3 rock : source_color = vec3(0.1, 0.16, 0.2);
uniform vec3 haze : source_color = vec3(0.55, 0.72, 0.92);
uniform float depth_mix = 0.5;
uniform float fog_amount = 0.1;
uniform float snow = 0.0;
varying float height;

float h21(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }

void vertex(){ height = VERTEX.y; }
void fragment(){
	float n = vn(vec2(UV.x * 1.7, height * 0.045)) * 0.6 + vn(vec2(UV.x * 6.0, height * 0.15)) * 0.4;
	vec3 col = rock * (0.75 + 0.5 * n);
	col = mix(col, vec3(0.7, 0.75, 0.82), snow * smoothstep(150.0, 200.0, height + n * 70.0));
	float mist = clamp(depth_mix + 0.4 * (1.0 - smoothstep(-20.0, 110.0, height)), 0.0, 1.0);
	col = mix(col, haze, mist);
	ALBEDO = mix(col, haze, fog_amount);
}
