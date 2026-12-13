shader_type sky;
// سما نهار/ليل/غروب: تدرج جوي + شمس HDR + هالة + سحب مضاءة من الشمس + نجوم وقمر بالليل + قبة إنارة المدينة.
// كل الـ uniforms بيحركها DayNightCycle.

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 zenith_col : source_color = vec3(0.012, 0.02, 0.07);
uniform vec3 horizon_col : source_color = vec3(0.19, 0.15, 0.2);
uniform vec3 ground_col : source_color = vec3(0.04, 0.035, 0.04);
uniform vec3 sun_col : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 city_glow : source_color = vec3(0.95, 0.5, 0.2);
uniform vec3 moon_col : source_color = vec3(0.95, 0.96, 0.85);
uniform float night : hint_range(0.0, 1.0) = 1.0;
uniform float day : hint_range(0.0, 1.0) = 0.0;
uniform float twilight : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_speed = 0.004;
uniform float sun_size = 0.03;        // نصف قطر زاوي بالراديان (مبالغ فيه شوية للشكل)
uniform float sun_energy = 14.0;
uniform float moon_size = 0.045;
uniform float moon_brightness = 1.6;
uniform float star_brightness = 1.2;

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
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s;
}

vec3 star_layer(vec3 d, float scale, float density, float size, float seed) {
	vec3 p = d * scale;
	vec3 ip = floor(p);
	vec3 h = hash33(ip + seed);
	if (h.x > density) {
		return vec3(0.0);
	}
	vec3 off = (hash33(ip + seed + 17.3) - 0.5) * 0.5;
	float dist = length(fract(p) - 0.5 - off);
	float core = smoothstep(size, 0.0, dist);
	float tw = 0.78 + 0.22 * sin(TIME * (0.5 + h.z) * 2.0 + h.y * 80.0);
	vec3 tint = mix(vec3(1.0, 0.82, 0.62), vec3(0.72, 0.85, 1.0), h.z);
	return tint * core * core * (0.3 + 0.7 * h.y * h.y) * tw;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float t = clamp(h, 0.0, 1.0);
	float sd = clamp(dot(d, sun_dir), 0.0, 1.0);

	// تدرج الجو
	vec3 col = mix(horizon_col, zenith_col, pow(t, 0.45));
	// تشتت الشمس (Mie) + حزام الغروب
	float mie = pow(sd, 6.0) * 0.35 + pow(sd, 48.0) * 0.9;
	col += sun_col * mie * (day * 0.7 + twilight * 1.3) * (1.0 - t * 0.5);
	col += vec3(0.9, 0.42, 0.34) * exp(-t * 9.0) * twilight * 0.22 * (1.0 - sd * 0.6);
	// قبة إنارة المدينة بالليل
	col += city_glow * exp(-abs(h) * 7.0) * 0.32 * night;

	if (h < 0.0) {
		col = mix(horizon_col * 0.9, ground_col, smoothstep(0.0, -0.25, h));
	}

	if (!AT_CUBEMAP_PASS && h > -0.02) {
		float vis = smoothstep(-0.02, 0.04, h);
		// نجوم (بتختفي مع النهار والسحب)
		float starvis = night * vis * smoothstep(0.0, 0.12, h);
		vec3 stars = vec3(0.0);
		if (starvis > 0.01) {
			stars = (star_layer(d, 70.0, 0.05, 0.3, 1.0) + star_layer(d, 130.0, 0.04, 0.26, 7.0) * 0.8) * star_brightness * 3.0;
		}
		// قمر
		float ma = acos(clamp(dot(d, moon_dir), -1.0, 1.0));
		float mdisk = 1.0 - smoothstep(moon_size * 0.9, moon_size, ma);
		float mtex = 0.8 + 0.2 * vnoise(d.xz * 40.0 + d.y * 25.0);
		vec3 moon = moon_col * (mdisk * mtex * moon_brightness + exp(-ma * 22.0) * 0.18) * night * step(-0.05, moon_dir.y);

		// شمس HDR + هالة (الـ glow بيلقط القيم فوق الـ threshold)
		float sa = acos(clamp(dot(d, sun_dir), -1.0, 1.0));
		float sdisk = 1.0 - smoothstep(sun_size * 0.85, sun_size, sa);
		vec3 sun = sun_col * (sdisk * sun_energy + exp(-sa * 14.0) * 1.6 + exp(-sa * 4.0) * 0.3) * step(-0.12, sun_dir.y);

		// سحب
		vec2 uv = d.xz / (h + 0.18);
		vec2 w = vec2(TIME * cloud_speed * 9.0, TIME * cloud_speed * 3.0);
		float f = fbm(uv * 0.9 + w);
		float lo = 1.0 - cloud_cover;
		float dens = smoothstep(lo, lo + 0.28, f) * smoothstep(0.0, 0.16, h);
		float f2 = fbm(uv * 0.9 + w + sun_dir.xz * 0.09);
		float shade = clamp((f - f2) * 5.0 + 0.62, 0.25, 1.25);
		vec3 day_cloud = mix(vec3(0.55, 0.6, 0.7), vec3(1.0, 0.99, 0.96), shade * 0.85);
		vec3 tw_cloud = mix(sun_col, vec3(0.55, 0.35, 0.4), 1.0 - shade) * 0.9;
		vec3 night_cloud = vec3(0.03, 0.04, 0.08) + city_glow * 0.05 * (1.0 - t) + moon_col * 0.04 * shade;
		vec3 ccol = mix(night_cloud, day_cloud, day);
		ccol = mix(ccol, tw_cloud, twilight * 0.6);

		col += (moon + sun) * vis * (1.0 - dens * 0.85);
		col += stars * starvis * (1.0 - dens);
		col = mix(col, ccol, dens * 0.92);
	}

	COLOR = col;
}