shader_type spatial;

#include "res://shaders/common/display.gdshaderinc"

uniform sampler2D markings_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D albedo_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tint : source_color = vec4(1.0, 0.98, 0.95, 1.0);

uniform float tile_m = 6.0;

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;

uniform float paint_brightness : hint_range(0.0, 1.0) = 0.8;
uniform float paint_roughness : hint_range(0.0, 1.0) = 0.6;

varying vec3 world_at;
varying vec3 world_up;

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
const float SECOND_SCALE = 0.83;
const vec2 SECOND_SHIFT = vec2(0.31, 0.77);

const float PLAIN_GREY = 0.25;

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
	world_up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 uv_a = world_at.xz / tile_m;
	vec2 uv_b = TURN * uv_a * SECOND_SCALE + SECOND_SHIFT;

	float mix_amount = smoothstep(0.3, 0.7, value_noise(world_at.xz / 13.0));

	vec3 color_a = texture(albedo_tex, uv_a).rgb;
	vec3 color_b = texture(albedo_tex, uv_b).rgb;
	vec3 average = textureLod(albedo_tex, uv_a, 10.0).rgb;

	float keep = 1.0 / sqrt((1.0 - mix_amount) * (1.0 - mix_amount) + mix_amount * mix_amount);
	vec3 color = average + (mix(color_a, color_b, mix_amount) - average) * keep;

	float slow_change = value_noise(world_at.xz / 37.0) - 0.5;
	color *= 1.0 + slow_change * 0.3;
	color = clamp(color, 0.0, 1.0) * AS_SET(tint.rgb);

	vec3 marking = texture(markings_tex, UV).rgb;
	float painted = smoothstep(0.32, 0.6, max(marking.r, marking.g));
	float edge_shade = clamp(marking.b / PLAIN_GREY, 0.0, 1.0);

	ALBEDO = mix(color * mix(edge_shade, 1.0, painted), marking * paint_brightness, painted);

	vec3 orm = mix(texture(orm_tex, uv_a).rgb, texture(orm_tex, uv_b).rgb, mix_amount);

	ROUGHNESS = clamp(mix(orm.g, paint_roughness, painted), 0.04, 1.0);
	METALLIC = 0.0;

	AO = orm.r;
	AO_LIGHT_AFFECT = 0.5;

	vec2 n_a = texture(normal_tex, uv_a).xy * 2.0 - 1.0;
	vec2 n_b = texture(normal_tex, uv_b).xy * 2.0 - 1.0;

	n_b = vec2(dot(n_b, TURN[0]), dot(n_b, TURN[1]));
	vec2 slope = mix(n_a, n_b, mix_amount) * normal_strength;

	vec3 bumped = normalize(normalize(world_up) + vec3(slope.x, 0.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		ROUGHNESS = max(ROUGHNESS, SMOOTHEST);
		AO_LIGHT_AFFECT = 0.0;
	}
}
