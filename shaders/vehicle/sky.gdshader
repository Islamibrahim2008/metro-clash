shader_type sky;
uniform vec3 top_color : source_color = vec3(0.25, 0.45, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.65, 0.78, 0.92);
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 sun_dir = vec3(0.0, 0.5, -0.5);
uniform float cloud_cover = 0.4;
uniform float night_amt = 0.0;
uniform float flash = 0.0;
uniform vec2 cloud_offset = vec2(0.0);
uniform vec3 city_glow = vec3(0.0);   // warm sodium haze from the city below

float h(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p){ float a = 0.5; float r = 0.0; for (int i = 0; i < 5; i++){ r += a*vn(p); p = p*2.07 + 13.7; a *= 0.5; } return r; }

void sky(){
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(up, 0.45));
	vec3 sd = normalize(sun_dir);
	float mu = max(dot(EYEDIR, sd), 0.0);
	float sun_vis = smoothstep(-0.08, 0.05, sd.y) * (1.0 - smoothstep(0.55, 0.95, cloud_cover));
	col += sun_color * (pow(mu, 8.0) * 0.25 + pow(mu, 180.0) * 0.7) * sun_vis;
	col += sun_color * smoothstep(0.99965, 0.99985, mu) * 14.0 * sun_vis;

	// stars and moon
	if (night_amt > 0.01) {
		vec2 sp = EYEDIR.xz / (EYEDIR.y + 0.25) * 160.0;
		float st = step(0.985, h(floor(sp))) * smoothstep(0.45, 0.0, length(fract(sp) - 0.5));
		col += vec3(st) * night_amt * 1.6 * up * (1.0 - cloud_cover);
		vec3 md = normalize(vec3(-sd.x, max(-sd.y, 0.35), -sd.z));
		float m = dot(EYEDIR, md);
		col += vec3(0.75, 0.8, 0.95) * (smoothstep(0.99955, 0.99975, m) * 2.5 + pow(max(m, 0.0), 300.0) * 0.25) * night_amt * (1.0 - cloud_cover * 0.8);
	}

	// clouds
	if (EYEDIR.y > 0.0) {
		vec2 cp = EYEDIR.xz / (EYEDIR.y + 0.12) * 1.4 + cloud_offset;
		float d = fbm(cp);
		float d2 = fbm(cp + sd.xz * 0.18);
		float c = smoothstep(1.0 - cloud_cover * 0.95, 1.22 - cloud_cover * 0.75, d);
		float lit = clamp(0.62 + (d - d2) * 3.0, 0.0, 1.0);
		vec3 ccol = mix(horizon_color * 0.55, mix(vec3(0.95), sun_color, 0.35), lit);
		ccol = mix(ccol, horizon_color * mix(0.85, 0.45, lit * 0.3), smoothstep(0.6, 1.0, cloud_cover));
		ccol *= mix(1.0, 0.12, night_amt);
		ccol += sun_color * pow(mu, 6.0) * (1.0 - c) * 0.6 * sun_vis;
		col = mix(col, ccol, c * smoothstep(0.0, 0.16, EYEDIR.y));
	}
	// night light pollution: strongest right on the horizon, gone by ~40 deg up
	col += city_glow * pow(1.0 - clamp(EYEDIR.y, 0.0, 1.0), 4.0) * 1.4;
	col = mix(col, horizon_color * 0.55, smoothstep(0.0, -0.25, EYEDIR.y));
	col += vec3(0.55, 0.6, 0.8) * flash * (0.3 + up);
	COLOR = col;
}
