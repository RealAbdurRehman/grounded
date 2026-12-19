shader_type spatial;

#include "res://shaders/common/display.gdshaderinc"
#include "res://shaders/common/layers.gdshaderinc"

uniform sampler2D markings_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D albedo_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tint : source_color = vec4(1.0, 0.98, 0.95, 1.0);

uniform float tile_m = 6.0;

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;

uniform float paint_brightness : hint_range(0.0, 1.0) = 0.8;
uniform float paint_roughness : hint_range(0.0, 1.0) = 0.6;

uniform bool verge = false;
uniform sampler2D verge_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float verge_tile_m = 2.5;
uniform float grass_tile_m = 24.0;

uniform float wear : hint_range(0.0, 1.0) = 1.0;
uniform float dust_amount : hint_range(0.0, 1.0) = 1.0;
uniform vec4 dust_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 world_at;
varying vec3 world_up;

const float PLAIN_GREY = 0.25;

const float VERGE_EDGE = 0.1;
const float SIDE_EDGE = 0.125;

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 19.3));
}

float crack_edge(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float first = 8.0;
	float second = 8.0;

	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 step_to = vec2(float(x), float(y));
			float d = length(step_to + hash2(cell + step_to) - local);
			if (d < first) {
				second = first;
				first = d;
			} else if (d < second) {
				second = d;
			}
		}
	}

	return second - first;
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 w = world_at.xz;
	float close_fade = 1.0 - smoothstep(16.0, 38.0, length(VERTEX));

	vec2 uv_a = w / tile_m;
	vec2 uv_b = second_layer(uv_a);

	float mix_amount = layer_mix(w);
	float keep = layer_keep(mix_amount);

	vec3 color = layered_color(albedo_tex, uv_a, uv_b, mix_amount);

	float slow_change = slow_shade(w);
	color *= 1.0 + slow_change * 0.3;
	color = clamp(color, 0.0, 1.0) * AS_SET(tint.rgb);
	color = color * 1.2 + 0.008;

	float column = floor(UV.x * 8.0);
	float lane_t = clamp(UV.x * 8.0 - column, 0.0, 1.0);
	float is_lane = step(1.0, column);

	float broad = value_noise(w / 7.0);
	float grain = value_noise(w * 1.6);
	color *= 1.0 + ((broad - 0.5) * 0.6 + (grain - 0.5) * 0.2) * wear;

	float track_a = (lane_t - 0.29) / 0.085;
	float track_b = (lane_t - 0.71) / 0.085;
	float track = max(exp(-track_a * track_a), exp(-track_b * track_b)) * is_lane;
	track *= 0.45 + 0.9 * value_noise(w * 0.55 + 3.1);
	float oil_c = (lane_t - 0.5) / 0.09;
	float oil = exp(-oil_c * oil_c) * is_lane * (0.4 + 0.8 * value_noise(w * 0.8 + 8.0));

	color *= 1.0 - 0.28 * oil * wear;
	color = mix(color, color * 1.35 + 0.025, clamp(track, 0.0, 1.0) * 0.85 * wear);

	float repair_n = value_noise(w / 11.0 + 41.0);
	float repair_w = max(fwidth(repair_n) * 1.5, 0.004);
	float repair = 1.0 - smoothstep(-repair_w, repair_w, 0.7 - repair_n);
	float repair_edge = 1.0 - smoothstep(0.0, repair_w * 2.0, abs(repair_n - 0.7));
	color *= (1.0 - 0.2 * repair * wear) * (1.0 - 0.45 * repair_edge * wear);

	float damage = smoothstep(0.5, 0.76, value_noise(w / 8.5 + 7.3));
	damage += clamp(track, 0.0, 1.0) * 0.4 * smoothstep(0.3, 0.6, value_noise(w / 13.0 + 1.7));
	damage = clamp(damage, 0.0, 1.0) * wear;

	float crack = 0.0;
	if (damage * close_fade > 0.02) {
		vec2 cell_at = w / 1.1 + (vec2(value_noise(w * 1.3), value_noise(w * 1.3 + 7.7)) - 0.5) * 1.2;
		float crack_w = max(0.035, length(fwidth(cell_at)) * 1.1);
		float broken = smoothstep(0.38, 0.62, value_noise(w * 3.1 + 2.9));
		crack = (1.0 - smoothstep(0.0, crack_w, crack_edge(cell_at))) * damage * close_fade * broken;
	}

	float line_n = value_noise(w / 4.5 + 19.0);
	float line_w = max(fwidth(line_n) * 1.2, 0.015);
	float line_mask = smoothstep(0.45, 0.7, value_noise(w / 21.0 + 5.0));
	float long_crack = (1.0 - smoothstep(0.0, line_w, abs(line_n - 0.5))) * line_mask * wear;

	float cracked = clamp(crack + long_crack * 0.8, 0.0, 1.0);
	float seam_at = UV.y * 2.0;
	float seam_d = abs(fract(seam_at + 0.5) - 0.5);
	float seam_w = max(0.007, fwidth(seam_at) * 1.2);
	float seam_on = step(0.62, hash(vec2(floor(seam_at + 0.5), floor(w.x / 29.0) + floor(w.y / 31.0) * 7.0)));
	float seam = (1.0 - smoothstep(0.0, seam_w, seam_d)) * seam_on * is_lane * wear;

	cracked = clamp(cracked + seam * 0.9, 0.0, 1.0);
	color *= 1.0 - 0.55 * cracked;

	vec3 marking = texture(markings_tex, UV).rgb;
	float painted = smoothstep(0.32, 0.6, max(marking.r, marking.g));
	float chip = smoothstep(0.2, 0.5, value_noise(w * 7.0) * 0.65 + value_noise(w * 21.0) * 0.35 + (grain - 0.5) * 0.2);
	painted *= mix(1.0, chip, 0.5 * wear);
	float edge_shade = clamp(marking.b / PLAIN_GREY, 0.0, 1.0);

	vec3 paint_color = marking * paint_brightness * mix(0.8, 1.0, chip);
	paint_color = mix(paint_color, vec3(dot(paint_color, vec3(0.3, 0.59, 0.11))), 0.22);
	vec3 surface = mix(color * mix(edge_shade, 1.0, painted), paint_color, painted);

	vec3 orm = layered(orm_tex, uv_a, uv_b, mix_amount);
	float rough = mix(orm.g, paint_roughness, painted);
	rough = mix(rough, 0.95, cracked * 0.6);
	float occlusion = orm.r;

	vec2 slope = layered_slope(normal_tex, uv_a, uv_b, mix_amount) * normal_strength;

	vec3 soil_mean = textureLod(verge_tex, w / verge_tile_m, 8.0).rgb;
	vec3 dust_color = soil_mean * 0.85 * AS_SET(dust_tint.rgb);

	float side_edge = mix(smoothstep(0.55, 1.0, lane_t), 1.0, 1.0 - is_lane);
	float dust_n = value_noise(w * 2.3) * 0.55 + value_noise(w * 8.0) * 0.45;
	float veil = smoothstep(0.6, 0.85, value_noise(w * vec2(0.12, 0.9) + 9.0));
	float dust = clamp(side_edge * side_edge * (0.5 + 0.9 * dust_n) - 0.45 + veil * 0.35, 0.0, 1.0) * dust_amount;
	dust *= 1.0 - 0.75 * clamp(track, 0.0, 1.0);

	surface = mix(surface, dust_color * (0.85 + 0.3 * dust_n), dust * 0.75);
	rough = mix(rough, 0.95, dust);

	vec2 across_x = dFdx(w);
	vec2 across_y = dFdy(w);

	vec2 across_u = vec2(dFdx(UV.x), dFdy(UV.x));

	if (verge && UV.x < SIDE_EDGE) {
		float area = abs(across_x.x * across_y.y - across_x.y * across_y.x);
		vec2 climb = vec2(
				across_u.x * across_y.y - across_x.y * across_u.y,
				across_x.x * across_u.y - across_u.x * across_y.x);
		float m_per_u = area / max(length(climb), 1e-12);
		float inset = (VERGE_EDGE - UV.x) * m_per_u;
		float edge_m = UV.x * m_per_u;

		float gutter_m = VERGE_EDGE * m_per_u;
		float chew = value_noise(w * 3.0) * 0.6 + value_noise(w * 11.0) * 0.4;
		if (UV.x < VERGE_EDGE && smoothstep(0.2, 0.8, chew) > smoothstep(0.0, 0.9, edge_m / gutter_m) * 1.02) {
			discard;
		}

		float ragged = value_noise(w * 1.9) - 0.5;
		float soil_m = inset + ragged * 0.9 + (value_noise(w * 6.3) - 0.5) * 0.35;
		float soil = smoothstep(-0.25, 0.3, soil_m);
		float grassy = smoothstep(0.4, 1.0, inset + ragged * 0.35) * 0.35;

		vec3 stones = textureGrad(verge_tex, w / verge_tile_m,
				across_x / verge_tile_m, across_y / verge_tile_m).rgb;
		vec3 dirt = mix(stones * 0.85 * AS_SET(dust_tint.rgb), dust_color, 0.35);

		vec2 at_a = w / grass_tile_m;
		vec2 at_b = second_layer(at_a);
		vec2 ax = across_x / grass_tile_m;
		vec2 ay = across_y / grass_tile_m;
		vec2 bx = TURN * ax * SECOND_SCALE;
		vec2 by = TURN * ay * SECOND_SCALE;

		vec3 grass_a = textureGrad(grass_tex, at_a, ax, ay).rgb;
		vec3 grass_b = textureGrad(grass_tex, at_b, bx, by).rgb;
		vec3 grass_mean = textureLod(grass_tex, at_a, 10.0).rgb;
		vec3 turf = grass_mean + (mix(grass_a, grass_b, mix_amount) - grass_mean) * keep;
		turf = clamp(turf * (1.0 + slow_change * 0.3), 0.0, 1.0);

		vec3 turf_orm = mix(textureGrad(grass_orm_tex, at_a, ax, ay).rgb,
				textureGrad(grass_orm_tex, at_b, bx, by).rgb, mix_amount);

		vec2 g_a = textureGrad(grass_normal_tex, at_a, ax, ay).xy * 2.0 - 1.0;
		vec2 g_b = textureGrad(grass_normal_tex, at_b, bx, by).xy * 2.0 - 1.0;
		g_b = vec2(dot(g_b, TURN[0]), dot(g_b, TURN[1]));

		surface = mix(surface, mix(dirt, turf, grassy), soil);
		rough = mix(rough, mix(0.95, turf_orm.g, grassy), soil);
		occlusion = mix(occlusion, mix(1.0, turf_orm.r, grassy), soil);
		slope = mix(slope, mix(g_a, g_b, mix_amount) * grassy, soil);
	}

	ALBEDO = surface;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = 0.0;

	AO = occlusion;
	AO_LIGHT_AFFECT = 0.5;

	vec3 bumped = normalize(normalize(world_up) + vec3(slope.x, 0.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		ROUGHNESS = max(ROUGHNESS, SMOOTHEST);
		AO_LIGHT_AFFECT = 0.0;
	}
}
