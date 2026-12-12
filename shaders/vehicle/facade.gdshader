shader_type spatial;
#include "res://shaders/vehicle/common.gdshaderinc"
instance uniform vec3 size = vec3(10.0, 20.0, 10.0);
instance uniform vec3 wall : source_color = vec3(0.5, 0.45, 0.4);
instance uniform float seed = 0.0;
varying vec3 lp;
varying vec3 ln;
void vertex(){ lp = VERTEX; ln = NORMAL; }
void fragment(){
	vec3 col = wall;
	float rough = 0.8;
	vec3 emit = vec3(0.0);
	float metal = 0.0;
	if (abs(ln.y) < 0.5) {
		bool side_x = abs(ln.x) > 0.5;
		float along = side_x ? lp.z + size.z * 0.5 : lp.x + size.x * 0.5;
		float width = side_x ? size.z : size.x;
		float y = lp.y + size.y * 0.5;
		float cols = max(1.0, floor(width / 2.6));
		vec2 g = vec2(along / width * cols, y / 3.2);
		vec2 c = floor(g);
		vec2 f = fract(g);
		float glassy = step(0.62, fract(seed * 7.13));
		vec2 mn = mix(vec2(0.2, 0.22), vec2(0.04, 0.06), glassy);
		float win = step(mn.x, f.x) * step(f.x, 1.0 - mn.x) * step(mn.y, f.y) * step(f.y, 1.0 - mn.y * 0.6);
		float side_id = side_x ? 11.0 + ln.x : 23.0 + ln.z;
		float r = hash21(c + seed * 91.0 + side_id);
		// keep the window/shop grid from aliasing into stripes and flat colour blocks when
		// a facade is seen at a grazing angle or from far away (derivative footprint)
		float foot = fwidth(g.x) + fwidth(g.y);
		float fade = clamp((foot - 0.30) * 2.2, 0.0, 1.0);
		col = wall * (0.85 + 0.2 * vnoise(vec2(along, y) * 2.0));
		col *= 1.0 - 0.3 * (1.0 - fade) * step(f.y, 0.05);
		if (y < 3.6) {           // ground floor shop fronts
			float shop = step(0.08, fract(along / 4.0)) * step(0.4, y) * step(y, 2.8) * (1.0 - fade);
			vec3 tint = 0.5 + 0.5 * cos(6.283 * (hash21(vec2(floor(along / 4.0), seed)) + vec3(0.0, 0.33, 0.66)));
			tint = mix(vec3(0.35), tint, 1.0 - fade);
			col = mix(col, vec3(0.03, 0.04, 0.05), shop);
			rough = mix(rough, 0.08, shop);
			emit = tint * shop * night * 1.3;
			float sign_band = step(2.95, y) * step(y, 3.5) * step(0.1, fract(along / 4.0)) * (1.0 - fade);
			col = mix(col, tint * 0.5, sign_band);
			emit += tint * sign_band * night * 2.6;
		} else if (win > 0.5) {
			col = mix(vec3(0.02, 0.035, 0.055), vec3(0.09, 0.14, 0.2), r);
			rough = 0.05;
			metal = 0.6;
			float lit = step(0.56, fract(r * 13.7)) * night;
			vec3 warm = mix(vec3(1.0, 0.62, 0.25), vec3(0.75, 0.86, 1.0), step(0.82, fract(r * 5.3)));
			float blind = 0.55 + 0.45 * step(fract(r * 3.9), f.y);
			emit = warm * lit * blind * (0.8 + fract(r * 29.0) * 1.8);
		}
		// distant facades fade back to plain lit wall instead of shimmering
		col = mix(col, wall * 0.9, fade * 0.85);
		rough = mix(rough, 0.85, fade);
		metal *= 1.0 - fade;
		emit *= 1.0 - fade * 0.6;
	} else {
		col = vec3(0.09) + 0.04 * vnoise(lp.xz);
	}
	ALBEDO = col * (1.0 - 0.2 * wetness);
	ROUGHNESS = mix(rough, rough * 0.4, wetness);
	METALLIC = metal;
	EMISSION = emit;
}
