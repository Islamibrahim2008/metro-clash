shader_type sky;
// Cairo night sky: blue gradient, moon, stars, drifting clouds, city glow on the horizon.

uniform vec3 zenith_color : source_color = vec3(0.08, 0.13, 0.34);
uniform vec3 mid_color : source_color = vec3(0.17, 0.29, 0.58);
uniform vec3 horizon_color : source_color = vec3(0.55, 0.43, 0.62);
uniform vec3 city_color : source_color = vec3(1.0, 0.55, 0.25);
uniform vec3 moon_dir = vec3(0.37, 0.47, -0.8);
uniform float moon_brightness = 2.4;
uniform float star_brightness = 2.4;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.4;
uniform float sky_energy = 1.25;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, h));
	col = mix(col, zenith_color, smoothstep(0.2, 0.85, h));
	col += city_color * pow(1.0 - clamp(h * 3.5, 0.0, 1.0), 3.0) * 0.22;

	float cloud = smoothstep(1.0 - cloud_cover, 1.25 - cloud_cover, fbm(d.xz / (h + 0.2) * 1.6 + TIME * 0.006));
	cloud *= smoothstep(0.02, 0.16, h);

	vec3 cell = floor(d * 170.0);
	float star = step(0.988, hash31(cell)) * smoothstep(0.45, 0.05, length(fract(d * 170.0) - 0.5));
	float twinkle = 0.7 + 0.3 * sin(TIME * 3.0 + hash31(cell + 7.0) * 40.0);
	col += vec3(0.85, 0.9, 1.0) * star * twinkle * star_brightness * smoothstep(0.05, 0.25, h) * (1.0 - cloud);

	vec3 m = normalize(moon_dir);
	float md = max(dot(d, m), 0.0);
	float disc = smoothstep(0.99925, 0.99945, md);
	float craters = 0.75 + 0.45 * fbm((d.xy - m.xy) * 110.0 + 5.0);
	col += vec3(0.95, 0.95, 0.85) * disc * craters * moon_brightness * (1.0 - cloud * 0.8);
	col += vec3(0.5, 0.6, 0.85) * (pow(md, 250.0) * 0.5 + pow(md, 18.0) * 0.12);

	vec3 cloud_col = mix(mid_color * 1.15, city_color * 0.35 + mid_color * 0.5, pow(1.0 - h, 3.0));
	cloud_col += vec3(0.35, 0.4, 0.55) * pow(md, 6.0);
	col = mix(col, cloud_col, cloud * 0.85);

	col = mix(col, horizon_color * 0.35, smoothstep(0.0, -0.15, d.y));
	COLOR = col * sky_energy;
}
