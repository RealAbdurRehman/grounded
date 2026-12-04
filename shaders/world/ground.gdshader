shader_type spatial;

#include "res://shaders/common/display.gdshaderinc"
#include "res://shaders/common/layers.gdshaderinc"

uniform sampler2D albedo_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool use_normal = true;
uniform bool use_orm = true;

uniform vec4 tint : source_color = vec4(1.0);

uniform float tile_m = 6.0;

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness_scale : hint_range(0.0, 1.5) = 1.0;

uniform float variation : hint_range(0.0, 1.0) = 1.0;

uniform bool rut_enabled = false;
uniform sampler2DArray rut_cut : filter_nearest;

uniform vec4 rut_rects[32];
uniform float rut_levels[32];

varying vec2 world_xz;
varying float world_y;

const float RUT_TILE_M = 1.6;
const ivec2 RUT_CELLS = ivec2(1280, 1280);

const int RUT_SLICE = 32;

const float RUT_LEVEL_M = 0.006;
const float RUT_UNDER_M = 0.3;

bool dug_out(vec3 at) {
	ivec2 cell = ivec2(floor(at.xz / RUT_TILE_M)) + RUT_CELLS / 2;
	if (cell.x < 0 || cell.y < 0 || cell.x >= RUT_CELLS.x || cell.y >= RUT_CELLS.y) return false;

	ivec3 texel = ivec3(cell.x, cell.y % RUT_SLICE, cell.y / RUT_SLICE);
	ivec4 bodies = ivec4(texelFetch(rut_cut, texel, 0) * 255.0 + 0.5);

	for (int i = 0; i < 4; i++) {
		int body = bodies[i];
		if (body == 0) break;

		vec4 rect = rut_rects[body];
		float level = rut_levels[body];

		bool within = all(greaterThanEqual(at.xz, rect.xy)) && all(lessThanEqual(at.xz, rect.zw));
		if (within && at.y < level + RUT_LEVEL_M && at.y > level - RUT_UNDER_M) return true;
	}

	return false;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = world.xz;
	world_y = world.y;
}

void fragment() {
	if (rut_enabled && dug_out(vec3(world_xz.x, world_y, world_xz.y))) discard;

	vec2 uv_a = world_xz / tile_m;
	vec2 uv_b = second_layer(uv_a);

	float mix_amount = layer_mix(world_xz) * variation;

	vec3 color = layered_color(albedo_tex, uv_a, uv_b, mix_amount);
	color *= 1.0 + slow_shade(world_xz) * 0.3 * variation;

	ALBEDO = clamp(color, 0.0, 1.0) * AS_SET(tint.rgb);

	float rough = 1.0;
	float occlusion = 1.0;
	if (use_orm) {
		vec3 orm = layered(orm_tex, uv_a, uv_b, mix_amount);

		occlusion = orm.r;
		rough = orm.g;
	}

	ROUGHNESS = clamp(rough * roughness_scale, 0.04, 1.0);
	METALLIC = 0.0;

	AO = occlusion;
	AO_LIGHT_AFFECT = 0.5;

	if (use_normal) {
		vec2 slope = layered_slope(normal_tex, uv_a, uv_b, mix_amount);
		vec3 world_normal = slope_normal(slope, normal_strength);
		NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	}

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		ROUGHNESS = max(ROUGHNESS, SMOOTHEST);
		AO_LIGHT_AFFECT = 0.0;
	}
}
