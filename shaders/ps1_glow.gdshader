shader_type spatial;
// آخر محطة - additive light glow: lamp halos (billboard), light pools on the floor, dust motes.
// Soft-fades where it intersects geometry (soft_distance), optional anamorphic streak + pulse.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 glow_color : source_color = vec4(1.0);
uniform float intensity = 1.0;
uniform float hdr = 1.4;               // > 1 makes the core feed the Environment glow
uniform float falloff = 2.2;
uniform bool billboard = true;
uniform float flare_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 1.5;
uniform float soft_distance = 0.0;     // 0 = off (floor pools must stay 0)

varying float ph;

void vertex() {
	ph = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	if (billboard) {
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc.x, INV_VIEW_MATRIX[1] * sc.y, INV_VIEW_MATRIX[2] * sc.z, MODEL_MATRIX[3]);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float core = pow(clamp(1.0 - d, 0.0, 1.0), falloff);
	float flare = flare_amount * exp(-abs(p.y) * 22.0) * exp(-abs(p.x) * 2.2);
	float pul = 1.0 + pulse * sin(TIME * pulse_speed + ph * 6.2831);
	float a = (core + flare) * glow_color.a * intensity * pul;
	float soft = 1.0;
	if (soft_distance > 0.0) {
		float depth = texture(depth_tex, SCREEN_UV).x;
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		v.xyz /= v.w;
		soft = clamp(((-v.z) - (-VERTEX.z)) / soft_distance, 0.0, 1.0);
	}
	ALBEDO = glow_color.rgb * hdr;
	ALPHA = clamp(a * soft, 0.0, 1.0);
}
