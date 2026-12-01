shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;

#include "res://shaders/common/display.gdshaderinc"

uniform sampler2D albedo_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool use_normal = true;
uniform bool use_orm = true;

uniform vec4 tint : source_color = vec4(1.0);

uniform float tile_m = 6.0;

uniform float normal_strength = 1.0;
uniform float roughness_scale = 1.0;

uniform float variation = 1.0;

uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform sampler2DArray bases : filter_linear, repeat_disable;
uniform bool draped = false;
uniform sampler2DArray rut_cut : filter_nearest;
uniform vec4 rut_rects[32];
uniform float rut_levels[32];

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 area = vec4(-1000.0, -1000.0, 1000.0, 1000.0);

uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

uniform float tread_m = 0.004;
uniform float lumps_m = 0.004;

uniform vec3 floor_tint : source_color = vec3(0.8);
uniform vec3 berm_tint : source_color = vec3(1.0);

uniform float floor_gloss = 0.0;
uniform float flatten = 0.5;
uniform float relief = 1.0;

uniform vec3 shadow_tint : source_color = vec3(0.45);
uniform vec3 scatter : source_color = vec3(0.0);

uniform float water_depth_m = 0.0;
uniform float tear = 0.0;
uniform float slide_only = 0.0;

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
const float SECOND_SCALE = 0.83;
const vec2 SECOND_SHIFT = vec2(0.31, 0.77);

const float TILE_M = 1.6;
const float SAMPLES = 49.0;
const float SPACING = 1.0 / (SAMPLES - 1.0);

const float DETAIL_FROM_M = 18.0;
const float DETAIL_TO_M = 22.0;

const float SKIRT_M = 0.22;

const float PITCH_M = 0.07;
const float LUMP_TILE_M = 0.35;
const float DEEP_M = 0.1;

const ivec2 RUT_CELLS = ivec2(1280, 1280);
const int RUT_SLICE = 32;
const float RUT_LEVEL_M = 0.006;

const float BASE_SAMPLES = 9.0;
const float BASE_STEP = 1.0 / (BASE_SAMPLES - 1.0);
const float BASE_LIFT_M = 0.012;

const int SHADOW_STEPS = 5;
const float SHADOW_STEP_M = 0.035;

varying vec3 world;
varying vec2 tile_uv;
varying vec3 ground_normal;

varying flat float slot;
varying flat float surface_y;
varying flat ivec2 cell;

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

vec3 field(vec2 uv) {
	return vec3((clamp(uv, 0.0, 1.0) * (SAMPLES - 1.0) + 0.5) / SAMPLES, slot);
}

vec2 base_at(vec2 uv) {
	vec2 inside = (clamp(uv, 0.0, 1.0) * (BASE_SAMPLES - 1.0) + 0.5) / BASE_SAMPLES;

	return textureLod(bases, vec3(inside, slot), 0.0).rg;
}

bool covered(vec3 at) {
	ivec2 pixel = cell + RUT_CELLS / 2;
	ivec3 texel = ivec3(pixel.x, pixel.y % RUT_SLICE, pixel.y / RUT_SLICE);
	ivec4 bodies = ivec4(texelFetch(rut_cut, texel, 0) * 255.0 + 0.5);

	for (int i = 0; i < 4; i++) {
		int body = bodies[i];
		if (body == 0) break;

		vec4 rect = rut_rects[body];
		bool within = all(greaterThanEqual(at.xz, rect.xy)) && all(lessThanEqual(at.xz, rect.zw));

		if (within && rut_levels[body] > surface_y + RUT_LEVEL_M) return true;
	}

	return false;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	slot = INSTANCE_CUSTOM.r;
	surface_y = origin.y;
	cell = ivec2(round(origin.xz / TILE_M));

	bool skirt = VERTEX.y < -0.5;
	vec2 uv = VERTEX.xz;
	vec2 at = origin.xz + uv * TILE_M;

	float away = distance(INV_VIEW_MATRIX[3].xyz, vec3(at.x, origin.y, at.y));
	float seam = max(0.004, away * 0.0016);

	at += (step(vec2(0.999), uv) - step(uv, vec2(0.001))) * seam;
	at = clamp(at, area.xy, area.zw);

	tile_uv = (at - origin.xz) / TILE_M;

	float height = textureLod(heights, field(tile_uv), 0.0).r;
	if (water_depth_m > 0.0) height = max(height, -water_depth_m);

	height *= 1.0 - smoothstep(DETAIL_FROM_M, DETAIL_TO_M, away);

	float base = 0.0;
	ground_normal = vec3(0.0, 1.0, 0.0);

	if (draped) {
		base = base_at(tile_uv).r;

		vec2 low = max(tile_uv - BASE_STEP, vec2(0.0));
		vec2 high = min(tile_uv + BASE_STEP, vec2(1.0));
		vec2 span = max(high - low, vec2(0.0001)) * TILE_M;

		float rise_x = base_at(vec2(high.x, tile_uv.y)).r - base_at(vec2(low.x, tile_uv.y)).r;
		float rise_z = base_at(vec2(tile_uv.x, high.y)).r - base_at(vec2(tile_uv.x, low.y)).r;

		ground_normal = normalize(vec3(-rise_x / span.x, 1.0, -rise_z / span.y));
		skirt = false;
	}

	world = vec3(at.x, origin.y + base + height - (skirt ? SKIRT_M : 0.0), at.y);

	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;

	vec4 shown = PROJECTION_MATRIX * vec4(VERTEX, 1.0);

	if (draped) {
		vec3 above = (VIEW_MATRIX * vec4(at.x, origin.y + base + BASE_LIFT_M, at.y, 1.0)).xyz;
		vec3 up_view = (VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz;

		float facing = dot(VERTEX, up_view);
		if (facing < -0.0001) VERTEX *= clamp(dot(above, up_view) / facing, 0.01, 1.0);

		vec4 on_top = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
		shown.z = on_top.z / on_top.w * shown.w;
	}

	POSITION = shown;
}

void fragment() {
	if (draped) {
		if (base_at(tile_uv).g < 0.5) discard;
	} else if (covered(world)) {
		discard;
	}

	vec2 uv = clamp(tile_uv, 0.0, 1.0);

	vec4 here = texture(heights, field(uv));
	float height = here.r;
	float floor_k = here.g;
	float along = here.b;
	float churn = here.a;

	vec2 uv_a = world.xz / tile_m;
	vec2 uv_b = TURN * uv_a * SECOND_SCALE + SECOND_SHIFT;

	float mix_amount = smoothstep(0.3, 0.7, value_noise(world.xz / 13.0)) * variation;

	vec3 color_a = texture(albedo_tex, uv_a).rgb;
	vec3 color_b = texture(albedo_tex, uv_b).rgb;
	vec3 average = textureLod(albedo_tex, uv_a, 10.0).rgb;

	float keep = 1.0 / sqrt((1.0 - mix_amount) * (1.0 - mix_amount) + mix_amount * mix_amount);
	vec3 color = average + (mix(color_a, color_b, mix_amount) - average) * keep;

	float slow_change = value_noise(world.xz / 37.0) - 0.5;
	color *= 1.0 + slow_change * 0.3 * variation;
	color = clamp(color, 0.0, 1.0) * AS_SET(tint.rgb);

	float rough = 1.0;
	float occlusion = 1.0;
	if (use_orm) {
		vec3 orm_a = texture(orm_tex, uv_a).rgb;
		vec3 orm_b = texture(orm_tex, uv_b).rgb;
		vec3 orm = mix(orm_a, orm_b, mix_amount);

		occlusion = orm.r;
		rough = orm.g;
	}

	rough = clamp(rough * roughness_scale, 0.04, 1.0);

	vec3 up = vec3(0.0, 1.0, 0.0);

	vec3 normal = up;
	if (use_normal) {
		vec2 n_a = texture(normal_tex, uv_a).xy * 2.0 - 1.0;
		vec2 n_b = texture(normal_tex, uv_b).xy * 2.0 - 1.0;

		n_b = vec2(dot(n_b, TURN[0]), dot(n_b, TURN[1]));
		vec2 slope = mix(n_a, n_b, mix_amount);
		vec3 n = vec3(slope, sqrt(max(1.0 - dot(slope, slope), 0.0)));

		normal = normalize(vec3(n.x * normal_strength, n.z, -n.y * normal_strength));
	}

	vec3 lump = texture(noise_tex, world.xz / LUMP_TILE_M).rgb;
	float patchy = texture(noise_tex, world.xz / 1.7).b;

	float ridge_k = smoothstep(0.001, 0.012, height);
	float marked = floor_k * (1.0 - slide_only);

	vec2 pixel_m = fwidth(world.xz);
	float fine = 1.0 - smoothstep(0.2, 0.55, max(pixel_m.x, pixel_m.y) * 1.3 / PITCH_M);
	float print_k = floor_k * (1.0 - smoothstep(0.2, 0.8, churn)) * fine * step(0.0001, tread_m);

	float phase = fract(along / PITCH_M);
	float tread = smoothstep(0.0, 0.2, phase) * (1.0 - smoothstep(0.42, 0.64, phase));

	float lead = clamp(phase / 0.2, 0.0, 1.0);
	float trail = clamp((phase - 0.42) / 0.22, 0.0, 1.0);
	float tread_slope = (30.0 * lead * (1.0 - lead) * (1.0 - smoothstep(0.42, 0.64, phase))
			- 27.27 * trail * (1.0 - trail) * smoothstep(0.0, 0.2, phase)) / PITCH_M;

	float pool = 0.0;
	float shadow = 0.0;
	float hollow = 0.0;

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
		normal = normalize(mix(normal, up, flatten * floor_k) + shaped - up);

		vec2 run = vec2(at_east.b - at_west.b, at_south.b - at_north.b) / span;
		vec2 bump = run * (tread_slope * tread_m * print_k);

		normal = normalize(normal - vec3(bump.x, 0.0, bump.y) * normal.y);

		float loose = max(ridge_k, floor_k * churn);
		normal = normalize(normal - vec3(lump.r - 0.5, 0.0, lump.g - 0.5)
				* (lumps_m * (loose * 150.0 + floor_k * 25.0)));

		float sunk = clamp(-height / DEEP_M, 0.0, 1.0);
		hollow = sunk * (1.0 - AS_SET(shadow_tint).g);

		color *= mix(vec3(1.0), AS_SET(floor_tint), marked * (0.75 + 0.5 * (patchy - 0.5)));
		color *= mix(vec3(1.0), AS_SET(berm_tint), ridge_k);
		color *= 1.0 + (tread - 0.45) * 0.22 * print_k;
		color *= 1.0 - 0.35 * hollow;

		if (tear > 0.0) {
			float reached = smoothstep(0.25, 0.75, max(floor_k, ridge_k) + (lump.g - 0.5) * 0.9);
			float torn = tear * reached * smoothstep(0.3, 0.7,
					churn * 0.9 + (lump.b - 0.5) * 1.3 + (patchy - 0.5) * 0.8);
			vec3 soil = texture(soil_tex, world.xz / 3.0).rgb;
			float clod = smoothstep(0.3, 0.75, lump.r);

			color = mix(color, soil * vec3(0.8, 0.66, 0.5) * (0.7 + 0.55 * clod), torn * 0.94);
			normal = normalize(normal - vec3(lump.g - 0.5, 0.0, lump.r - 0.5) * (0.7 * torn));
			rough = mix(rough, 0.9, torn);
		}

		if (slide_only > 0.0) {
			float line = textureLod(noise_tex, vec2(along * 0.12, (world.x + world.z) * 2.6), 0.0).b;
			float scratch = floor_k * smoothstep(0.06, 0.25, abs(line - 0.5));

			color = mix(color, color * AS_SET(floor_tint), scratch);
			rough = mix(rough, 0.55, scratch);
		}

		if (floor_gloss > 0.0) {
			float wet = max(floor_k * (1.0 - churn * 0.5), ridge_k * step(0.001, water_depth_m) * 0.6);
			rough = mix(rough, 1.0 - floor_gloss, wet);
		}

		if (water_depth_m > 0.0) {
			pool = smoothstep(0.0, 0.006, -height - water_depth_m);

			color = mix(color, color * vec3(0.5, 0.45, 0.4), pool);
			rough = mix(rough, 0.03, pool);

			vec2 ripple = (texture(noise_tex, world.xz / 0.9).rg - 0.5) * 0.12;
			normal = normalize(mix(normal, vec3(ripple.x, 1.0, ripple.y), pool));
		}

		float level = length(sun_direction.xz);
		if (height < -0.004 && sun_direction.y > 0.05 && level > 0.01) {
			vec2 toward = sun_direction.xz / level;
			float climb_rate = sun_direction.y / level;

			for (int i = 1; i <= SHADOW_STEPS; i++) {
				float d = SHADOW_STEP_M * float(i);
				float there = textureLod(heights, field(uv + toward * (d / TILE_M)), 0.0).r;
				shadow = max(shadow, clamp((there - height - d * climb_rate) / 0.01, 0.0, 1.0));
			}
		}

		color *= mix(vec3(1.0), AS_SET(shadow_tint), shadow * (1.0 - pool));
	}

	if (draped && !use_normal) normal = normalize(normal + ground_normal - up);

	normal = normalize(vec3(normal.x, max(normal.y, 0.2), normal.z));

	ALBEDO = clamp(color, 0.0, 1.0);
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	METALLIC = 0.0;

	AO = occlusion * (1.0 - 0.7 * hollow * (1.0 - pool));
	AO_LIGHT_AFFECT = 0.5;

	EMISSION = ALBEDO * AS_SET(scatter) * floor_k;

	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		ROUGHNESS = max(ROUGHNESS, SMOOTHEST);
		AO_LIGHT_AFFECT = 0.0;
		EMISSION = to_linear(EMISSION);
	}
}
