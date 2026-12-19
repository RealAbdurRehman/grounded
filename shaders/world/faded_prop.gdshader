shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/world/distance_fade.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_texture : hint_roughness_g, filter_linear_mipmap, repeat_enable;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.5;
uniform vec2 fade_m = vec2(40.0, 50.0);
uniform vec3 tint : source_color = vec3(1.0);

varying flat float shown;

void vertex() {
	shown = 1.0 - fade_band(fade_m, distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (shown < 1.0 && fade_dither(FRAGCOORD.xy) >= shown) {
		discard;
	}

	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb * tint;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	ROUGHNESS = texture(roughness_texture, UV).g;
}
