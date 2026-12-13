shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/vehicle/common.gdshaderinc"

// COLOR = biome weights (city, mountain, coast, desert)
uniform sampler2D tex_fine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cell : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_fine : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_cell : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float use_ground_tex = 0.0;
const float SEA = -16.0;

varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// texture projected from three sides, so cliffs do not stretch
float tri(sampler2D t, vec3 p, vec3 w){
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}
vec3 tri_arr(sampler2DArray t, int layer, vec3 p, vec3 w){
	return texture(t, vec3(p.zy, float(layer))).rgb * w.x
		+ texture(t, vec3(p.xz, float(layer))).rgb * w.y
		+ texture(t, vec3(p.xy, float(layer))).rgb * w.z;
}
vec3 gdiff(int layer, vec2 p, float s){
	vec3 a = texture(ground_diff, vec3(p * s, float(layer))).rgb;
	vec3 b = texture(ground_diff, vec3(p * (s * 0.29) + vec2(0.37, 0.71), float(layer))).rgb;
	return mix(a, b, 0.35);
}
vec2 gnrm(int layer, vec2 p, float s){
	return texture(ground_nrm, vec3(p * s, float(layer))).rg * 2.0 - 1.0;
}
float grough(int layer, vec2 p, float s){
	return texture(ground_arm, vec3(p * s, float(layer))).g;
}
// blend that follows the texture detail instead of a soft fade
float hblend(float amount, float detail){
	return smoothstep(0.4, 0.6, amount + (detail - 0.5) * 0.6);
}

void fragment(){
	vec3 gn = normalize(wn);
	if (gn.y < 0.0) gn = -gn;
	vec3 tw = pow(abs(gn), vec3(4.0));
	tw /= tw.x + tw.y + tw.z;
	vec2 p = wp.xz;
	float steep = 1.0 - gn.y;

	float macro = texture(tex_fine, p * 0.0021).r;
	float mid = texture(tex_fine, p * 0.017).r;
	float fine = texture(tex_fine, p * 0.19).r;
	float pebble = texture(tex_cell, p * 0.21).r;
	float rk = tri(tex_cell, wp * 0.043, tw);
	float rk2 = tri(tex_fine, wp * 0.11, tw);
	float strata = texture(tex_fine, vec2(wp.y * 0.038 + mid * 0.05, (wp.x + wp.z) * 0.0016)).r;

	vec3 grass = mix(vec3(0.035, 0.095, 0.018), vec3(0.17, 0.24, 0.05), smoothstep(0.3, 0.7, mid));
	grass = mix(grass, vec3(0.27, 0.22, 0.08), smoothstep(0.55, 0.75, macro));
	grass *= 0.65 + 0.75 * fine;
	vec3 dirt = mix(vec3(0.12, 0.075, 0.04), vec3(0.27, 0.19, 0.11), fine) * (0.8 + 0.4 * pebble);
	vec3 rock = mix(vec3(0.085, 0.078, 0.072), vec3(0.36, 0.31, 0.25), strata);
	rock *= 0.55 + 0.6 * rk + 0.35 * rk2;
	vec3 red_rock = mix(vec3(0.30, 0.09, 0.035), vec3(0.68, 0.38, 0.17), strata);
	red_rock *= 0.65 + 0.45 * rk + 0.25 * rk2;
	float ripple = sin(dot(p, vec2(1.5, 0.65)) + mid * 22.0);
	vec3 sand = mix(vec3(0.52, 0.33, 0.14), vec3(0.72, 0.52, 0.27), smoothstep(0.3, 0.7, macro));
	sand *= 0.88 + 0.07 * ripple + 0.18 * fine;
	vec3 snow = vec3(0.78, 0.82, 0.9) * (0.9 + 0.15 * fine);
	vec3 gravel = mix(vec3(0.15, 0.15, 0.155), vec3(0.27, 0.26, 0.24), fine) * (0.85 + 0.25 * pebble);
	vec3 dry_desert = sand;

	float base_rough = 0.95;
	if (use_ground_tex > 0.5){
		vec3 tex_grass = mix(gdiff(0, p, 0.16), gdiff(1, p, 0.14), smoothstep(0.35, 0.75, mid));
		grass = mix(grass, tex_grass * mix(0.85, 1.12, macro), 0.82);
		dirt = mix(dirt, gdiff(2, p, 0.16), 0.85);
		sand = mix(sand, gdiff(3, p, 0.18) * vec3(1.06, 0.98, 0.88), 0.82);
		dry_desert = mix(dry_desert, gdiff(4, p, 0.15) * vec3(1.12, 0.95, 0.78), 0.85);
		gravel = mix(gravel, gdiff(5, p, 0.22), 0.85);
		vec3 tri_gravel = tri_arr(ground_diff, 5, wp * 0.11, tw);
		rock = mix(rock, tri_gravel * mix(0.55, 1.15, strata), 0.68);
		red_rock = mix(red_rock, tri_arr(ground_diff, 4, wp * 0.09, tw) * vec3(1.15, 0.72, 0.52) * mix(0.65, 1.15, strata), 0.65);
		float rg_grass = mix(grough(0, p, 0.16), grough(1, p, 0.14), 0.5);
		float rg_sand = grough(3, p, 0.18);
		float rg_dry = grough(4, p, 0.15);
		float rg_grav = grough(5, p, 0.22);
		base_rough = clamp(rg_grav * COLOR.r + rg_grass * COLOR.g + rg_sand * COLOR.b + rg_dry * COLOR.a, 0.55, 0.98);
	}

	// ----- city: paving near the road, lawns beyond
	vec3 city = mix(gravel, grass, hblend(smoothstep(0.45, 0.65, mid), fine));
	city = mix(city, rock, smoothstep(0.2, 0.4, steep));

	// ----- mountain: meadow, earth, cliffs, snow caps
	vec3 mtn = mix(grass, dirt, hblend(smoothstep(0.42, 0.68, texture(tex_fine, p * 0.009 + 0.37).r), fine));
	mtn = mix(mtn, dirt, hblend(smoothstep(0.08, 0.2, steep), rk));
	float cliff = hblend(smoothstep(0.17, 0.38, steep), rk);
	mtn = mix(mtn, rock, cliff);
	float snow_w = hblend(smoothstep(38.0, 58.0, wp.y + (mid - 0.5) * 34.0) * (1.0 - smoothstep(0.38, 0.62, steep)), fine);
	mtn = mix(mtn, snow, snow_w);

	// ----- coast: green cliffs, beach, wet sand and surf
	vec3 coast = mix(grass, rock * vec3(1.25, 1.12, 0.95), hblend(smoothstep(0.18, 0.4, steep), rk));
	float beach = hblend(smoothstep(-8.0, -12.0, wp.y + (mid - 0.5) * 5.0), fine);
	coast = mix(coast, sand * vec3(1.02, 1.04, 1.08), beach);
	float wet_line = smoothstep(SEA + 1.5, SEA + 0.4, wp.y);
	coast = mix(coast, coast * 0.42, wet_line);
	float surf = sin((wp.y - SEA) * 7.0 - TIME * 1.8 + mid * 9.0);
	float foam = smoothstep(0.55, 0.95, surf * 0.5 + fine) * smoothstep(SEA + 1.3, SEA + 0.15, wp.y) * smoothstep(SEA - 0.8, SEA - 0.1, wp.y);
	coast = mix(coast, vec3(0.85, 0.9, 0.92), foam);

	// ----- desert: dunes, gravel flats, red mesas
	vec3 desert = mix(dry_desert, dirt * vec3(1.6, 1.25, 0.95), hblend(smoothstep(0.52, 0.7, texture(tex_fine, p * 0.007 + 0.71).r), pebble));
	desert = mix(desert, red_rock, hblend(smoothstep(0.12, 0.32, steep), rk));

	vec3 col = city * COLOR.r + mtn * COLOR.g + coast * COLOR.b + desert * COLOR.a;
	col *= 0.82 + 0.36 * macro;

	// surface relief from normal maps
	float close_w = 1.0 - smoothstep(60.0, 220.0, length(VERTEX));
	vec2 a = texture(nrm_fine, p * 0.23).rg * 2.0 - 1.0;
	if (use_ground_tex > 0.5){
		vec2 gn_city = gnrm(5, p, 0.22);
		vec2 gn_mtn = mix(gnrm(0, p, 0.16), gnrm(2, p, 0.16), smoothstep(0.08, 0.25, steep));
		vec2 gn_coast = mix(gnrm(0, p, 0.16), gnrm(3, p, 0.18), beach);
		vec2 gn_des = gnrm(4, p, 0.15);
		vec2 g_flat = gn_city * COLOR.r + gn_mtn * COLOR.g + gn_coast * COLOR.b + gn_des * COLOR.a;
		a = mix(a, g_flat, 0.75);
	}
	vec2 b = texture(nrm_cell, (tw.x > tw.z ? wp.zy : wp.xy) * 0.045).rg * 2.0 - 1.0;
	float rocky = smoothstep(0.12, 0.35, steep);
	vec3 bump = vec3(a.x, 0.0, a.y) * 0.55 * close_w * (1.0 - rocky);
	bump += (tw.x > tw.z ? vec3(0.0, -b.y, b.x) : vec3(b.x, -b.y, 0.0)) * rocky * 0.9;
	vec3 n = normalize(gn + bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float wet = wetness * mix(1.0, 0.5, COLOR.a);
	float puddle = wet * smoothstep(0.55, 0.68, mid) * (1.0 - smoothstep(0.02, 0.08, steep));
	ALBEDO = col * (1.0 - 0.35 * wet) * (1.0 - 0.3 * puddle);
	ROUGHNESS = mix(mix(base_rough, 0.55, wet), 0.08, puddle);
	ROUGHNESS = mix(ROUGHNESS, 0.45, snow_w * COLOR.g);
	ROUGHNESS = mix(ROUGHNESS, 0.15, wet_line * COLOR.b);
	SPECULAR = mix(0.15, 0.5, wet);
}
