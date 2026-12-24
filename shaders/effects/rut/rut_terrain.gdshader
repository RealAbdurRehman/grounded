shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "res://shaders/common/display.gdshaderinc"
#include "res://shaders/world/terrain3d_look.gdshaderinc"

uniform sampler2DArray heights : filter_linear, repeat_disable;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2DArray rut_cut : filter_nearest;
uniform int rut_body = 0;

uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

uniform vec4 style_a[32];
uniform vec4 style_b[32];

uniform vec3 floor_tints[32];
uniform vec3 berm_tints[32];
uniform vec3 shadow_tints[32];

uniform vec3 scatters[32];

const float TILE_M = 1.6;
const float SAMPLES = 49.0;
const float SPACING = 1.0 / (SAMPLES - 1.0);

const float DETAIL_FROM_M = 18.0;
const float DETAIL_TO_M = 22.0;

const float SKIRT_M = 0.22;

const ivec2 RUT_CELLS = ivec2(1280, 1280);
const int RUT_SLICE = 32;
const ivec2 APRON_TOWARD[9] = ivec2[](
	ivec2(0, 0), ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1),
	ivec2(1, 1), ivec2(-1, 1), ivec2(1, -1), ivec2(-1, -1));

const float PITCH_M = 0.07;
const float LUMP_TILE_M = 0.35;
const float DEEP_M = 0.1;

const int SHADOW_STEPS = 5;
const float SHADOW_STEP_M = 0.035;

varying vec2 tile_uv;
varying flat float slot;
varying float v_apron;

varying vec4 v_style_a;
varying vec4 v_style_b;

varying vec4 v_tints_a;
varying vec4 v_tints_b;
varying vec4 v_tints_c;

vec3 field(vec2 uv) {
	return vec3((clamp(uv, 0.0, 1.0) * (SAMPLES - 1.0) + 0.5) / SAMPLES, slot);
}

float height_at(ivec2 vertex) {
	return texelFetch(_height_maps, get_index_coord(vec2(vertex)), 0).r;
}

float surface_height(vec2 at) {
	vec2 q = at * _vertex_density;
	ivec2 i = ivec2(floor(q));
	vec2 f = q - vec2(i);

	float h00 = height_at(i);
	float h10 = height_at(i + ivec2(1, 0));
	float h01 = height_at(i + ivec2(0, 1));
	float h11 = height_at(i + ivec2(1, 1));

	if (((i.x + i.y) & 1) == 0) {
		if (f.x >= f.y) return h00 + (h10 - h00) * f.x + (h11 - h10) * f.y;
		return h00 + (h11 - h01) * f.x + (h01 - h00) * f.y;
	}

	if (f.x + f.y <= 1.0) return h00 + (h10 - h00) * f.x + (h01 - h00) * f.y;
	return h11 + (h01 - h11) * (1.0 - f.x) + (h10 - h11) * (1.0 - f.y);
}

bool rut_cell(ivec2 cell) {
	ivec2 pixel = cell + RUT_CELLS / 2;
	if (pixel.x < 0 || pixel.y < 0 || pixel.x >= RUT_CELLS.x || pixel.y >= RUT_CELLS.y) return false;

	ivec4 bodies = ivec4(texelFetch(rut_cut, ivec3(pixel.x, pixel.y % RUT_SLICE, pixel.y / RUT_SLICE), 0) * 255.0 + 0.5);
	return any(equal(bodies, ivec4(rut_body)));
}

int painted_id(ivec2 vertex) {
	uint control = floatBitsToUint(texelFetch(_control_maps, get_index_coord(vec2(vertex)), 0).r);
	return DECODE_BLEND(control) > 0.5 ? DECODE_OVER(control) : DECODE_BASE(control);
}

void blend_style(vec2 at, out vec4 a, out vec4 b, out vec4 tints_a, out vec4 tints_b, out vec4 tints_c) {
	vec2 q = at * _vertex_density;
	ivec2 i = ivec2(floor(q));
	vec2 f = q - vec2(i);
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	ivec4 ids = ivec4(painted_id(i), painted_id(i + ivec2(1, 0)), painted_id(i + ivec2(0, 1)), painted_id(i + ivec2(1, 1)));

	a = vec4(0.0);
	b = vec4(0.0);
	vec3 floor_tint = vec3(0.0);
	vec3 berm_tint = vec3(0.0);
	vec3 shadow_tint = vec3(0.0);
	vec3 scatter = vec3(0.0);

	for (int k = 0; k < 4; k++) {
		int id = ids[k];
		a += style_a[id] * w[k];
		b += style_b[id] * w[k];
		floor_tint += floor_tints[id] * w[k];
		berm_tint += berm_tints[id] * w[k];
		shadow_tint += shadow_tints[id] * w[k];
		scatter += scatters[id] * w[k];
	}

	tints_a = vec4(floor_tint, berm_tint.r);
	tints_b = vec4(berm_tint.gb, shadow_tint.rg);
	tints_c = vec4(shadow_tint.b, scatter);
}

void vertex() {
	v_camera_pos = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;

	vec3 origin = MODEL_MATRIX[3].xyz;
	slot = INSTANCE_CUSTOM.r;

	bool skirt = VERTEX.y < -0.5;
	int apron = int(round(VERTEX.y));
	vec2 uv = VERTEX.xz;

	if (apron > 0 && rut_cell(ivec2(round(origin.xz / TILE_M)) + APRON_TOWARD[apron])) {
		uv = clamp(uv, 0.0, 1.0);
	}

	vec2 at = origin.xz + uv * TILE_M;

	float away = distance(INV_VIEW_MATRIX[3].xyz, vec3(at.x, origin.y, at.y));
	float seam = max(0.004, away * 0.0016);

	if (apron == 0) {
		at += (step(vec2(0.999), uv) - step(uv, vec2(0.001))) * seam;
	}

	tile_uv = (at - origin.xz) / TILE_M;
	v_apron = apron > 0 ? 1.0 : 0.0;

	vec4 a;
	vec4 b;
	vec4 tints_a;
	vec4 tints_b;
	vec4 tints_c;
	blend_style(at, a, b, tints_a, tints_b, tints_c);
	v_style_a = a;
	v_style_b = b;
	v_tints_a = tints_a;
	v_tints_b = tints_b;
	v_tints_c = tints_c;

	float height = textureLod(heights, field(tile_uv), 0.0).r;
	float water_depth_m = v_style_b.y;
	if (water_depth_m > 0.0) {
		float wet_style = smoothstep(0.05, 0.1, water_depth_m);
		height = max(height, -mix(1.0, water_depth_m, wet_style));
	}

	height *= 1.0 - smoothstep(DETAIL_FROM_M, DETAIL_TO_M, away);
	if (apron > 0) height = 0.0;

	v_vertex = vec3(at.x, surface_height(at) + height - (skirt ? SKIRT_M : 0.0), at.y);
	v_vertex_xz_dist = length(v_vertex.xz - v_camera_pos.xz);

	UV = at * _vertex_density;
	UV2 = fma(UV, vec2(_region_texel_size), vec2(0.5 * _region_texel_size));

	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	TerrainLook look = terrain_look(UV, UV2, dFdxCoarse(v_vertex), dFdyCoarse(v_vertex));

	float tread_m = v_style_a.x;
	float lumps_m = v_style_a.y;
	float floor_gloss = v_style_a.z;
	float flatten = v_style_a.w;
	float relief = v_style_b.x;
	float water_depth_m = v_style_b.y;
	float tear = v_style_b.z;
	float slide_only = v_style_b.w;
	vec3 floor_tint = v_tints_a.rgb;
	vec3 berm_tint = vec3(v_tints_a.a, v_tints_b.rg);
	vec3 shadow_tint = vec3(v_tints_b.ba, v_tints_c.r);
	vec3 scatter = v_tints_c.gba;

	vec2 uv = clamp(tile_uv, 0.0, 1.0);

	vec4 here = v_apron > 0.5 ? vec4(0.0) : texture(heights, field(uv));
	float height = here.r;
	float floor_k = here.g;
	float along = here.b;
	float churn = here.a;

	vec3 color = OUTPUT_IS_SRGB ? look.albedo : to_srgb(look.albedo);
	float rough = look.roughness;
	float depth = look.normal_map_depth;

	vec3 up = look.normal;
	vec3 normal = up;

	vec3 lump = texture(noise_tex, v_vertex.xz / LUMP_TILE_M).rgb;
	float patchy = texture(noise_tex, v_vertex.xz / 1.7).b;

	float ridge_k = smoothstep(0.001, 0.02, height);
	float marked = floor_k * (1.0 - slide_only);

	vec2 pixel_m = fwidth(v_vertex.xz);
	float fine = 1.0 - smoothstep(0.2, 0.55, max(pixel_m.x, pixel_m.y) * 1.3 / PITCH_M);
	float print_k = floor_k * (1.0 - smoothstep(0.2, 0.8, churn)) * fine * step(0.0001, tread_m);
	print_k *= 1.0 - 0.7 * smoothstep(0.35, 0.8, lump.b);

	float phase = fract(along / PITCH_M);
	float tread = smoothstep(0.0, 0.2, phase) * (1.0 - smoothstep(0.42, 0.64, phase));

	float lead = clamp(phase / 0.2, 0.0, 1.0);
	float trail = clamp((phase - 0.42) / 0.22, 0.0, 1.0);
	float tread_slope = (30.0 * lead * (1.0 - lead) * (1.0 - smoothstep(0.42, 0.64, phase))
			- 27.27 * trail * (1.0 - trail) * smoothstep(0.0, 0.2, phase)) / PITCH_M;

	float pool = 0.0;
	float shadow = 0.0;
	float hollow = 0.0;
	float steep = 0.0;

	if (floor_k > 0.003 || abs(height) > 0.0015) {
		vec2 east = min(uv + vec2(SPACING, 0.0), vec2(1.0));
		vec2 west = max(uv - vec2(SPACING, 0.0), vec2(0.0));
		vec2 south = min(uv + vec2(0.0, SPACING), vec2(1.0));
		vec2 north = max(uv - vec2(0.0, SPACING), vec2(0.0));

		vec4 at_east = textureLod(heights, field(east), 0.0);
		vec4 at_west = textureLod(heights, field(west), 0.0);
		vec4 at_south = textureLod(heights, field(south), 0.0);
		vec4 at_north = textureLod(heights, field(north), 0.0);

		vec2 span = vec2(east.x - west.x, south.y - north.y) * TILE_M;
		float slope_x = (at_east.r - at_west.r) / span.x;
		float slope_z = (at_south.r - at_north.r) / span.y;

		vec4 steps = max(vec4(east.x - uv.x, uv.x - west.x, south.y - uv.y, uv.y - north.y) * TILE_M,
				vec4(0.0001));
		vec4 jumps = abs(vec4(at_east.b, here.b, at_south.b, here.b)
				- vec4(here.b, at_west.b, here.b, at_north.b)) / steps;
		float steady = 1.0 - smoothstep(2.0, 3.2,
				length(vec2(max(jumps.x, jumps.y), max(jumps.z, jumps.w))));
		print_k *= steady;

		vec3 shaped = normalize(vec3(-slope_x * relief, 1.0, -slope_z * relief));
		normal = normalize(normal + shaped - vec3(0.0, 1.0, 0.0));
		depth *= 1.0 - flatten * floor_k;

		vec2 run = vec2(at_east.b - at_west.b, at_south.b - at_north.b) / span;
		vec2 bump = run * (tread_slope * tread_m * print_k);

		normal = normalize(normal - vec3(bump.x, 0.0, bump.y) * normal.y);

		float loose = max(ridge_k, floor_k * churn);
		normal = normalize(normal - vec3(lump.r - 0.5, 0.0, lump.g - 0.5)
				* (lumps_m * (loose * 150.0 + floor_k * 25.0)));

		vec2 crumb = texture(noise_tex, v_vertex.xz / 0.12).rg - 0.5;
		normal = normalize(normal - vec3(crumb.x, 0.0, crumb.y) * (ridge_k * lumps_m * 60.0));

		float sunk = clamp(-height / DEEP_M, 0.0, 1.0);
		hollow = sunk * (1.0 - shadow_tint.g);

		steep = smoothstep(0.3, 1.0, length(vec2(slope_x, slope_z)) * relief);
		marked = max(marked, steep * 0.7 * step(0.001, water_depth_m));

		color *= mix(vec3(1.0), floor_tint, marked * (0.75 + 0.5 * (patchy - 0.5)));
		color *= mix(vec3(1.0), berm_tint, ridge_k);
		color *= 1.0 + (lump.g - 0.5) * 0.3 * ridge_k;
		color *= 1.0 + (tread - 0.45) * 0.22 * print_k;
		color *= 1.0 - 0.35 * hollow;

		if (tear > 0.0) {
			float reached = smoothstep(0.25, 0.75, max(floor_k, ridge_k) + (lump.g - 0.5) * 0.9);
			float torn = tear * reached * smoothstep(0.3, 0.7,
					churn * 0.9 + (lump.b - 0.5) * 1.3 + (patchy - 0.5) * 0.8);
			vec3 soil = texture(soil_tex, v_vertex.xz / 3.0).rgb;
			float clod = smoothstep(0.3, 0.75, lump.r);

			color = mix(color, soil * vec3(0.8, 0.66, 0.5) * (0.7 + 0.55 * clod), torn * 0.94);
			normal = normalize(normal - vec3(lump.g - 0.5, 0.0, lump.r - 0.5) * (0.7 * torn));
			rough = mix(rough, 0.9, torn);
			depth *= 1.0 - torn;
		}

		if (slide_only > 0.0) {
			float line = textureLod(noise_tex, vec2(along * 0.12, (v_vertex.x + v_vertex.z) * 2.6), 0.0).b;
			float scratch = floor_k * smoothstep(0.06, 0.25, abs(line - 0.5));

			color = mix(color, color * floor_tint, scratch);
			rough = mix(rough, 0.55, scratch);
		}

		if (floor_gloss > 0.0) {
			float wet = max(floor_k * (1.0 - churn * 0.5), ridge_k * step(0.001, water_depth_m) * 0.3);
			rough = mix(rough, 1.0 - floor_gloss, wet);
		}

		rough = mix(rough, max(rough, 0.72), steep * step(0.001, water_depth_m));

		if (water_depth_m > 0.0) {
			pool = smoothstep(0.0, 0.012, -height - water_depth_m) * smoothstep(0.05, 0.1, water_depth_m);

			color = mix(color, color * vec3(0.9, 0.84, 0.76), pool);
			rough = mix(rough, 0.1, pool);

			vec2 ripple = (texture(noise_tex, v_vertex.xz / 0.9).rg - 0.5) * 0.12;
			normal = normalize(mix(normal, normalize(up + vec3(ripple.x, 0.0, ripple.y)), pool));
			depth *= 1.0 - pool;
		}

		float level = length(sun_direction.xz);
		float inside = smoothstep(-0.002, -0.014, height);
		if (inside > 0.0 && sun_direction.y > 0.05 && level > 0.01) {
			vec2 toward = sun_direction.xz / level;
			float climb_rate = sun_direction.y / level;

			for (int i = 1; i <= SHADOW_STEPS; i++) {
				float d = SHADOW_STEP_M * float(i);
				float there = textureLod(heights, field(uv + toward * (d / TILE_M)), 0.0).r;
				shadow = max(shadow, clamp((there - height - d * climb_rate) / 0.03, 0.0, 1.0));
			}

			shadow *= inside;
		}

		color *= mix(vec3(1.0), shadow_tint, shadow * (1.0 - pool));
	}

	normal = normalize(vec3(normal.x, max(normal.y, 0.2), normal.z));

	ALBEDO = clamp(color, 0.0, 1.0);
	EMISSION = ALBEDO * scatter * floor_k;

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		EMISSION = to_linear(EMISSION);
	}

	ROUGHNESS = clamp(rough, 0.0, 1.0);
	SPECULAR = look.specular * (1.0 - 0.5 * steep * step(0.001, water_depth_m));

	NORMAL = mat3(VIEW_MATRIX) * normal;
	TANGENT = mat3(VIEW_MATRIX) * look.tangent;
	BINORMAL = mat3(VIEW_MATRIX) * look.binormal;
	NORMAL_MAP = look.normal_map;
	NORMAL_MAP_DEPTH = depth;

	AO = look.ao * (1.0 - 0.7 * hollow * (1.0 - pool));
	AO_LIGHT_AFFECT = look.ao_affect;
}
