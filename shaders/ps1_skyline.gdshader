shader_type spatial;
// آخر محطة - far skyline buildings (procedural Egyptian blocks + glb skyline models).
// Lit by the moon/ambient + baked-night self glow from the atlas, city-haze at the bottom, fog-aware.
// + شبابيك متولّدة بالشيدر: منورة (أصفر دافي / أبيض نيون / أزرق تلفزيون بيرمش) ومطفية، كل شقة بقيمة ثابتة.
render_mode cull_disabled;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float brightness = 0.85;
uniform float albedo_k = 0.55;
uniform float self_glow = 0.4;
uniform vec3 haze_color : source_color = vec3(0.34, 0.2, 0.12);
uniform float haze_amount : hint_range(0.0, 1.0) = 0.35;
uniform float haze_height = 55.0;
uniform float ground_y = -1.0;

group_uniforms day_night;
uniform float night_amount : hint_range(0.0, 1.0) = 1.0; // بيتحكم فيه DayNightCycle (1 = ليل، شبابيك منورة)
uniform float day_amount : hint_range(0.0, 1.0) = 0.0;   // 1 = نهار (الخامة الليلية بتتفتّح والتوهج الذاتي بيقل)
uniform float day_albedo_boost = 2.6;
uniform float day_self_glow = 0.08;

group_uniforms apartment_lights;
uniform bool windows_on = true;
uniform vec2 win_cell = vec2(4.0, 3.3);               // عرض x ارتفاع الشقة بالمتر (الدور = 3.3)
uniform vec2 win_margin = vec2(0.0, 0.0);            // هامش حوالين الشباك (نسبة من الخلية)
uniform float win_emission : hint_range(0.0, 6.0) = 1.2;
uniform bool use_gate = true;                          // إضاءة بس في الفتحات الغامقة من الخامة
uniform float gate_ratio : hint_range(0.1, 0.95) = 0.55; // أقل = فتحات أغمق بس
uniform float gate_mip : hint_range(2.0, 9.0) = 6.0;      // حجم الجوار المقارن بيه
uniform float lit_ratio : hint_range(0.0, 1.0) = 0.3; // نسبة الشقق المنورة
uniform float dark_dim : hint_range(0.0, 1.0) = 0.5;   // تغميق الشبابيك المطفية (للتباين)
uniform float tv_flicker_speed = 7.0;
uniform float fade_start = 260.0;                      // بعد المسافة دي الشبابيك بتتحول لتوهج متوسط (يمنع الرعشة)
uniform float fade_end = 520.0;
uniform vec3 warm_col : source_color = vec3(1.0, 0.72, 0.32);
uniform vec3 neon_col : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 tv_col : source_color = vec3(0.25, 0.45, 1.0);
uniform vec3 orange_col : source_color = vec3(1.0, 0.5, 0.18);

varying vec3 wpos;
varying float vdist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vdist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec3 t = texture(atlas, UV).rgb * COLOR.rgb * tint * brightness;
	float h = clamp((wpos.y - ground_y) / haze_height, 0.0, 1.0);
	float haze = (1.0 - h) * haze_amount;
	vec3 col = mix(t, haze_color * (0.4 + dot(t, vec3(0.33))), haze * 0.55);
	vec3 emis = col * self_glow * mix(1.0, day_self_glow / max(self_glow, 0.001), day_amount) + haze_color * haze * 0.12 * (1.0 - day_amount * 0.7);
	vec3 alb = col;

	if (windows_on) {
		// نورمال مسطّح من المشتقات (الـ NORMAL المتدرج كان بيعمل تشويش/نقط)
		vec3 fn = normalize(cross(dFdx(wpos), dFdy(wpos)));
		if (abs(fn.y) < 0.5) {
			// الجدار متحاذي مع محور X أو Z (العمارات yaw مضبوط على 90 درجة)
			bool along_x = abs(fn.z) > abs(fn.x);
			float u = along_x ? wpos.x : wpos.z;
			float side = along_x ? sign(fn.z) : sign(fn.x) * 2.0;
			vec2 g = vec2(u / win_cell.x, (wpos.y - ground_y) / win_cell.y);
			vec2 id = floor(g);
			vec2 f = fract(g);
			float inside = step(win_margin.x, f.x) * step(f.x, 1.0 - win_margin.x)
				* step(win_margin.y, f.y) * step(f.y, 1.0 - win_margin.y);
			float seed = side * 7.31 + (along_x ? floor(wpos.z / 3.0) : floor(wpos.x / 3.0)) * 0.37;
			float r = hash21(id + seed);
			// مناطق: كتل عمارات أنور من غيرها، وأدوار كاملة بتميل لنفس الحالة
			float zone = hash21(vec2(floor(u / (win_cell.x * 5.0)), 3.0) + seed) - 0.5;
			float floor_bias = hash21(vec2(id.y, floor(u / (win_cell.x * 5.0))) + seed + 9.0) - 0.5;
			float thr = clamp(lit_ratio + zone * 0.3 + floor_bias * 0.15, 0.05, 0.9);
			float lit = step(r, thr);
			float k = r / max(thr, 0.001);
			vec3 wc = warm_col;
			wc = mix(wc, orange_col, step(0.88, k));
			wc = mix(wc, neon_col, step(0.72, k) * step(k, 0.88));
			float is_tv = step(0.58, k) * step(k, 0.72);
			wc = mix(wc, tv_col, is_tv);
			float flick = 0.8 + 0.2 * sin(TIME * tv_flicker_speed + r * 80.0) * sin(TIME * 2.3 + r * 13.0);
			float pwr = mix(1.0, flick, is_tv);
			// الإضاءة بس جوه الفتحات الغامقة في الخامة (شبابيك/بلكونات) عشان تتحاذى مع الشكل الحقيقي
			// الفتحة = تكسل أغمق بوضوح من متوسط اللي حواليه (نسبي، مش رقم ثابت)
			float lum = dot(texture(atlas, UV).rgb, vec3(0.333));
			float around = dot(textureLod(atlas, UV, gate_mip).rgb, vec3(0.333));
			float ratio = lum / max(around, 0.015);
			float gate = use_gate ? 1.0 - smoothstep(gate_ratio * 0.75, gate_ratio, ratio) : 1.0;
			float dist_fade = smoothstep(fade_start, fade_end, vdist);
			float m = inside * gate;
			emis += wc * pwr * win_emission * lit * m * (1.0 - dist_fade * 0.6) * night_amount;
			alb *= 1.0 - dark_dim * (1.0 - lit) * m * (1.0 - dist_fade) * night_amount;
		}
	}

	ALBEDO = alb * albedo_k * mix(1.0, day_albedo_boost, day_amount);
	EMISSION = emis;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
