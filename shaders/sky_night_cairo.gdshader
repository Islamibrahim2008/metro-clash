shader_type sky;
// سماء ليل القاهرة (HD): قبة إنارة المدينة + ضباب الأفق + نجوم ناعمة بأحجام وألوان مختلفة + درب التبانة
// + هلال بتفاصيل سطح + سحب متدرجة بإضاءة من تحت (المدينة) ومن فوق (القمر). كل أسماء المتغيرات القديمة موجودة.

uniform vec3 zenith_color : source_color = vec3(0.012, 0.02, 0.07);
uniform vec3 mid_color : source_color = vec3(0.045, 0.07, 0.17);
uniform vec3 horizon_color : source_color = vec3(0.19, 0.15, 0.2);
uniform vec3 glow_color : source_color = vec3(0.95, 0.5, 0.2);
uniform float glow_strength = 0.5;
uniform vec3 moon_dir = vec3(0.37, 0.47, -0.8);
uniform vec3 moon_color : source_color = vec3(0.95, 0.96, 0.85);
uniform float moon_size = 0.05;
uniform float star_density = 0.012;
uniform float star_brightness = 1.2;
uniform float cloud_cover = 0.5;
uniform float cloud_speed = 0.004;
uniform float posterize = 0.0;            // 0 = smooth (HD). e.g. 28 = old banded PS1 sky

uniform vec3 haze_color : source_color = vec3(0.30, 0.22, 0.20);   // Cairo smog at the horizon
uniform float haze_amount : hint_range(0.0, 1.0) = 0.3;
uniform float moon_brightness = 1.6;
uniform float cloud_light = 1.0;
uniform float milky_way : hint_range(0.0, 1.0) = 0.3;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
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

// one layer of soft round stars; the sphere cuts the 3D cells at random depths -> natural size variety
vec3 star_layer(vec3 d, float scale, float density, float size, float seed, float tw_speed) {
	vec3 p = d * scale;
	vec3 ip = floor(p);
	vec3 h = hash33(ip + seed);
	if (h.x > density) {
		return vec3(0.0);
	}
	vec3 off = (hash33(ip + seed + 17.3) - 0.5) * 0.5;
	float dist = length(fract(p) - 0.5 - off);
	float core = smoothstep(size, 0.0, dist);
	float mag = 0.3 + 0.7 * h.y * h.y;
	float tw = 0.78 + 0.22 * sin(TIME * tw_speed * (0.5 + h.z) + h.y * 80.0);
	vec3 tint = mix(vec3(1.0, 0.82, 0.62), vec3(0.72, 0.85, 1.0), h.z);
	return tint * core * core * mag * tw;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float t = clamp(h, 0.0, 1.0);

	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, t));
	col = mix(col, zenith_color, smoothstep(0.18, 0.95, t));

	// city light dome, brighter in patches (districts) + smog hugging the horizon
	float g = pow(1.0 - clamp(abs(h) * 2.4, 0.0, 1.0), 3.0);
	float patchy = 0.75 + 0.5 * fbm(d.xz * 2.0 + 3.0);
	col += glow_color * g * glow_strength * patchy;
	col = mix(col, haze_color, haze_amount * exp(-t * 7.0));

	vec3 below = horizon_color * 0.55 + glow_color * g * glow_strength * 0.5;

	if (h > -0.03) {
		vec3 m = normalize(moon_dir);
		float md = dot(d, m);

		// clouds: smooth, lit orange from below by the city, silver edges from the moon
		float horizon_fade = smoothstep(0.0, 0.14, h);
		vec2 cuv = d.xz / (h + 0.18) * 1.5 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.3);
		float n = fbm(cuv);
		float dens = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, n);
		vec2 ldir = normalize(m.xz + vec2(0.0001));
		float n2 = fbm(cuv + ldir * 0.1);
		float edge = clamp((n - n2) * 5.0 + 0.4, 0.0, 1.0);
		float c = dens * horizon_fade;
		float city = pow(1.0 - t, 2.2);
		vec3 ccol = mix(vec3(0.045, 0.055, 0.11), glow_color * 0.55, city);
		float mvis = smoothstep(-0.15, 0.25, m.y);
		ccol += moon_color * cloud_light * mvis * (0.05 + 0.5 * edge * dens) * (0.25 + pow(max(md, 0.0), 3.0));

		// stars + milky way (skipped when the sky is baked into the reflection cubemap)
		if (!AT_CUBEMAP_PASS) {
			vec3 st = star_layer(d, 60.0, star_density * 8.0, 0.26, 1.0, 2.5) * 1.5;
			st += star_layer(d, 150.0, star_density * 14.0, 0.24, 7.0, 3.5) * 1.0;
			st += star_layer(d, 340.0, star_density * 30.0, 0.22, 13.0, 5.0) * 0.6;
			float vis = smoothstep(0.04, 0.4, h);
			col += st * star_brightness * vis * (1.0 - c);

			vec3 axis = normalize(vec3(0.3, 0.8, 0.5));
			float band = exp(-pow(dot(d, axis) * 4.5, 2.0));
			float dust = fbm(d.xz * 6.0 + d.y * 3.0);
			col += vec3(0.30, 0.36, 0.55) * band * (0.3 + dust) * milky_way * 0.12 * vis * (1.0 - c) * (1.0 - city * 0.8);
		}

		// crescent moon with surface detail, soft edge, earthshine and halo
		float ang = acos(clamp(md, -1.0, 1.0));
		float disc = 1.0 - smoothstep(moon_size * 0.96, moon_size, ang);
		vec3 side = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
		vec3 cdir = normalize(m + side * moon_size * 0.55);
		float ang2 = acos(clamp(dot(d, cdir), -1.0, 1.0));
		float cut = 1.0 - smoothstep(moon_size * 0.9, moon_size * 0.93, ang2);
		float lit = disc * (1.0 - cut);
		vec3 up2 = cross(side, m);
		vec2 mu = vec2(dot(d, side), dot(d, up2)) / moon_size;
		float maria = 0.8 + 0.35 * fbm(mu * 2.5 + 11.0);
		float halo = pow(max(md, 0.0), 300.0) * 0.5 + pow(max(md, 0.0), 60.0) * 0.12 + pow(max(md, 0.0), 12.0) * 0.05;
		col += moon_color * halo * (1.0 - c * 0.85);
		col += moon_color * disc * cut * 0.05;
		col = mix(col, moon_color * moon_brightness * maria, lit * (1.0 - c * 0.75));

		col = mix(col, ccol, c * 0.88);
	}

	col = mix(below, col, smoothstep(-0.02, 0.02, h));

	if (posterize > 1.0) {
		col = floor(col * posterize + 0.5) / posterize;
	} else if (!AT_CUBEMAP_PASS) {
		col += (hash21(FRAGCOORD.xy + fract(TIME) * 37.0) - 0.5) * (1.5 / 255.0);
	}
	COLOR = col;
}