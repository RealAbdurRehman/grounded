#include "res://shaders/common/noise.gdshaderinc"

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
const float SECOND_SCALE = 0.83;
const vec2 SECOND_SHIFT = vec2(0.31, 0.77);

vec2 second_layer(vec2 uv) {
	return TURN * uv * SECOND_SCALE + SECOND_SHIFT;
}

float layer_mix(vec2 world_xz) {
	return smoothstep(0.3, 0.7, value_noise(world_xz / 13.0));
}

float layer_keep(float mix_amount) {
	return 1.0 / sqrt((1.0 - mix_amount) * (1.0 - mix_amount) + mix_amount * mix_amount);
}

float slow_shade(vec2 world_xz) {
	return value_noise(world_xz / 37.0) - 0.5;
}

vec3 layered(sampler2D tex, vec2 uv_a, vec2 uv_b, float mix_amount) {
	return mix(texture(tex, uv_a).rgb, texture(tex, uv_b).rgb, mix_amount);
}

vec3 layered_color(sampler2D tex, vec2 uv_a, vec2 uv_b, float mix_amount) {
	vec3 average = textureLod(tex, uv_a, 10.0).rgb;

	return average + (layered(tex, uv_a, uv_b, mix_amount) - average) * layer_keep(mix_amount);
}

vec2 layered_slope(sampler2D tex, vec2 uv_a, vec2 uv_b, float mix_amount) {
	vec2 n_a = texture(tex, uv_a).xy * 2.0 - 1.0;
	vec2 n_b = texture(tex, uv_b).xy * 2.0 - 1.0;

	n_b = vec2(dot(n_b, TURN[0]), dot(n_b, TURN[1]));

	return mix(n_a, n_b, mix_amount);
}

vec3 slope_normal(vec2 slope, float strength) {
	vec3 n = vec3(slope, sqrt(max(1.0 - dot(slope, slope), 0.0)));

	return normalize(vec3(n.x * strength, n.z, -n.y * strength));
}
