shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

#include "res://shaders/common/display.gdshaderinc"

uniform sampler2DArray cells : filter_nearest, repeat_disable;
uniform sampler2D strokes : filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 volume_origin;
uniform vec3 volume_cells = vec3(1.0);

uniform float cell_m = 0.05;
uniform float depth_m = 0.09;

uniform bool trim = false;

uniform vec3 haze_color : source_color = vec3(0.74, 0.77, 0.8);
uniform vec3 scuff_color : source_color = vec3(0.86, 0.87, 0.88);

uniform vec3 primer_color : source_color = vec3(0.72, 0.71, 0.68);
uniform vec3 metal_color : source_color = vec3(0.66, 0.64, 0.61);

uniform vec3 grime_color : source_color = vec3(0.11, 0.1, 0.095);

uniform vec3 trim_scuff_color : source_color = vec3(0.5, 0.5, 0.49);
uniform vec3 trim_under_color : source_color = vec3(0.33, 0.33, 0.32);
uniform vec3 trim_raw_color : source_color = vec3(0.15, 0.15, 0.15);

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
}

float sharpened(float value) {
	return clamp((value - 0.5) * 1.9 + 0.5, 0.0, 1.0);
}

vec4 deposit_of(float kind) {
	if (kind < 0.38) return vec4(0.7, 0.67, 0.6, 0.9);
	if (kind < 0.5) return vec4(0.42, 0.36, 0.27, 0.8);
	if (kind < 0.6) return vec4(0.62, 0.47, 0.27, 0.85);
	if (kind < 0.72) return vec4(0.2, 0.13, 0.065, 0.92);
	if (kind < 0.88) return vec4(0.13, 0.17, 0.035, 0.88);

	return vec4(0.1, 0.065, 0.035, 0.96);
}

void fragment() {
	vec3 over_x = dFdx(rest);
	vec3 over_y = dFdy(rest);

	vec3 grid = floor((rest - volume_origin) / cell_m);
	if (any(lessThan(grid, vec3(0.0))) || any(greaterThanEqual(grid, volume_cells))) discard;

	ivec3 cell = ivec3(grid);
	vec4 first = texelFetch(cells, ivec3(cell.z, cell.y, cell.x * 2), 0);
	vec4 second = texelFetch(cells, ivec3(cell.z, cell.y, cell.x * 2 + 1), 0);

	if (first + second == vec4(0.0)) discard;

	float pixel_m = max(length(over_x), length(over_y));
	float blur_fine = smoothstep(0.0013, 0.0042, pixel_m);
	float blur_broad = smoothstep(0.007, 0.024, pixel_m);

	float hard = -1.0;
	float hard_kind = 0.0;
	float hard_fine = 0.5;
	float hard_break = 0.5;

	float smear = -1.0;
	float smear_kind = 0.0;
	float smear_fine = 0.5;

	float haze = 0.0;

	for (int i = 0; i < 8; i++) {
		float stored = i < 4 ? first[i] : second[i - 4];
		int id = int(stored * 255.0 + 0.5);
		if (id == 0) continue;

		vec4 from = texelFetch(strokes, ivec2(0, id), 0);
		vec4 to = texelFetch(strokes, ivec2(1, id), 0);
		vec4 facing = texelFetch(strokes, ivec2(2, id), 0);

		vec3 axis = to.xyz - from.xyz;
		float run_m = max(length(axis), 0.001);
		vec3 along = axis / run_m;
		vec3 across = cross(facing.xyz, along);

		vec3 offset = rest - from.xyz;
		float u = dot(offset, along);
		float v = dot(offset, across);
		float deep = abs(dot(offset, facing.xyz));
		float width = from.w;

		if (u < 0.0 || u > run_m || abs(v) > width * 1.2 || deep > depth_m) continue;

		float seed = fract(float(id) * 0.6180339);

		vec2 slope_u = vec2(dot(over_x, along), dot(over_y, along));
		vec2 slope_v = vec2(dot(over_x, across), dot(over_y, across));

		vec2 broad_at = vec2(seed, v * 4.2 + seed * 3.0);
		vec2 fine_at = vec2(seed * 0.37 + u * 0.015, v * 7.5 + seed * 7.0);
		vec2 break_at = vec2(u * 0.28 + seed * 5.0, v * 6.5 + seed);

		float broad = sharpened(textureGrad(noise_tex, broad_at,
				vec2(0.0, slope_v.x * 4.2), vec2(0.0, slope_v.y * 4.2)).r);
		float fine = sharpened(textureGrad(noise_tex, fine_at,
				vec2(slope_u.x * 0.015, slope_v.x * 7.5), vec2(slope_u.y * 0.015, slope_v.y * 7.5)).g);
		float breaks = sharpened(textureGrad(noise_tex, break_at,
				vec2(slope_u.x * 0.28, slope_v.x * 6.5), vec2(slope_u.y * 0.28, slope_v.y * 6.5)).b);

		broad = mix(broad, 0.5, blur_broad * 0.7);
		fine = mix(fine, 0.5, blur_fine);

		float line = broad * 0.42 + fine * 0.58;
		float t = u / run_m;

		float starts = smoothstep(0.0, 0.05 + (1.0 - fine) * 0.22, t);
		float ends = 1.0 - smoothstep(0.18 + broad * 0.42, 0.6 + fine * 0.4, t);
		float sides = 1.0 - smoothstep(0.45, 1.0, abs(v) / width + (fine - 0.5) * 0.45);
		float fits = 1.0 - smoothstep(0.65, 1.0, deep / depth_m);

		float strength = to.w * starts * ends * sides * fits;
		float level = strength * 1.35 + (line - 0.5) * 1.5 * smoothstep(0.0, 0.3, strength)
				+ (breaks - 0.5) * 0.55 - 0.3;

		if (strength <= 0.002) continue;

		haze = max(haze, strength);

		if (facing.w > 0.5) {
			if (level > smear) {
				smear = level;
				smear_kind = facing.w;
				smear_fine = fine;
			}
		} else if (level > hard) {
			hard = level;
			hard_kind = facing.w;
			hard_fine = fine;
			hard_break = breaks;
		}
	}

	float soft = clamp(fwidth(max(hard, -0.45)) * 0.8 + pixel_m * 14.0, 0.05, 0.38);

	vec3 color = AS_SET(haze_color);
	float cover = smoothstep(0.05, 0.9, haze) * 0.13;
	float rough = 0.55;
	float metal = 0.0;

	float scuff = smoothstep(-soft, soft, hard) * 0.72;
	float under = smoothstep(0.27 - soft, 0.27 + soft, hard);
	float bare = smoothstep(0.58 - soft, 0.58 + soft, hard);

	color = mix(color, trim ? AS_SET(trim_scuff_color) : AS_SET(scuff_color), scuff / max(scuff + cover, 0.001));
	cover = max(cover, scuff);

	vec3 beneath = trim ? AS_SET(trim_under_color) : AS_SET(primer_color);
	color = mix(color, beneath * (0.88 + hard_fine * 0.22), under);
	cover = max(cover, under * 0.97);
	rough = mix(rough, 0.68, under);

	vec3 raw = trim ? AS_SET(trim_raw_color) : AS_SET(metal_color);
	color = mix(color, raw * (0.72 + hard_fine * 0.5), bare);
	rough = mix(rough, trim ? 0.85 : 0.3 + hard_break * 0.25, bare);
	metal = mix(metal, trim ? 0.0 : 0.75, bare);

	float asphalt = 1.0 - step(0.15, hard_kind);
	float grime = under * asphalt
			* smoothstep(0.6 - soft * 0.5, 0.84 + soft * 0.5, hard_fine * 0.35 + hard_break * 0.65);
	color = mix(color, AS_SET(grime_color), grime * 0.55);
	rough = mix(rough, 0.8, grime);
	metal *= 1.0 - grime;

	float dusty = step(0.15, hard_kind);
	vec4 mineral = deposit_of(hard_kind);
	float carried = dusty * smoothstep(-soft, 0.12 + soft, hard)
			* smoothstep(0.42, 0.62, hard_break * 0.65 + hard_fine * 0.35) * mineral.a;
	color = mix(color, mineral.rgb * (0.85 + hard_fine * 0.3), carried);
	cover = max(cover, carried);
	rough = mix(rough, 0.92, carried);
	metal *= 1.0 - carried;

	if (smear > -1.0) {
		vec4 soil = deposit_of(smear_kind);
		float laid = smoothstep(-0.28 - soft, 0.12 + soft, smear) * soil.a;

		color = mix(color, soil.rgb * (0.7 + smear_fine * 0.6), laid / max(laid + cover * (1.0 - laid), 0.001));
		cover = max(cover, laid);
		rough = mix(rough, 0.95, laid);
		metal *= 1.0 - laid;
	}

	if (cover < 0.015) discard;

	ALBEDO = clamp(color, 0.0, 1.0);
	ALPHA = clamp(cover, 0.0, 1.0);
	ROUGHNESS = rough;
	METALLIC = metal;

	if (!OUTPUT_IS_SRGB) {
		ALPHA = linear_alpha(ALBEDO, ALPHA);
		ALBEDO = to_linear(ALBEDO);
	}
}
