// Lit shop sign / billboard panel.
// The panel is bright in daylight and glows after dark through the `night` global that
// road_weather pushes every frame, so no per-instance energy bookkeeping is needed.
shader_type spatial;
#include "res://shaders/vehicle/common.gdshaderinc"

uniform float day_level = 0.30;
uniform float night_boost = 2.4;
instance uniform vec4 tint = vec4(0.85, 0.22, 0.16, 1.0);

void fragment() {
	ALBEDO = tint.rgb * 0.85;
	ROUGHNESS = 0.45;
	METALLIC = 0.0;
	EMISSION = tint.rgb * (day_level + night * night_boost);
}
