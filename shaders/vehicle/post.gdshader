shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float speed_blur = 0.0;
uniform vec2 sun_uv = vec2(0.5, 0.3);
uniform float shafts = 0.0;
uniform vec3 shaft_color : source_color = vec3(1.0, 0.75, 0.45);
uniform float lens_rain = 0.0;
uniform float night_amt = 0.0;
uniform bool high_quality = true;

float h(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

// drops sliding down the lens, returns uv offset and coverage
vec3 drops(vec2 uv, float scale, float t){
	vec2 g = uv * vec2(scale * 1.78, scale);
	g.y -= t * 0.25 * h(vec2(floor(g.x), 1.0));
	vec2 c = floor(g);
	vec2 f = fract(g) - 0.5 - (vec2(h(c), h(c + 5.0)) - 0.5) * 0.6;
	float life = fract(t * 0.35 + h(c + 2.0));
	float r = 0.17 * h(c + 8.0) * (1.0 - life);
	float m = step(0.72, h(c + 3.0)) * smoothstep(r, r * 0.55, length(f));
	return vec3(-f * m * 0.12, m);
}

void fragment(){
	vec2 uv = SCREEN_UV;
	if (lens_rain > 0.01) {
		vec3 d = drops(uv, 11.0, TIME) + drops(uv, 23.0, TIME * 1.3 + 4.0);
		uv += d.xy * lens_rain;
	}
	vec2 dir = uv - vec2(0.5, 0.52);
	float edge = smoothstep(0.12, 0.62, length(dir));
	float amt = speed_blur * edge * 0.06;
	vec3 col = textureLod(screen_tex, uv, 0.0).rgb;
	if (amt > 0.0008) {
		float jit = h(FRAGCOORD.xy) - 0.5;
		for (int i = 1; i < 10; i++) {
			col += textureLod(screen_tex, uv - dir * amt * (float(i) + jit) / 9.0, 0.0).rgb;
		}
		col /= 10.0;
	}
	// chromatic aberration at the edges
	vec2 ca = dir * dot(dir, dir) * (0.006 + speed_blur * 0.008);
	col.r = mix(col.r, textureLod(screen_tex, uv + ca, 0.0).r, 0.6);
	col.b = mix(col.b, textureLod(screen_tex, uv - ca, 0.0).b, 0.6);

	// light shafts from the sun
	if (shafts > 0.01 && high_quality) {
		vec2 step_uv = (sun_uv - uv) / 40.0;
		vec2 p = uv + step_uv * h(FRAGCOORD.yx);
		float acc = 0.0;
		float w = 1.0;
		for (int i = 0; i < 40; i++) {
			vec3 s = textureLod(screen_tex, p, 2.0).rgb;
			acc += smoothstep(0.82, 1.0, dot(s, vec3(0.3, 0.6, 0.1))) * w;
			w *= 0.955;
			p += step_uv;
		}
		col += shaft_color * acc * 0.03 * shafts * (1.0 - smoothstep(0.2, 1.1, length(uv - sun_uv)));
	}

	// grade: contrast, teal shadows / warm highlights, saturation
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col += mix(vec3(-0.012, 0.008, 0.028), vec3(0.028, 0.008, -0.022), smoothstep(0.1, 0.75, l));
	col = mix(vec3(l), col, 1.08);
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.18);
	col *= mix(vec3(1.0), vec3(0.93, 0.97, 1.08), night_amt);
	col *= 1.0 - 0.55 * smoothstep(0.35, 0.95, length(SCREEN_UV - 0.5));
	col += (h(FRAGCOORD.xy + fract(TIME) * 100.0) - 0.5) * 0.022;
	COLOR = vec4(col, 1.0);
}
