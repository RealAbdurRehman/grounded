shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/common/display.gdshaderinc"

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 key_color : source_color = vec3(1.0);
uniform vec3 base_tint : source_color = vec3(1.0);

uniform float metal : hint_range(0.0, 1.0) = 0.3;
uniform float rough : hint_range(0.0, 1.0) = 0.3;

uniform bool own_color = false;
uniform vec3 body_color = vec3(1.0);

varying flat vec3 paint;
varying vec3 scuff;

void vertex() {
	paint = own_color ? body_color : COLOR.rgb;
	scuff = own_color ? COLOR.rgb : vec3(1.0);
}

void fragment() {
	vec3 original = AS_SET(texture(albedo_tex, UV).rgb);
	vec3 key = AS_SET(key_color);

	float level = length(original) / max(length(key), 0.001);
	float alike = dot(original, key) / max(length(original) * length(key), 0.0001);
	float painted = smoothstep(0.93, 0.985, alike) * smoothstep(0.2, 0.45, level);

	ALBEDO = mix(original, paint * min(level, 1.35), painted) * AS_SET(base_tint) * scuff;
	METALLIC = metal;
	ROUGHNESS = rough;

	if (own_color && !FRONT_FACING) {
		ALBEDO *= 0.1;
		METALLIC = 0.0;
		ROUGHNESS = 0.9;
	}

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		ROUGHNESS = max(ROUGHNESS, SMOOTHEST);
	}
}
