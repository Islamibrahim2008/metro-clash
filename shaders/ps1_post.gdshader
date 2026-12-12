shader_type canvas_item;

// ============================================================
// LAST STOP - POST PROCESS (v2, optimized)
// Godot 4.7, screen shader. Every old uniform name is kept.
// Pipeline: AA+sharpen (shared taps) > chroma > bloom (mip taps) > grade > vignette/flash > quantize/dither > grain
// ~15 texture reads on average (was ~36): FXAA exits early on flat pixels, sharpen reuses the AA taps,
// bloom uses 2 taps per mip level instead of 4.
// ============================================================

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

// ---- retro (0 = off)
uniform float pixel_height = 0.0;
uniform float color_levels = 0.0;
uniform float dither_strength = 1.0;   // 0 = dithering off
uniform float scanlines = 0.0;

// ---- image quality
uniform float fxaa_strength : hint_range(0.0, 1.0) = 1.0;
uniform float sharpen : hint_range(0.0, 1.0) = 0.25;
uniform float bloom_strength : hint_range(0.0, 2.0) = 0.35;
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.6;
uniform vec3 bloom_tint : source_color = vec3(1.0, 0.88, 0.7);
uniform int bloom_taps : hint_range(1, 5) = 4;           // mip levels used (cost)
uniform float chroma_aberration = 0.0007;
uniform float grain = 0.012;                              // 0 = off
uniform float grain_size : hint_range(1.0, 4.0) = 1.0;

// ---- grading (driven per environment by the PostFX autoload)
uniform float exposure = 1.0;
uniform float vignette = 0.28;
uniform float saturation = 1.1;
uniform float contrast = 1.08;
uniform float vibrance : hint_range(-1.0, 1.0) = 0.0;     // boosts only dull colours
uniform float highlight_soft : hint_range(0.0, 1.0) = 0.35; // soft highlight roll-off
uniform vec3 tint : source_color = vec3(1.0, 0.99, 1.02);
uniform vec3 shadow_tone : source_color = vec3(0.84, 0.91, 1.08);
uniform vec3 mid_tone : source_color = vec3(1.0);
uniform vec3 light_tone : source_color = vec3(1.1, 1.0, 0.84);
uniform float grade_amount : hint_range(0.0, 1.0) = 0.5;
uniform vec3 black_lift : source_color = vec3(0.008, 0.007, 0.016);

// ---- camera motion blur (driven by the PostFX autoload)
uniform vec2 motion_vec = vec2(0.0);
uniform float motion_zoom = 0.0;

// ---- damage / event flash (edges first)
uniform vec3 flash_color : source_color = vec3(0.8, 0.05, 0.05);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

// ---- cinematic extras (all off by default, driven by the Gfx autoload)
uniform float lens_rain : hint_range(0.0, 1.0) = 0.0;     // drops sliding on the lens
uniform float speed_blur : hint_range(0.0, 1.0) = 0.0;    // radial blur for chases / dashes
uniform float shafts : hint_range(0.0, 1.0) = 0.0;        // light shafts toward sun_uv
uniform vec2 sun_uv = vec2(0.5, 0.3);
uniform vec3 shaft_color : source_color = vec3(1.0, 0.75, 0.5);
uniform float streak : hint_range(0.0, 1.0) = 0.0;        // anamorphic horizontal flares on neon / lamps
uniform vec3 streak_tint : source_color = vec3(0.55, 0.75, 1.0);

const float BAYER[16] = {
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
};

vec2 get_screen_pixel_size() {
	return 1.0 / vec2(textureSize(screen_tex, 0));
}

vec3 scr(vec2 uv, float lod) {
	return textureLod(screen_tex, uv, lod).rgb;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// raindrops sliding down the lens: xy = uv offset, z = coverage
vec3 drops(vec2 uv, float scale, float t) {
	vec2 g = uv * vec2(scale * 1.78, scale);
	g.y -= t * 0.25 * hash12(vec2(floor(g.x), 1.0));
	vec2 c = floor(g);
	vec2 f = fract(g) - 0.5 - (vec2(hash12(c), hash12(c + 5.0)) - 0.5) * 0.6;
	float life = fract(t * 0.35 + hash12(c + 2.0));
	float r = max(0.17 * hash12(c + 8.0) * (1.0 - life), 0.002);
	float m = step(0.72, hash12(c + 3.0)) * (1.0 - smoothstep(r * 0.55, r, length(f)));
	return vec3(-f * m * 0.12, m);
}

// FXAA (early exit on flat pixels) + sharpen sharing the same 5 taps
vec3 aa_sharpen(vec2 uv, vec2 px, out vec3 base) {
	vec3 m = scr(uv, 0.0);
	vec3 nw = scr(uv + vec2(-px.x, -px.y), 0.0);
	vec3 ne = scr(uv + vec2(px.x, -px.y), 0.0);
	vec3 sw = scr(uv + vec2(-px.x, px.y), 0.0);
	vec3 se = scr(uv + vec2(px.x, px.y), 0.0);
	base = m;

	float lm = luma(m);
	float lnw = luma(nw);
	float lne = luma(ne);
	float lsw = luma(sw);
	float lse = luma(se);
	float lmin = min(lm, min(min(lnw, lne), min(lsw, lse)));
	float lmax = max(lm, max(max(lnw, lne), max(lsw, lse)));

	vec3 col = m;
	if (fxaa_strength > 0.0 && (lmax - lmin) >= max(0.0312, lmax * 0.125)) {
		vec2 dir;
		dir.x = -((lnw + lne) - (lsw + lse));
		dir.y = ((lnw + lsw) - (lne + lse));
		float reduce = max((lnw + lne + lsw + lse) * (0.25 * 0.125), 1.0 / 128.0);
		float rcp = 1.0 / (min(abs(dir.x), abs(dir.y)) + reduce);
		dir = clamp(dir * rcp, vec2(-8.0), vec2(8.0)) * px;
		vec3 a = 0.5 * (scr(uv + dir * (1.0 / 3.0 - 0.5), 0.0) + scr(uv + dir * (2.0 / 3.0 - 0.5), 0.0));
		vec3 b = a * 0.5 + 0.25 * (scr(uv + dir * -0.5, 0.0) + scr(uv + dir * 0.5, 0.0));
		float lb = luma(b);
		col = mix(m, (lb < lmin || lb > lmax) ? a : b, fxaa_strength);
	}
	if (sharpen > 0.0) {
		col += (m - (nw + ne + sw + se) * 0.25) * sharpen * 1.2;
	}
	return col;
}

// Bloom from the screen mip chain: 2 taps per level.
vec3 bloom(vec2 uv, vec2 spx) {
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int i = 0; i < bloom_taps; i++) {
		float lod = float(i) + 2.5;
		float sgn = (i % 2 == 0) ? 1.0 : -1.0;
		vec2 o = spx * exp2(lod) * 0.5 * vec2(1.0, sgn);
		vec3 s = (scr(uv + o, lod) + scr(uv - o, lod)) * 0.5;
		float w = 1.0 / (1.0 + float(i) * 0.7);
		acc += s * smoothstep(bloom_threshold, bloom_threshold + 0.3, luma(s)) * w;
		wsum += w;
	}
	return acc / max(wsum, 0.0001);
}

void fragment() {
	vec2 screen_px = get_screen_pixel_size();
	vec2 uv = SCREEN_UV;
	vec2 px = screen_px;
	vec2 cell = floor(SCREEN_UV / screen_px);

	if (pixel_height > 1.0) {
		float aspect = screen_px.y / screen_px.x;
		vec2 res = vec2(floor(pixel_height * aspect + 0.5), pixel_height);
		cell = floor(SCREEN_UV * res);
		uv = (cell + 0.5) / res;
		px = 1.0 / res;
	}
	vec2 q = SCREEN_UV - 0.5;

	if (lens_rain > 0.01) {
		vec3 dr = drops(uv, 11.0, TIME) + drops(uv, 23.0, TIME * 1.3 + 4.0);
		uv += dr.xy * lens_rain;
	}

	vec3 base;
	vec3 col = aa_sharpen(uv, px, base);

	if (chroma_aberration > 0.0) {
		vec2 o = q * length(q) * chroma_aberration * 6.0;
		col.r += scr(uv + o, 0.0).r - base.r;
		col.b += scr(uv - o, 0.0).b - base.b;
	}

	if (speed_blur > 0.01) {
		vec2 sdir = uv - vec2(0.5, 0.52);
		float samt = speed_blur * smoothstep(0.12, 0.62, length(sdir)) * 0.05;
		float jit = hash12(cell) - 0.5;
		vec3 acc = col;
		for (int i = 1; i < 8; i++) {
			acc += scr(uv - sdir * samt * (float(i) + jit) / 7.0, 0.0);
		}
		col = acc / 8.0;
	}

	vec2 mv = motion_vec + (uv - 0.5) * motion_zoom;
	mv *= smoothstep(0.08, 0.35, length((uv - vec2(0.5, 0.6)) * vec2(1.6, 1.0)));   // hero stays sharp
	if (length(mv) > 0.001) {
		float mjit = hash12(cell) - 0.5;
		vec3 macc = col;
		for (int i = 0; i < 8; i++) {
			macc += scr(uv + mv * ((float(i) + mjit) / 7.0 - 0.5), 0.0);
		}
		col = macc / 9.0;
	}

	if (bloom_strength > 0.0) {
		col += bloom(uv, screen_px) * bloom_tint * bloom_strength;
	}

	if (streak > 0.0) {
		vec3 sacc = vec3(0.0);
		for (int i = -3; i <= 3; i++) {
			if (i == 0) {
				continue;
			}
			vec3 t = scr(uv + vec2(float(i) * px.x * 14.0, 0.0), 2.0);
			sacc += t * smoothstep(0.7, 1.0, luma(t)) * (1.0 - abs(float(i)) / 4.0);
		}
		col += sacc * streak_tint * streak * 0.18;
	}

	if (shafts > 0.01) {
		vec2 stp = (sun_uv - uv) / 24.0;
		vec2 p = uv + stp * hash12(cell);
		float sh = 0.0;
		float w = 1.0;
		for (int i = 0; i < 24; i++) {
			sh += smoothstep(0.75, 1.0, luma(scr(p, 2.0))) * w;
			w *= 0.93;
			p += stp;
		}
		col += shaft_color * sh * 0.04 * shafts * (1.0 - smoothstep(0.2, 1.1, length(uv - sun_uv)));
	}

	// ---- grade
	col *= exposure;
	col = mix(col, col / (1.0 + max(col - 0.85, vec3(0.0)) * 1.5), highlight_soft);

	float l = luma(col);
	float sat_c = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
	float vw = vibrance * (1.0 - clamp(sat_c * 2.0, 0.0, 1.0));
	col = mix(vec3(l), col, max(saturation * (1.0 + vw), 0.0));
	col = (col - 0.45) * contrast + 0.45;

	float l2 = luma(col);
	vec3 grade = mix(mix(shadow_tone, mid_tone, smoothstep(0.0, 0.4, l2)), light_tone, smoothstep(0.35, 0.85, l2));
	col = mix(col, col * grade, grade_amount);
	col += black_lift;
	col *= tint;

	col *= 1.0 - dot(q, q) * vignette * 2.0;

	if (flash_amount > 0.0) {
		col = mix(col, flash_color, flash_amount * (0.15 + clamp(dot(q, q) * 3.5, 0.0, 0.85)));
	}

	// ---- quantize + dither (optional)
	if (color_levels > 1.0) {
		if (dither_strength > 0.0) {
			int bx = int(mod(cell.x, 4.0));
			int by = int(mod(cell.y, 4.0));
			float dth = BAYER[by * 4 + bx] / 16.0 - 0.5;
			col += dth * dither_strength / color_levels;
		}
		col = floor(col * color_levels + 0.5) / color_levels;
	} else if (dither_strength > 0.0) {
		float t = fract(TIME);
		float tpdf = hash12(cell + t * 61.0) + hash12(cell * 1.37 + 17.0 + t * 29.0) - 1.0;
		col += tpdf * dither_strength / 255.0;
	}

	// ---- film grain (optional)
	if (grain > 0.0) {
		float n = hash12(floor(cell / grain_size) + fract(TIME * 7.0) * 113.0);
		col += (n - 0.5) * grain * (1.0 - 0.6 * luma(col));
	}

	if (scanlines > 0.0) {
		col *= 1.0 - scanlines * step(0.5, fract(cell.y * 0.5));
	}

	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
