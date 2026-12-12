shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/vehicle/common.gdshaderinc"
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float wave(vec2 p){
	return fbm(p * 0.09 + vec2(TIME * 0.12, TIME * 0.05)) + fbm(p * 0.33 - vec2(TIME * 0.2, -TIME * 0.11)) * 0.45
		+ sin(dot(p, vec2(0.13, 0.07)) + TIME * 0.9) * 0.12;
}
void fragment(){
	vec2 p = wp.xz;
	float e = 0.6;
	float h = wave(p);
	vec2 g = vec2(wave(p + vec2(e, 0.0)) - h, wave(p + vec2(0.0, e)) - h) / e;
	vec3 n = normalize(vec3(-g.x * 1.6, 1.0, -g.y * 1.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 deep = vec3(0.004, 0.045, 0.075);
	vec3 shallow = vec3(0.02, 0.16, 0.18);
	ALBEDO = mix(deep, shallow, smoothstep(0.55, 0.95, h)) + vec3(0.5) * smoothstep(0.93, 1.05, h);
	ALBEDO = mix(ALBEDO, ALBEDO * 0.5, fres);
	ROUGHNESS = 0.06 + rain_amt * 0.2;
	METALLIC = 0.2;
	SPECULAR = 0.6;
}
