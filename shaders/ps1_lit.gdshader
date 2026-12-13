shader_type spatial;
// آخر محطة — PS1/PS2 "HD remaster" lit shader
// Look: PS1/PS2 stylised (crisp texels, soft toon bands, warm highlights) but built like a modern shader:
//  - anti-aliased sharp-texel filtering (no shimmer, no blur), anisotropic mipmaps
//  - wrap + banded/smooth blended diffuse, GGX specular, fresnel rim, ground contact AO
//  - optional normal map (screen-space TBN, works with world-space mapping modes too)
// Every uniform name from the old version is kept, so existing materials keep working.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 emission_tint : source_color = vec3(1.0);
uniform float emission_energy = 1.0;
// 0 = mesh UV (tile_size acts as uv scale) | 1 = building walls (world X/Z + Y) | 2 = triplanar box mapping
uniform int mapping_mode = 0;
uniform vec2 tile_size = vec2(2.0, 2.0);   // meters per texture repeat (modes 1,2)
uniform vec2 uv_offset = vec2(0.0);
uniform vec3 roof_color : source_color = vec3(0.07, 0.07, 0.09);
// PS1 vertex wobble. Grid is in "screen cells": 1280x720 = subtle, 640x360 = strong PS1, 0 = off
uniform vec2 snap_grid = vec2(0.0);   // 0 = بدون اهتزاز رؤوس (الافتراضي)

// texture filtering: 0 = smooth bilinear, 1 = crisp texels with anti-aliased edges
uniform float texel_sharp : hint_range(0.0, 1.0) = 0.75;
uniform float vertex_color_amount : hint_range(0.0, 1.0) = 0.0;

// surface
uniform float roughness : hint_range(0.05, 1.0) = 0.68;
uniform float specular_strength : hint_range(0.0, 2.0) = 0.45;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.0;   // 0 = normal map off
uniform bool normal_flip_y = false;

// light shaping
uniform float band_mid : hint_range(0.0, 1.0) = 0.18;    // shadow -> mid threshold
uniform float band_high : hint_range(0.0, 1.0) = 0.62;   // mid -> highlight threshold
uniform float band_soft : hint_range(0.001, 0.3) = 0.07; // band edge softness
uniform float band_mix : hint_range(0.0, 1.0) = 0.4;     // 0 = fully smooth lighting, 1 = full PS2 cel bands
uniform float wrap : hint_range(0.0, 1.0) = 0.3;         // wrap lighting, softens the terminator
uniform float mid_level : hint_range(0.0, 1.0) = 0.55;
uniform float high_level : hint_range(0.0, 1.0) = 1.0;
uniform vec3 highlight_tint : source_color = vec3(1.0, 0.92, 0.75);

// rim light (cartoon edge glow, stronger on upward-facing surfaces)
uniform vec3 rim_color : source_color = vec3(1.0, 0.62, 0.28);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.16;
uniform float rim_power : hint_range(0.5, 8.0) = 3.0;

// Egyptian look: sandstone grade + ground dust + wall/floor contact darkening
uniform vec3 sand_tint : source_color = vec3(1.04, 0.97, 0.86);
uniform float sand_amount : hint_range(0.0, 1.0) = 0.3;
uniform vec3 dust_color : source_color = vec3(0.62, 0.5, 0.34);
uniform float dust_amount : hint_range(0.0, 1.0) = 0.16;
uniform float dust_height = 1.6;   // meters above dust_base_y where dust fades out
uniform float dust_base_y = 0.0;   // world Y of the ground for this material
uniform float ao_ground : hint_range(0.0, 1.0) = 0.35;  // darkening where walls meet the ground
uniform float ao_height = 1.2;

// --- Material system (PBR-lite): ORM map, metallic, wetness, optional toon ---
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // R=AO G=roughness B=metal
uniform float orm_amount : hint_range(0.0, 1.0) = 0.0;   // 0 = use the uniforms, 1 = use the ORM map
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.7;   // how wet this material can get (x global wet_level)
uniform float puddle_scale = 0.35;
uniform float toon : hint_range(0.0, 1.0) = 0.0;         // 1 = hard cel bands for selected objects
global uniform float wet_level;
global uniform float rain_amt;     // 0..1 rain ripples on wet floors (driven by Gfx)
global uniform float floor_gloss;  // 0..1 baseline glossy floors -> SSR reflections even when dry (driven by Gfx)
uniform float variation : hint_range(0.0, 1.0) = 0.2;   // world-space colour variation (breaks tiling)
uniform float var_scale = 0.08;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	// snap only in the perspective (camera) pass, never in the orthographic shadow pass
	if (snap_grid.x > 0.0 && PROJECTION_MATRIX[2][3] != 0.0 && clip.w > 0.05) {
		vec2 ndc = clip.xy / clip.w;
		vec2 g = snap_grid * 0.5;
		ndc = floor(ndc * g + 0.5) / g;
		clip = vec4(ndc * clip.w, clip.z, clip.w);
	}
	POSITION = clip;
}

// screen-space tangent frame: normal maps work with any UV / world mapping
vec3 perturb_normal(vec3 n, vec3 pos, vec2 uv, vec3 tn) {
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, n);
	vec3 dp1perp = cross(n, dp1);
	vec3 t = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 b = dp2perp * duv1.y + dp1perp * duv2.y;
	float invmax = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-12));
	return normalize(mat3(t * invmax, b * invmax, n) * tn);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// expanding rain rings, returns the slope of the water surface
vec2 ripples(vec2 p, float t) {
	vec2 g = vec2(0.0);
	for (int k = 0; k < 2; k++) {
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

void fragment() {
	vec2 uv;
	vec3 an = abs(wnorm);
	if (mapping_mode == 1) {
		float u = (an.x > an.z) ? wpos.z : wpos.x;
		uv = vec2(u, -wpos.y) / tile_size + uv_offset;
	} else if (mapping_mode == 2) {
		if (an.y > an.x && an.y > an.z) {
			uv = wpos.xz;
		} else if (an.x > an.z) {
			uv = vec2(wpos.z, -wpos.y);
		} else {
			uv = vec2(wpos.x, -wpos.y);
		}
		uv = uv / tile_size + uv_offset;
	} else {
		uv = UV * tile_size + uv_offset;
	}
	float roof = (mapping_mode == 1 && wnorm.y > 0.7) ? 1.0 : 0.0;

	// crisp-but-antialiased texels: blend only across the texel seam, one screen pixel wide
	vec2 tsz = vec2(textureSize(albedo_tex, 0));
	vec2 pix = uv * tsz;
	vec2 seam = floor(pix + 0.5);
	vec2 dudv = mix(vec2(1.0), clamp(fwidth(pix), vec2(0.0001), vec2(1.0)), texel_sharp);
	vec2 pix2 = seam + clamp((pix - seam) / dudv, vec2(-0.5), vec2(0.5));
	vec3 alb = textureGrad(albedo_tex, pix2 / tsz, dFdx(uv), dFdy(uv)).rgb * albedo_color.rgb;
	alb *= mix(vec3(1.0), COLOR.rgb, vertex_color_amount);

	alb = mix(alb, alb * sand_tint, sand_amount);
	float dust = (1.0 - smoothstep(0.0, dust_height, wpos.y - dust_base_y)) * dust_amount;
	alb = mix(alb, dust_color * (0.6 + 0.8 * dot(alb, vec3(0.299, 0.587, 0.114))), dust);
	float vn = vnoise(wpos.xz * var_scale + wpos.y * 0.37) * 0.6 + vnoise(wpos.xz * var_scale * 4.3 + wpos.y * 1.3 + 7.1) * 0.4;
	alb *= 1.0 + (vn - 0.5) * variation;
	alb = mix(alb, alb * vec3(1.06, 1.0, 0.92), smoothstep(0.4, 0.7, vn) * variation);
	vec3 orm = texture(orm_tex, uv).rgb;
	float rough = mix(roughness, orm.g, orm_amount);
	float metal = mix(metallic, orm.b, orm_amount);
	// wetness: puddles on floors + damp lower walls (cheap world-space noise, no extra textures)
	float wet = 0.0;
	float lvl = wet_level * wet_amount;
	if (lvl > 0.001) {
		float n = vnoise(wpos.xz * puddle_scale) * 0.65 + vnoise(wpos.xz * puddle_scale * 3.1) * 0.35;
		float floor_k = smoothstep(0.6, 0.9, wnorm.y);
		float wall_k = (1.0 - floor_k) * (1.0 - smoothstep(0.0, 0.8, wpos.y - dust_base_y)) * 0.5 * lvl;
		float edge = 1.0 - lvl * 1.1;
		wet = clamp(smoothstep(edge, edge + 0.15, n) * floor_k + wall_k, 0.0, 1.0);
	}
	// glossy floors: always a little reflection (SSR / probe), broken up by noise so it never looks like plastic
	float up_k = smoothstep(0.7, 0.95, wnorm.y);
	float gl = floor_gloss * up_k * (0.5 + 0.5 * (vnoise(wpos.xz * 0.9) * 0.6 + vnoise(wpos.xz * 4.1 + 3.0) * 0.4)) * (1.0 - dust * 0.6);
	rough = mix(rough, 0.16, gl);   // polished tiles: sharp lamp reflections
	alb = alb * mix(1.0, 0.6, wet) * (1.0 - 0.2 * gl);
	ALBEDO = mix(alb, roof_color, roof);
	ROUGHNESS = mix(rough, 0.05, wet);
	METALLIC = metal;
	SPECULAR = mix(mix(0.35, 0.8, gl), 0.9, wet);

	float wallness = 1.0 - smoothstep(0.35, 0.75, abs(wnorm.y));
	AO = 1.0 - ao_ground * wallness * (1.0 - smoothstep(0.0, ao_height, wpos.y - dust_base_y));
	AO *= mix(1.0, orm.r, orm_amount);
	AO_LIGHT_AFFECT = 0.45;

	vec3 n0 = NORMAL;
	if (normal_strength > 0.0) {
		vec3 tn = texture(normal_tex, uv).xyz * 2.0 - 1.0;
		tn.y = normal_flip_y ? -tn.y : tn.y;
		tn.xy *= normal_strength;
		NORMAL = perturb_normal(NORMAL, VERTEX, uv, normalize(tn));
		NORMAL = normalize(mix(NORMAL, n0, wet * 0.85));   // puddles are smooth
	}

	if (rain_amt > 0.01 && wet > 0.05 && up_k > 0.01) {
		vec2 rg = ripples(wpos.xz, TIME);
		vec3 rwn = vec3(rg.x, 0.0, rg.y) * rain_amt * wet * up_k * 0.55;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(rwn, 0.0)).xyz);
	}

	float up = clamp(wnorm.y * 0.5 + 0.5, 0.0, 1.0);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	fres = mix(fres, smoothstep(0.4, 0.45, fres) * 0.8, toon);
	vec3 rim = rim_color * fres * rim_strength * (0.35 + 0.65 * up);
	EMISSION = (texture(emission_tex, uv).rgb * emission_tint * emission_energy + rim) * (1.0 - roof);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float s = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0) * ATTENUATION;

	// PS2 cel bands blended with a smooth filmic falloff
	float bs = mix(band_soft, 0.012, toon);
	float bm = max(band_mix, toon);
	float b1 = smoothstep(band_mid - bs, band_mid + bs, s);
	float b2 = smoothstep(band_high - bs, band_high + bs, s);
	float banded = b1 * mid_level + b2 * (high_level - mid_level);
	float smooth_q = smoothstep(0.0, 1.0, s) * high_level;
	float q = mix(smooth_q, banded, bm);
	float hi = mix(smoothstep(band_high - 0.2, 1.0, s), b2, bm);
	vec3 tone = mix(vec3(1.0), highlight_tint, hi);
	DIFFUSE_LIGHT += LIGHT_COLOR * tone * q / PI;

	// GGX specular (sun glints on tiles, wet floor, metal)
	vec3 h = normalize(LIGHT + VIEW);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float vh = clamp(dot(VIEW, h), 0.0, 1.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.03);
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	float D = a2 / (PI * dd * dd);
	float F = 0.04 + 0.96 * pow(1.0 - vh, 5.0);
	float vis = 0.25 / max(vh * vh, 0.05);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(ndl, 0.0, 1.0) * D * F * vis * specular_strength * (1.0 - 0.6 * toon) * 6.0 * mix(vec3(1.0), ALBEDO, METALLIC);
}