shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/vehicle/common.gdshaderinc"

// UV = (lateral metres, distance metres), UV2 = (plaza push, plaza distance)

// expanding rain rings, returns the slope of the water surface
vec2 ripples(vec2 p, float t){
	vec2 g = vec2(0.0);
	for (int k = 0; k < 2; k++){
		vec2 q = p * (1.6 + float(k) * 0.7) + float(k) * 7.3;
		vec2 c = floor(q);
		vec2 f = fract(q) - 0.5;
		f -= (vec2(hash21(c), hash21(c + 3.1)) - 0.5) * 0.5;
		float ph = fract(t * 1.3 + hash21(c + 9.7));
		float d = length(f);
		float ring = sin((d - ph * 0.5) * 45.0) * smoothstep(0.09, 0.0, abs(d - ph * 0.5)) * (1.0 - ph);
		g += f / max(d, 0.001) * ring;
	}
	return g;
}

void fragment(){
	float x = UV.x;
	float v = UV.y;
	float ax = abs(x);
	float q = ax - UV2.x;            // lane coordinate, follows the plaza bend
	vec2 p = vec2(x, v);
	float grain = vnoise(p * 9.0) * 0.5 + vnoise(p * 35.0) * 0.5;
	float patchy = fbm(p * vec2(0.45, 0.12));
	vec3 col = vec3(0.045) + vec3(0.055) * grain + vec3(0.025) * patchy;
	float tyre = 1.0 - smoothstep(0.0, 0.5, min(min(abs(q - 0.95), abs(q - 2.55)), min(abs(q - 4.45), abs(q - 6.05))));
	col *= 1.0 - 0.22 * tyre;
	float rough = mix(0.9, 0.62, tyre * 0.7);
	// cracks
	float cr = 1.0 - smoothstep(0.0, 0.035, abs(fbm(p * 0.7) - 0.5));
	col *= 1.0 - 0.45 * cr * step(0.55, vnoise(p * 0.08));

	// markings
	float wear = 0.65 + 0.35 * vnoise(p * 5.0);
	float dash = step(fract(v / 12.0), 0.45);
	float lane = (1.0 - smoothstep(0.06, 0.09, abs(q - 3.5))) * dash;
	float centre = 1.0 - smoothstep(0.06, 0.09, abs(q - 0.14));
	float edge = 1.0 - smoothstep(0.08, 0.11, abs(q - 7.05));
	float pd = abs(UV2.y);
	float cross_w = step(48.0, pd) * step(pd, 52.0) * step(fract(x / 1.1), 0.55) * step(ax, 7.0);
	float stop_l = (1.0 - smoothstep(0.15, 0.2, abs(pd - 53.5))) * step(ax, 7.0) * step(0.2, ax) * step(0.0, -UV2.y * x);
	float white = max(max(lane, edge), max(cross_w, stop_l)) * wear;
	col = mix(col, vec3(0.78), white);
	col = mix(col, vec3(0.85, 0.6, 0.08), centre * wear);
	rough = mix(rough, 0.55, max(white, centre));

	// rain: darkening, puddles in the ruts, mirror-like water
	float low = fbm(p * vec2(0.22, 0.09) + 31.0) + tyre * 0.12;
	float puddle = smoothstep(0.62, 0.70, low) * wetness;
	float film = wetness * (1.0 - puddle);
	col *= 1.0 - 0.45 * film;
	col = mix(col, col * 0.35, puddle);
	rough = mix(rough, 0.16 + 0.12 * grain, film);
	rough = mix(rough, 0.02, puddle);

	vec2 slope = (vec2(vnoise(p * 14.0), vnoise(p * 14.0 + 5.0)) - 0.5) * 0.35 * (1.0 - wetness * 0.9);
	if (rain_amt > 0.01) {
		slope += ripples(p, TIME) * rain_amt * (0.25 + 0.75 * puddle) * 0.55;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.7, wetness);
	NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;
}
