shader_type spatial;
// Camera motion blur: reprojects each pixel with last frame's camera. Near pixels (the hero) stay sharp.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform mat4 cur_vp;
uniform mat4 prev_vp;
uniform float strength = 0.5;
uniform float sharp_distance = 6.0;

vec2 to_uv(mat4 m, vec3 w) {
	vec4 c = m * vec4(w, 1.0);
	return c.xy / max(c.w, 0.001) * vec2(0.5, -0.5) + 0.5;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 vel = (to_uv(cur_vp, world) - to_uv(prev_vp, world)) * strength;
	vel *= smoothstep(sharp_distance, sharp_distance + 4.0, -view.z);
	float len = length(vel);
	if (len < 0.0015) {
		discard;
	}
	vel *= min(len, 0.04) / len;
	float jit = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 10; i++) {
		col += texture(screen_tex, SCREEN_UV - vel * ((float(i) + jit) / 9.0 - 0.5)).rgb;
	}
	ALBEDO = col / 10.0;
}
