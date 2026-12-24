shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_lambert, specular_disabled;

#define DIV_255 0.003921568627450

uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap, repeat_disable;

uniform highp sampler2DArray _texture_array_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 _texture_color_array[32];
uniform float _texture_uv_scale_array[32];

uniform ivec4 _region_map[256];
uniform int _region_map_size = 32;
uniform float _region_size = 1024.0;

uniform float _region_texel_size = 0.0009765625;
uniform float _vertex_spacing = 1.0;

uniform vec3 macro_variation1 : source_color = vec3(1.0);
uniform vec3 macro_variation2 : source_color = vec3(1.0);
uniform highp sampler2D noise_texture : source_color, filter_linear_mipmap, repeat_enable;

uniform float density[32];

uniform float spacing_m = 0.32;
uniform float height_m = 0.16;
uniform float blade_m = 0.014;

uniform float near_m = 18.0;
uniform float reach_m = 44.0;

uniform float far_blades = 4.0;
uniform float far_share = 0.34;

uniform vec3 root_tint = vec3(0.7, 0.74, 0.66);
uniform vec3 tip_tint = vec3(1.45, 1.5, 1.2);
uniform vec3 dry_tint = vec3(1.5, 1.28, 0.72);
uniform float dry_share = 0.3;

uniform bool roads = false;
uniform sampler2D road_mask : filter_linear, repeat_disable;
uniform vec4 road_rect = vec4(0.0, 0.0, 1.0, 1.0);

uniform bool water = false;
uniform highp sampler2D water_levels : filter_nearest, repeat_disable;
uniform vec4 water_rect = vec4(0.0, 0.0, 1.0, 1.0);

uniform float reeds_m = 0.0;
uniform float wade_m = 0.1;
uniform vec3 reed_color : source_color = vec3(0.3, 0.34, 0.16);

uniform bool ruts = false;
uniform highp sampler2DArray rut_heights : filter_linear, repeat_disable;
uniform highp sampler2DArray rut_slots : filter_nearest, repeat_disable;

uniform vec4 cars[8];
uniform int car_count = 0;
uniform float car_height[8];

const float RUT_TILE_M = 1.6;
const float RUT_SAMPLES = 49.0;
const ivec2 RUT_CELLS = ivec2(1280);
const int RUT_SLICE = 32;

varying vec3 v_color;
varying float v_up;

ivec3 index_of(vec2 uv) {
	vec2 r_uv = round(uv);
	ivec2 pos = ivec2(floor(r_uv * _region_texel_size)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int cell = pos.y * _region_map_size + pos.x;
	int map_val = _region_map[(cell >> 2) & 255][cell & 3];
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0);
	int layer_index = is_region * raw_index - (1 - is_region);
	return ivec3(ivec2(mod(r_uv, _region_size)), layer_index);
}

float height_at(vec2 vertex) {
	return texelFetch(_height_maps, index_of(vertex), 0).r;
}

float share_at(vec2 vertex) {
	ivec3 index = index_of(vertex);
	if (index.z < 0) return 0.0;

	uint control = floatBitsToUint(texelFetch(_control_maps, index, 0).r);
	float blend = float(control >> 14u & 0xFFu) * DIV_255;

	return mix(step(0.001, density[control >> 27u & 0x1Fu]), step(0.001, density[control >> 22u & 0x1Fu]), blend);
}

float grassy_share(vec2 uv) {
	vec2 cell = floor(uv);
	vec2 f = uv - cell;
	float near = mix(share_at(cell), share_at(cell + vec2(1.0, 0.0)), f.x);
	float far = mix(share_at(cell + vec2(0.0, 1.0)), share_at(cell + vec2(1.0, 1.0)), f.x);

	return mix(near, far, f.y);
}

vec4 random4(vec2 p) {
	vec4 q = fract(p.xyxy * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

vec4 rut_in(vec2 uv, float slot) {
	return textureLod(rut_heights, vec3((clamp(uv, 0.0, 1.0) * (RUT_SAMPLES - 1.0) + 0.5) / RUT_SAMPLES, slot), 0.0);
}

float pressed_at(vec2 at, out float lift) {
	lift = 0.0;
	ivec2 pixel = ivec2(floor(at / RUT_TILE_M)) + RUT_CELLS / 2;
	if (uint(pixel.x | pixel.y) >= uint(RUT_CELLS.x)) return 0.0;

	vec2 code = texelFetch(rut_slots, ivec3(pixel.x, pixel.y % RUT_SLICE, pixel.y / RUT_SLICE), 0).rg;
	float slot = round(code.r * 255.0 + code.g * 255.0 * 256.0) - 1.0;
	if (slot < 0.0) return 0.0;

	vec2 uv = at / RUT_TILE_M - vec2(pixel - RUT_CELLS / 2);
	vec4 here = rut_in(uv, slot);
	vec4 one = rut_in(uv + vec2(0.1, 0.03), slot);
	vec4 two = rut_in(uv - vec2(0.1, 0.03), slot);
	vec4 three = rut_in(uv + vec2(-0.03, 0.1), slot);
	vec4 four = rut_in(uv - vec2(-0.03, 0.1), slot);
	lift = here.r;

	vec4 most = max(here, max(max(one, two), max(three, four)));

	return max(most.g, most.a);
}

void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	vec4 one = random4(anchor.xz);
	vec4 two = random4(anchor.xz + 71.7);

	vec2 root = anchor.xz + (one.xy - 0.5) * spacing_m;
	float away = distance(root, INV_VIEW_MATRIX[3].xz);
	float rank = INSTANCE_CUSTOM.x;

	float grow = 1.0 - smoothstep(reach_m * 0.65, reach_m, away + (one.z - 0.5) * 8.0);
	if (rank >= far_share || COLOR.g * 255.0 >= far_blades) {
		grow *= 1.0 - smoothstep(near_m - 5.0, near_m - 0.5, away + (one.w - 0.5));
	}

	ivec3 index = ivec3(0);
	int id = 0;
	uint control = 0u;

	if (grow > 0.0) {
		vec2 uv = root / _vertex_spacing;
		index = index_of(uv + two.xy - 0.5);

		if (index.z < 0) {
			grow = 0.0;
		} else {
			control = floatBitsToUint(texelFetch(_control_maps, index, 0).r);
			float blend = float(control >> 14u & 0xFFu) * DIV_255;
			id = two.z < blend ? int(control >> 22u & 0x1Fu) : int(control >> 27u & 0x1Fu);

			float amount = density[id];
			if (two.w >= amount || bool(control >> 2u & 0x1u) || grassy_share(uv) < 0.75) grow = 0.0;
		}
	}

	if (grow > 0.0 && roads) {
		if (textureLod(road_mask, (root - road_rect.xy) / road_rect.zw, 0.0).r > 0.05) grow = 0.0;
	}

	float ground = 0.0;
	vec3 up = vec3(0.0, 1.0, 0.0);
	float tall = height_m;

	if (grow > 0.0) {
		vec2 uv = root / _vertex_spacing;
		vec2 cell = floor(uv);
		vec2 f = uv - cell;
		float h10 = height_at(cell + vec2(1.0, 0.0));
		float h01 = height_at(cell + vec2(0.0, 1.0));
		float corner;
		vec2 slope;

		if (f.x + f.y <= 1.0) {
			corner = height_at(cell);
			slope = vec2(h10 - corner, h01 - corner);
			ground = corner + slope.x * f.x + slope.y * f.y;
		} else {
			corner = height_at(cell + vec2(1.0));
			slope = vec2(corner - h01, corner - h10);
			ground = corner - slope.x * (1.0 - f.x) - slope.y * (1.0 - f.y);
		}

		up = normalize(vec3(-slope.x, _vertex_spacing, -slope.y));
		if (up.y < 0.82) grow = 0.0;

		if (water) {
			float level = textureLod(water_levels, (root - water_rect.xy) / water_rect.zw, 0.0).r;
			float depth = level - ground;

			if (depth > wade_m) {
				grow = 0.0;
			} else if (reeds_m > 0.0 && depth > -0.3 && two.w < 0.45) {
				tall = reeds_m;
			}
		}
	}

	if (grow > 0.0 && ruts) {
		float lift;
		float pressed = pressed_at(root, lift);

		grow *= 1.0 - smoothstep(0.02, 0.12, pressed);
		ground += lift;
	}

	if (grow > 0.0) {
		for (int i = 0; i < car_count; i++) {
			vec2 off = root - cars[i].xy;
			float along = abs(dot(off, cars[i].zw));
			float side = abs(dot(off, vec2(-cars[i].w, cars[i].z)));
			if (along < 2.6 && side < 1.2 && abs(car_height[i] - ground) < 2.0) {
				grow *= mix(0.12, 1.0, max(smoothstep(2.2, 2.6, along), smoothstep(0.95, 1.2, side)));
			}
		}
	}

	if (grow > 0.0) {
		vec2 spot = vec2(index.xy);
		vec2 uv = root / _vertex_spacing;

		vec3 color = textureLod(_texture_array_albedo, vec3(uv * _texture_uv_scale_array[id], float(id)), 9.0).rgb;
		color *= _texture_color_array[id].rgb * texelFetch(_color_maps, index, 0).rgb;

		float patch = textureLod(noise_texture, root * 0.031, 0.0).r;
		color *= mix(macro_variation1, vec3(1.0), patch) * mix(macro_variation2, vec3(1.0), 1.0 - patch);
		float dry = smoothstep(0.45, 0.75, patch + (two.x - 0.5) * 0.35) * dry_share * 2.0;
		float light = dot(color, vec3(0.2126, 0.7152, 0.0722));
		vec3 straw = OUTPUT_IS_SRGB ? pow(dry_tint, vec3(0.4545)) : dry_tint;
		color = mix(color, light * straw, clamp(dry, 0.0, 1.0));
		if (tall > height_m) color = mix(color, reed_color, 0.75);

		float h = UV.y;
		float tallness = tall * grow * (0.65 + 0.7 * one.z * one.z + 0.15 * two.y);
		float widen = 1.0 + 1.8 * smoothstep(7.0, reach_m, away);

		float turn = one.w * TAU;
		mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));

		vec2 face = spin * NORMAL.xz;
		vec2 offset = spin * (VERTEX.xz + UV2 * tallness);
		offset += vec2(-face.y, face.x) * UV.x * blade_m * widen * sqrt(max(grow, 0.0));

		float sway = sin(TIME * 1.7 + dot(root, vec2(0.45, 0.31)) + two.z * 2.0)
				+ sin(TIME * 2.9 + dot(root, vec2(-0.21, 0.63))) * 0.45;
		offset += vec2(0.8, 0.6) * sway * h * h * tallness * 0.12;

		vec3 world = vec3(root.x + offset.x, ground - 0.015 + VERTEX.y * tallness, root.y + offset.y);

		v_color = color * (0.88 + 0.24 * two.y);
		v_up = h;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(up + vec3(face.x, 0.0, face.y) * 0.22), 0.0)).xyz);
		VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	} else {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;

	vec3 shade = mix(root_tint, tip_tint, v_up);
	ALBEDO = v_color * (OUTPUT_IS_SRGB ? pow(shade, vec3(0.4545)) : shade);
	ROUGHNESS = 1.0;
}
