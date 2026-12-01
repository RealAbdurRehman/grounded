shader_type spatial;

#include "res://shaders/common/display.gdshaderinc"

uniform vec4 paint : source_color = vec4(0.7, 0.69, 0.66, 1.0);
uniform float paint_roughness : hint_range(0.0, 1.0) = 0.6;
uniform float wear : hint_range(0.0, 1.0) = 0.35;
uniform float toward_camera : hint_range(0.0, 0.01) = 0.0015;

varying vec3 world_at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen * (1.0 - toward_camera), 1.0);
}

void fragment() {
	float scuffed = value_noise(world_at.xz * 6.0) * value_noise(world_at.xz * 0.9);

	ALBEDO = AS_SET(paint.rgb) * (1.0 - wear * scuffed);
	ROUGHNESS = paint_roughness;
	METALLIC = 0.0;

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		ROUGHNESS = max(ROUGHNESS, SMOOTHEST);
		AO_LIGHT_AFFECT = 0.0;
	}
}
