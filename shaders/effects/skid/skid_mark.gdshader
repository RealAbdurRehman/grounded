shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled;

#include "res://shaders/common/display.gdshaderinc"

uniform sampler2D streak_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain_tex : repeat_enable, filter_linear_mipmap_anisotropic;

uniform float darkest : hint_range(0.0, 1.0) = 0.56;

uniform int newest = 0;
uniform int capacity = 8192;

const float LIFT_M = 0.004;
const float GRAIN_TILE_M = 0.55;
const float BLOTCH_TILE_M = 2.4;

const float FADE_FROM = 0.85;

const float STREAK_REPEAT_M = 3.0;
const float RIB_AT = 0.42;

const float START_FADE_M = 0.3;
const int BIAS_LEVELS = 5;

varying vec4 band;
varying vec4 tread;
varying vec4 ground_uv;

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 start_half = MODEL_MATRIX[0].xyz;

	vec3 end_half = MODEL_MATRIX[1].xyz;
	vec3 reach = MODEL_MATRIX[2].xyz;

	bool far_end = VERTEX.z > 0.5;
	bool left = VERTEX.x < 0.0;

	vec3 half_width = far_end ? end_half : start_half;
	vec3 along = far_end ? reach : vec3(0.0);
	vec3 offset = along + half_width * VERTEX.x;

	vec3 up = cross(start_half, reach);
	up = up / max(length(up), 0.000001);
	up = up.y < 0.0 ? -up : up;

	int level = int(floor(COLOR.r));
	bool first = level >= BIAS_LEVELS;

	float bias = float(level % BIAS_LEVELS) * 0.5 - 1.0;
	float dark = far_end ? COLOR.g : fract(COLOR.r) / 0.99;
	float packed = far_end ? COLOR.a : COLOR.b;

	float streak = left ? INSTANCE_CUSTOM.r : INSTANCE_CUSTOM.g;
	if (far_end) streak = left ? INSTANCE_CUSTOM.b : INSTANCE_CUSTOM.a;

	int age = (newest - INSTANCE_ID + capacity) % capacity;
	dark *= 1.0 - smoothstep(FADE_FROM, 1.0, float(age) / float(capacity));

	band = vec4(VERTEX.x, dark, streak, bias);

	float from_start = first ? VERTEX.z * length(reach) / START_FADE_M : 2.0;

	float lengthwise = abs(INSTANCE_CUSTOM.g - INSTANCE_CUSTOM.r) * STREAK_REPEAT_M
			/ max(2.0 * length(start_half), 0.001);
	float contrast = mix(0.35, 0.85, smoothstep(0.5, 1.0, lengthwise));

	tread = vec4(floor(packed) / 15.0, fract(packed) / 0.95 * 2.0 - 1.0, from_start, contrast);

	vec2 fine_tile = floor(start.xz / GRAIN_TILE_M) * GRAIN_TILE_M;
	vec2 wide_tile = floor(start.xz / BLOTCH_TILE_M) * BLOTCH_TILE_M;
	ground_uv = vec4(
		(start.xz - fine_tile + offset.xz) / GRAIN_TILE_M,
		(start.xz - wide_tile + offset.xz) / BLOTCH_TILE_M
	);

	vec3 view = (VIEW_MATRIX * vec4(start + offset + up * LIFT_M, 1.0)).xyz;
	float away = max(length(view), 0.1);
	float pull = 0.002 + away * away * 0.000004;

	VERTEX = view * (1.0 - min(pull / away, 0.01));
}

void fragment() {
	float across = band.x;
	float pixel = fwidth(across);

	float grain = texture(grain_tex, ground_uv.xy).r - 0.5;
	float blotch = texture(grain_tex, ground_uv.zw).g - 0.5;
	float lines = texture(streak_tex, vec2(band.z + grain * 0.008, 0.5)).r - 0.5;

	float ragged = abs(across) + grain * 0.4 + blotch * 0.22 + lines * 0.12;
	float edge = 1.0 - smoothstep(0.55 - pixel, 1.04 + pixel, ragged);

	float shape = 1.0 + band.w * (across * across - 0.33) * 0.45 + tread.y * across * 0.4;

	float to_rib_gap = min(abs(abs(across) - RIB_AT), abs(across));
	float groove = 1.0 - smoothstep(0.02, 0.13 + pixel, to_rib_gap);
	groove *= tread.x * clamp(1.4 - pixel * 6.0, 0.0, 1.0);

	float film = pow(max(band.y, 0.0), 0.82) * shape * (1.0 + blotch * 0.6);
	film *= 1.0 + lines * tread.w;
	film *= 1.0 - groove * clamp(0.3 + blotch * 0.6, 0.0, 0.6);

	film = clamp(film, 0.0, 1.0);
	film = clamp(film + grain * 1.5 * film * (1.0 - 0.6 * film), 0.0, 1.0);

	float strength = film * edge * smoothstep(0.0, 1.0, tread.z + grain * 0.8);

	ALBEDO = vec3(0.0);
	ALPHA = strength * darkest;

	if (!OUTPUT_IS_SRGB) {
		ALPHA = 1.0 - pow(1.0 - ALPHA, 2.2);
	}
}
