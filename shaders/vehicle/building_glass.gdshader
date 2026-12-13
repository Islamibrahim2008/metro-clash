shader_type spatial;
#include "res://shaders/vehicle/common.gdshaderinc"

varying vec3 wp;
varying vec3 bo;

void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bo = MODEL_MATRIX[3].xyz;
}

void fragment(){
	vec2 cell = vec2(floor((wp.x + wp.z) / 1.45), floor(wp.y / 3.0));
	float r = hash21(cell + floor(bo.xz * 0.25) * 19.3);
	float lit = step(0.56, r) * smoothstep(0.05, 0.25, night);
	vec3 glow = mix(vec3(1.0, 0.65, 0.28), vec3(0.72, 0.86, 1.0), step(0.84, fract(r * 7.3)));
	ALBEDO = vec3(0.03, 0.05, 0.075) * (1.0 - 0.15 * wetness);
	ROUGHNESS = mix(0.08, 0.03, wetness);
	METALLIC = 0.55;
	SPECULAR = 0.85;
	EMISSION = glow * lit * night * (0.75 + 1.15 * fract(r * 13.1));
}
