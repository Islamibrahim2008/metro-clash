shader_type spatial;
// آخر محطة - emissive shader: neon, tube lights, lamp heads, windows, signs.
// HDR emission (feeds the Environment glow). Per-object flicker phase, optional vertex color,
// optional per-window variation + "TV flicker" (used by the procedural skyline windows).
render_mode cull_back;

uniform vec4 albedo_color : source_color = vec4(0.04, 0.04, 0.04, 1.0);
uniform vec3 emission_color : source_color = vec3(1.0);
uniform float energy = 2.0;
uniform sampler2D emission_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform bool use_vertex_color = false;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.0;
uniform float flicker_speed = 7.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 1.2;
uniform float cell_size = 0.0;                          // > 0: world-space cells (one per window)
uniform float cell_variation : hint_range(0.0, 1.0) = 0.0;
uniform float tv_flicker : hint_range(0.0, 1.0) = 0.0;
uniform float fresnel_boost : hint_range(0.0, 2.0) = 0.25;
uniform float interior : hint_range(0.0, 1.0) = 1.0;    // fake 3D rooms behind windows (cell_size > 0)
uniform float lights_off : hint_range(0.0, 1.0) = 0.22; // share of dark windows

varying vec3 wpos;
varying float obj_phase;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// interior mapping: trace the view ray into a unit room behind the glass
vec3 room(vec3 wp, vec3 wn, vec3 cam, float h) {
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
	vec3 ray = normalize(wp - cam);
	vec3 rd = vec3(dot(ray, right), ray.y, max(-dot(ray, wn), 0.001));
	rd.x = abs(rd.x) < 0.001 ? 0.001 : rd.x;
	rd.y = abs(rd.y) < 0.001 ? 0.001 : rd.y;
	vec3 p = vec3(fract(vec2(dot(wp, right), wp.y) / cell_size), 0.0);
	vec3 t = (step(vec3(0.0), rd) - p) / rd;
	float d = min(t.x, min(t.y, t.z));
	vec3 q = p + rd * d;
	float shade = 0.5;                                  // side walls
	if (d == t.z) {
		shade = 0.75;                                   // back wall + furniture
		float w = 0.15 + 0.2 * fract(h * 7.3);
		float x = 0.2 + 0.6 * fract(h * 13.7);
		if (abs(q.x - x) < w && q.y < 0.25 + 0.3 * fract(h * 3.1)) shade = 0.22;
	} else if (d == t.y) {
		shade = rd.y > 0.0 ? 1.0 : 0.32;                // ceiling / floor
	}
	float lamp = 1.35 - smoothstep(0.0, 1.1, distance(q, vec3(0.5, 0.95, 0.5)));
	float curtain = 0.0;
	if (fract(h * 5.7) > 0.45) {
		curtain = step(0.32 + 0.15 * fract(h * 11.0), abs(p.x - 0.5));
	}
	float folds = 0.45 + 0.1 * sin(p.x * 70.0);
	return vec3(mix(shade * lamp, folds, curtain));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	obj_phase = hash31(MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec3 base = emission_color;
	if (use_vertex_color) base *= COLOR.rgb;
	if (use_tex) base *= texture(emission_tex, UV).rgb;

	float k = 1.0;
	if (flicker_amount > 0.0) {
		float st = floor(TIME * flicker_speed + obj_phase * 40.0);
		float n = hash31(vec3(st, obj_phase * 91.0, 3.7));
		k -= flicker_amount * smoothstep(0.7, 1.0, n);
	}
	if (pulse_amount > 0.0) {
		k *= 1.0 - pulse_amount * (0.5 + 0.5 * sin(TIME * pulse_speed + obj_phase * 6.2831));
	}
	vec3 tvc = vec3(1.0);
	if (cell_size > 0.0) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 cell = floor((wpos - wn * 0.05) / cell_size);
		float h = hash31(cell);
		k *= 1.0 - cell_variation * h;
		if (interior > 0.0 && abs(wn.y) < 0.5) {
			float h2 = hash31(cell + 19.19);
			vec3 warmth = mix(vec3(1.0, 0.8, 0.55), vec3(0.7, 0.85, 1.1), step(0.78, h2));
			tvc = mix(vec3(1.0), room(wpos, wn, CAMERA_POSITION_WORLD, h2) * warmth, interior);
			if (fract(h2 * 17.0) < lights_off) k *= 0.07;
		}
		if (tv_flicker > 0.0 && h > 0.88) {
			float t = 0.5 + 0.5 * sin(TIME * (6.0 + h * 20.0) + h * 50.0);
			k *= mix(1.0, 0.45 + 0.8 * t, tv_flicker);
			tvc *= mix(vec3(1.0), vec3(0.62, 0.78, 1.15), tv_flicker * t);
		}
	}
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = cell_size > 0.0 ? 0.08 : 0.45;   // window glass reflects
	SPECULAR = 0.5;
	EMISSION = base * tvc * energy * k * (1.0 + fr * fresnel_boost);
}
