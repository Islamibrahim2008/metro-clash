shader_type spatial;
// آخر محطة - procedural grime decals (alpha quads, one shared material per mode).
// mode 0 = floor stains / oil (glossy sheen -> reflects lamps) | 1 = wall rain streaks | 2 = base dirt gradient
render_mode depth_draw_never, cull_disabled;

instance uniform float seed = 0.0;
uniform int mode = 0;
uniform vec4 stain_color : source_color = vec4(0.03, 0.025, 0.02, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.7;
uniform float sheen : hint_range(0.0, 1.0) = 0.7;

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

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.3 + 5.1) * 0.3 + vnoise(p * 5.1 + 9.7) * 0.15;
}

void fragment() {
	vec2 uv = UV;
	float a = 0.0;
	float rough = 0.92;
	if (mode == 0) {
		vec2 p = uv * 2.0 - 1.0;
		float n = fbm(uv * 5.0 + seed * 13.0);
		float d = length(p * vec2(1.0, 1.25));
		a = smoothstep(0.95, 0.15, d + (n - 0.5) * 0.9);
		a *= smoothstep(0.3, 0.7, n + 0.25);
		rough = mix(0.92, 0.07, sheen * smoothstep(0.35, 0.8, a));
	} else if (mode == 1) {
		float cols = 14.0;
		float cx = uv.x * cols + seed * 7.0;
		float id = floor(cx);
		float h = hash21(vec2(id, seed));
		float fx = fract(cx);
		float wob = (vnoise(vec2(uv.y * 6.0, id)) - 0.5) * 0.3;
		float line = smoothstep(0.5, 0.08, abs(fx - 0.5) + wob);
		float run = smoothstep(0.35 + h * 0.65, 0.0, uv.y);
		a = line * run * step(0.35, h);
		a *= 0.5 + 0.5 * fbm(uv * vec2(4.0, 10.0) + seed);
		rough = 0.8;
	} else {
		float g = pow(clamp(uv.y, 0.0, 1.0), 2.0);
		a = g * (0.55 + 0.6 * fbm(vec2(uv.x * 14.0, uv.y * 3.0) + seed));
		a *= smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x);
		rough = 0.95;
	}
	ALBEDO = stain_color.rgb;
	ALPHA = clamp(a * strength, 0.0, 1.0);
	ROUGHNESS = rough;
	SPECULAR = 0.5;
}
