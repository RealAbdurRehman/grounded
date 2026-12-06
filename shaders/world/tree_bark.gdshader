shader_type spatial;

#include "res://shaders/world/distance_fade.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.95;

varying flat float hidden;

void vertex() {
	hidden = fade_band(UV2, distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	if (hidden >= 1.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (hidden > 0.0 && fade_dither(FRAGCOORD.xy) < hidden) {
		discard;
	}

	ALBEDO = texture(albedo_texture, UV).rgb;
	ROUGHNESS = roughness;
}
