// Car paint for the supplied sedan model.
// The GLB ships a baked atlas where the body panels are white while tyres, glass and the
// grille are dark, and the material is fully metallic (metallicFactor 1.0). Glossy metal
// under a bright sky reflects the sky and reads as a white/blue blob, so here the panels are
// repainted with the car colour at a sane metalness and only the dark trim keeps the baked
// texture. Metallic is kept low: a car body is paint + clear coat, not chrome.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 paint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mr_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float paint_low = 0.10;     // below this the baked texture wins (tyres, glass)
uniform float paint_high = 0.30;    // fully painted above this
uniform float paint_rough = 0.30;   // clear coat over the colour
uniform float paint_metal = 0.12;
uniform float trim_rough = 0.50;   // keeps the glass from mirroring the whole sky as one white slab
uniform float normal_depth = 0.25;

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	float lum = max(max(tex.r, tex.g), tex.b);
	float mask = smoothstep(paint_low, paint_high, lum);
	// repainted panel: the tint drives the hue, the texture only keeps a little shading
	// detail so its speckle does not show through as blotches
	vec3 body = paint.rgb * (0.90 + 0.18 * lum);
	ALBEDO = mix(tex.rgb, body, mask);
	vec4 mr = texture(mr_tex, UV);
	ROUGHNESS = mix(clamp(mr.g, trim_rough, 0.92), paint_rough, mask);
	METALLIC = mix(0.0, paint_metal, mask);
	// tinted glass reflects less than a mirror pane
	SPECULAR = mix(0.28, 0.5, mask);
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = mix(1.0, normal_depth, mask);
	}
}
