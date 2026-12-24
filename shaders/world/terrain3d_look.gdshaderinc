#define COLOR_MAP_DEF vec4(1.0, 1.0, 1.0, 0.5)
#define DIV_255 0.003921568627450
#define TAU_16TH -0.392699081698724

#define DECODE_BLEND(control) float(control >>14u & 0xFFu) * DIV_255
#define DECODE_BASE(control) int(control >>27u & 0x1Fu)
#define DECODE_OVER(control) int(control >>22u & 0x1Fu)
#define DECODE_ANGLE(control) float(control >>10u & 0xFu) * TAU_16TH
#define DECODE_SCALE(control) (0.9 - float(((control >>7u & 0x7u) + 3u) % 8u + 1u) * 0.1)
#define DECODE_HOLE(control) bool(control >>2u & 0x1u)

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    #define fma(a, b, c) ((a) * (b) + (c))
    #define dFdxCoarse(a) dFdx(a)
    #define dFdyCoarse(a) dFdy(a)
#endif

group_uniforms private;
uniform vec3 _target_pos = vec3(0.f);
uniform float _mesh_size = 48.f;
uniform float _subdiv = 1.f;

uniform uint _background_mode = 1u;
uniform uint _mouse_layer = 0x80000000u;

uniform float _vertex_spacing = 1.0;
uniform float _vertex_density = 1.0;

uniform float _region_size = 1024.0;
uniform float _region_texel_size = 0.0009765625;
uniform int _region_map_size = 32;

uniform ivec4 _region_map[256];
uniform vec2 _region_locations[64];
#define MAX_REGIONS 1024

uniform float _texture_normal_depth_array[32];
uniform float _texture_ao_strength_array[32];
uniform float _texture_ao_affect_array[32];

uniform float _texture_roughness_mod_array[32];
uniform float _texture_uv_scale_array[32];
uniform vec2 _texture_detile_array[32];
uniform vec4 _texture_color_array[32];

uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
#define FILTER_METHOD filter_linear_mipmap_anisotropic

uniform highp sampler2DArray _color_maps : source_color, FILTER_METHOD, repeat_disable;
uniform highp sampler2DArray _texture_array_albedo : source_color, FILTER_METHOD, repeat_enable;
uniform highp sampler2DArray _texture_array_normal : hint_normal, FILTER_METHOD, repeat_enable;

uniform vec3 _light_direction = vec3(0., 0., 0);
group_uniforms;

group_uniforms general_uniforms;
uniform float distant_normal_scale : hint_range(1.0, 10.0, 0.1) = 2.0;
uniform float blend_sharpness : hint_range(0, 1) = 0.5;
uniform float cliff_projection : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

group_uniforms macro_variation;
uniform vec3 macro_variation1 : source_color = vec3(1.);
uniform vec3 macro_variation2 : source_color = vec3(1.);
uniform float macro_variation_slope : hint_range(0., 1.)  = 0.333;

uniform highp sampler2D noise_texture : source_color, FILTER_METHOD, repeat_enable;

uniform float noise1_scale : hint_range(0.001, 1.) = 0.04;
uniform vec2 noise1_offset = vec2(0.5);
uniform float noise2_scale : hint_range(0.001, 1.) = 0.076;
group_uniforms;

struct material {
	vec4 albedo_height;
	vec4 normal_rough;
	float normal_map_depth;
	float ao;
	float ao_affect;
	float total_weight;
};

varying vec3 v_vertex;
varying float v_vertex_xz_dist;
varying vec3 v_camera_pos;

ivec3 get_index_coord(const vec2 uv) {
	vec2 r_uv = round(uv);
	ivec2 pos = ivec2(floor(r_uv * _region_texel_size)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int cell = pos.y * _region_map_size + pos.x;
	int map_val = _region_map[(cell >> 2) & 255][cell & 3];
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return ivec3(ivec2(mod(r_uv, _region_size)), layer_index);
}

vec3 get_index_uv(const vec2 uv2) {
	ivec2 pos = ivec2(floor(uv2)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int cell = pos.y * _region_map_size + pos.x;
	int map_val = _region_map[(cell >> 2) & 255][cell & 3];
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return vec3(uv2 - _region_locations[layer_index], float(layer_index));
}

bool is_none_bg(const vec2 uv) {
	ivec4 regions = ivec4(
		get_index_coord(uv - vec2(0.5, 0.0)).z,
		get_index_coord(uv - vec2(0.0, 0.5)).z,
		get_index_coord(uv + vec2(1.0, 0.0)).z,
		get_index_coord(uv + vec2(0.0, 1.0)).z);
	return any(equal(regions, ivec4(-1)));
}

float random(in vec2 xy) {
	return fract(sin(dot(xy, vec2(12.9898, 78.233))) * 43758.5453);
}

vec2 rotate_vec2(const vec2 v, const vec2 cs) {
	return vec2(fma(cs.x, v.x,  cs.y * v.y), fma(cs.x, v.y, -cs.y * v.x));
}

vec3 projection_weights(vec3 height_normal, vec3 base_ddx, vec3 base_ddy) {
	if (cliff_projection <= 0.0) return vec3(1.0, 0.0, 0.0);

	vec3 mesh_normal = normalize(cross(base_ddx, base_ddy) + vec3(1e-12));
	if (dot(mesh_normal, v_camera_pos - v_vertex) < 0.0) mesh_normal = -mesh_normal;
	vec3 normal = mesh_normal.y < height_normal.y ? mesh_normal : height_normal;

	float steep = (1.0 - smoothstep(0.62, 0.84, normal.y)) * cliff_projection;
	float x2 = normal.x * normal.x;
	float z2 = normal.z * normal.z;
	float along_x = smoothstep(0.3, 0.7, x2 / max(x2 + z2, 1e-5));

	return vec3(1.0 - steep, steep * along_x, steep * (1.0 - along_x));
}

void accumulate_material(vec3 base_ddx, vec3 base_ddy, const mat3 TNB, const float weight, const ivec3 index,
			const uint control, const vec2 texture_weight, const ivec2 texture_id, const vec3 proj_w,
			inout material mat) {

	vec3 i_vertex = v_vertex;

	float control_scale = DECODE_SCALE(control);
	base_ddx *= control_scale;
	base_ddy *= control_scale;
	i_vertex *= control_scale;

	vec2 i_pos_flat = fma(_region_locations[index.z], vec2(_region_size), vec2(index.xy));
	i_pos_flat *= _vertex_spacing * control_scale;

	float c_angle = DECODE_ANGLE(control);
	vec2 c_cs_angle = vec2(cos(c_angle), sin(c_angle));

	#define FAST_WORLD_NORMAL(n) fma(TNB[0], vec3(n.x), fma(TNB[2], vec3(n.z), TNB[1] * vec3(n.y)))

	float blend = DECODE_BLEND(control);
	float sharpness = fma(60., blend_sharpness, 4.);

	for (int proj = 0; proj < 3; proj++) {
		float proj_weight = proj_w[proj];
		if (proj_weight <= 0.0) continue;

		vec2 i_uv = i_vertex.xz;
		vec4 i_dd = vec4(base_ddx.xz, base_ddy.xz);
		vec2 i_pos = i_pos_flat;
		vec2 proj_cs_angle = c_cs_angle;
		float detile_on = 1.0;
		mat2 p_align = mat2(1.);

		if (proj == 0) {
			i_uv = rotate_vec2(i_uv, c_cs_angle);
			i_pos = rotate_vec2(i_pos, c_cs_angle);
		} else {
			vec3 u_dir = proj == 1 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			vec3 v_dir = vec3(0.0, 1.0, 0.0);
			i_uv = proj == 1 ? i_vertex.zy : i_vertex.xy;
			i_dd = proj == 1 ? vec4(base_ddx.zy, base_ddy.zy) : vec4(base_ddx.xy, base_ddy.xy);
			i_pos = vec2(0.0);
			proj_cs_angle = vec2(1.0, 0.0);
			detile_on = 0.0;
			p_align = mat2(vec2(dot(u_dir, TNB[0]), dot(-v_dir, TNB[0])), vec2(dot(u_dir, TNB[2]), dot(-v_dir, TNB[2])));
		}

		float world_normal = 1.;

		if (blend < 1.0
				) {
			int id = texture_id[0];
			float id_w = texture_weight[0];
			float id_scale = _texture_uv_scale_array[id];
			vec4 id_dd = i_dd * id_scale;

			vec2 uv_center = floor(fma(i_pos, vec2(id_scale), vec2(0.5)));
			vec2 id_detile = fma(random(uv_center), 2.0, -1.0) * _texture_detile_array[id] * TAU * detile_on;
			vec2 id_cs_angle = vec2(cos(id_detile.x), sin(id_detile.x));
			vec2 id_uv = rotate_vec2(fma(i_uv, vec2(id_scale), -uv_center), id_cs_angle) + uv_center + id_detile.y - 0.5;
			id_cs_angle = vec2(
				fma(id_cs_angle.x, proj_cs_angle.x, -id_cs_angle.y * proj_cs_angle.y),
				fma(id_cs_angle.y, proj_cs_angle.x, id_cs_angle.x * proj_cs_angle.y));
			id_dd.xy = rotate_vec2(id_dd.xy, id_cs_angle);
			id_dd.zw = rotate_vec2(id_dd.zw, id_cs_angle);

			vec4 alb = textureGrad(_texture_array_albedo, vec3(id_uv, float(id)), id_dd.xy, id_dd.zw);
			vec4 nrm = textureGrad(_texture_array_normal, vec3(id_uv, float(id)), id_dd.xy, id_dd.zw);
			alb.rgb *= _texture_color_array[id].rgb;
			nrm.a = clamp(nrm.a + _texture_roughness_mod_array[id], 0., 1.);
			nrm.xyz = fma(nrm.xzy, vec3(2.0), vec3(-1.0));
			float ao = length(nrm.xyz) * 2.0 - 1.0;
			ao = mix(ao * ao * _texture_ao_strength_array[id] + 1.0 - _texture_ao_strength_array[id], 1.0, alb.a * alb.a);
			nrm.xyz = normalize(nrm.xyz);
			nrm.xz = rotate_vec2(nrm.xz, id_cs_angle) * p_align;

			world_normal = FAST_WORLD_NORMAL(nrm).y;

			float id_weight = exp2(sharpness * log2(weight + id_w + alb.a)) * weight * proj_weight;
			mat.albedo_height = fma(alb, vec4(id_weight), mat.albedo_height);
			mat.normal_rough = fma(nrm, vec4(id_weight), mat.normal_rough);
			mat.normal_map_depth = fma(_texture_normal_depth_array[id], id_weight, mat.normal_map_depth);
			mat.ao = fma(ao, id_weight, mat.ao);
			mat.ao_affect = fma(_texture_ao_affect_array[id], id_weight, mat.ao_affect);
			mat.total_weight += id_weight;
		}

		if (blend > 0.0 && texture_id[1] != texture_id[0]
			) {
			int id = texture_id[1];
			float id_w = texture_weight[1];
			float id_scale = _texture_uv_scale_array[id];
			vec4 id_dd = i_dd * id_scale;

			vec2 uv_center = floor(fma(i_pos, vec2(id_scale), vec2(0.5)));
			vec2 id_detile = fma(random(uv_center), 2.0, -1.0) * _texture_detile_array[id] * TAU * detile_on;
			vec2 id_cs_angle = vec2(cos(id_detile.x), sin(id_detile.x));
			vec2 id_uv = rotate_vec2(fma(i_uv, vec2(id_scale), -uv_center), id_cs_angle) + uv_center + id_detile.y - 0.5;
			id_cs_angle = vec2(
				fma(id_cs_angle.x, proj_cs_angle.x, -id_cs_angle.y * proj_cs_angle.y),
				fma(id_cs_angle.y, proj_cs_angle.x, id_cs_angle.x * proj_cs_angle.y));
			id_dd.xy = rotate_vec2(id_dd.xy, id_cs_angle);
			id_dd.zw = rotate_vec2(id_dd.zw, id_cs_angle);

			vec4 alb = textureGrad(_texture_array_albedo, vec3(id_uv, float(id)), id_dd.xy, id_dd.zw);
			vec4 nrm = textureGrad(_texture_array_normal, vec3(id_uv, float(id)), id_dd.xy, id_dd.zw);
			alb.rgb *= _texture_color_array[id].rgb;
			nrm.a = clamp(nrm.a + _texture_roughness_mod_array[id], 0., 1.);
			nrm.xyz = fma(nrm.xzy, vec3(2.0), vec3(-1.0));
			float ao = length(nrm.xyz) * 2.0 - 1.0;
			ao = mix(ao * ao * _texture_ao_strength_array[id] + 1.0 - _texture_ao_strength_array[id], 1.0, alb.a * alb.a);
			nrm.xyz = normalize(nrm.xyz);
			nrm.xz = rotate_vec2(nrm.xz, id_cs_angle) * p_align;

			float id_weight = exp2(sharpness * log2(weight + id_w + alb.a * clamp(world_normal, 0., 1.))) * weight * proj_weight;
			mat.albedo_height = fma(alb, vec4(id_weight), mat.albedo_height);
			mat.normal_rough = fma(nrm, vec4(id_weight), mat.normal_rough);
			mat.normal_map_depth = fma(_texture_normal_depth_array[id], id_weight, mat.normal_map_depth);
			mat.ao = fma(ao, id_weight, mat.ao);
			mat.ao_affect = fma(_texture_ao_affect_array[id], id_weight, mat.ao_affect);
			mat.total_weight += id_weight;
		}
	}
}

struct TerrainLook {
	vec3 albedo;
	float roughness;
	float specular;
	vec3 normal_map;
	float normal_map_depth;
	float ao;
	float ao_affect;
	vec3 normal;
	vec3 tangent;
	vec3 binormal;
};

float cliff_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	return mix(
		mix(random(cell), random(cell + vec2(1.0, 0.0)), f.x),
		mix(random(cell + vec2(0.0, 1.0)), random(cell + vec2(1.0, 1.0)), f.x),
		f.y);
}

vec3 cliff_tint(vec3 pos, vec3 normal) {
	float amount = (1.0 - smoothstep(0.62, 0.84, normal.y)) * cliff_projection;
	if (amount <= 0.0) return vec3(1.0);

	float along = pos.x + pos.z;
	float layers = cliff_noise(vec2(along * 0.06, pos.y * 0.28));
	float fine = cliff_noise(vec2(along * 0.22, pos.y * 0.9)) * (1.0 - smoothstep(60.0, 200.0, v_vertex_xz_dist));
	float shade = 1.0 + (layers - 0.5) * 0.5 + (fine - 0.5) * 0.18;
	float warm = smoothstep(0.6, 0.8, layers);
	vec3 tint = vec3(shade) * mix(vec3(1.0), vec3(1.06, 0.88, 0.78), warm * 0.55);

	return mix(vec3(1.0), tint, amount);
}

TerrainLook terrain_look(vec2 uv, vec2 uv2, vec3 base_ddx, vec3 base_ddy) {

	vec3 region_uv = get_index_uv(uv2);
	const vec3 offsets = vec3(0, 1, 2);
	vec2 index_id = floor(uv);
	vec2 weight = min(fract(uv), 1.0 - 1e-7);
	vec2 invert = 1.0 - weight;
	vec4 weights = vec4(
		invert.x * weight.y,
		weight.x * weight.y,
		weight.x * invert.y,
		invert.x * invert.y
	);

	ivec3 index[4];
	index[3] = get_index_coord(index_id + offsets.xx);
	bool idx_fast = index[3].z >= 0 && max(index[3].x, index[3].y) < int(_region_size) - 2;
	if (idx_fast) {
		index[0] = index[3] + ivec3(0, 1, 0);
		index[1] = index[3] + ivec3(1, 1, 0);
		index[2] = index[3] + ivec3(1, 0, 0);
	} else {
		index[0] = get_index_coord(index_id + offsets.xy);
		index[1] = get_index_coord(index_id + offsets.yy);
		index[2] = get_index_coord(index_id + offsets.yx);
	}

	float region_mip = log2(max(length(base_ddx.xz), length(base_ddy.xz)) * _vertex_density);
	bool bilerp = region_mip < 4.0 && any(greaterThan(ivec4(index[0].z, index[1].z, index[2].z, index[3].z), ivec4(-1)));

	vec3 index_normal[4];
	float h[4];

	h[3] = texelFetch(_height_maps, index[3], 0).r;
	h[2] = texelFetch(_height_maps, index[2], 0).r;
	h[0] = texelFetch(_height_maps, index[0], 0).r;
	index_normal[3] = normalize(vec3(h[3] - h[2], _vertex_spacing, h[3] - h[0]));

	vec3 w_normal = index_normal[3];

	vec4 color_map = region_uv.z > -1.0 ? textureLod(_color_maps, region_uv, region_mip) : COLOR_MAP_DEF;

	if (bilerp) {
		vec4 col_map[4];
		col_map[3] = index[3].z > -1 ? texelFetch(_color_maps, index[3], 0) : COLOR_MAP_DEF;
		col_map[0] = index[0].z > -1 ? texelFetch(_color_maps, index[0], 0) : COLOR_MAP_DEF;
		col_map[1] = index[1].z > -1 ? texelFetch(_color_maps, index[1], 0) : COLOR_MAP_DEF;
		col_map[2] = index[2].z > -1 ? texelFetch(_color_maps, index[2], 0) : COLOR_MAP_DEF;

		color_map =
			col_map[0] * weights[0] +
			col_map[1] * weights[1] +
			col_map[2] * weights[2] +
			col_map[3] * weights[3] ;

		h[1] = texelFetch(_height_maps, index[1], 0).r;

		ivec3 i4, i5, i6, i7;
		if (idx_fast) {
			i4 = index[3] + ivec3(1, 2, 0);
			i5 = index[3] + ivec3(2, 1, 0);
			i6 = index[3] + ivec3(2, 0, 0);
			i7 = index[3] + ivec3(0, 2, 0);
		} else {
			i4 = get_index_coord(index_id + offsets.yz);
			i5 = get_index_coord(index_id + offsets.zy);
			i6 = get_index_coord(index_id + offsets.zx);
			i7 = get_index_coord(index_id + offsets.xz);
		}

		float h_4 = texelFetch(_height_maps, i4, 0).r;
		float h_5 = texelFetch(_height_maps, i5, 0).r;
		float h_6 = texelFetch(_height_maps, i6, 0).r;
		float h_7 = texelFetch(_height_maps, i7, 0).r;

		index_normal[0] = normalize(vec3(h[0] - h[1], _vertex_spacing, h[0] - h_7));
		index_normal[1] = normalize(vec3(h[1] - h_5, _vertex_spacing, h[1] - h_4));
		index_normal[2] = normalize(vec3(h[2] - h_6, _vertex_spacing, h[2] - h[1]));

		w_normal =
			index_normal[0] * weights[0] +
			index_normal[1] * weights[1] +
			index_normal[2] * weights[2] +
			index_normal[3] * weights[3] ;
	}

	vec3 w_tangent = normalize(cross(w_normal, vec3(0.0, 0.0, 1.0)));
	vec3 w_binormal = normalize(cross(w_normal, w_tangent));
	mat3 TNB = mat3(w_tangent, w_normal, w_binormal);

	TerrainLook look;
	look.normal = w_normal;
	look.tangent = w_tangent;
	look.binormal = w_binormal;

	uvec4 control = uvec4(floatBitsToUint(texelFetch(_control_maps, index[3], 0).r));
	if (bilerp) {
		control = uvec4(
		floatBitsToUint(texelFetch(_control_maps, index[0], 0).r),
		floatBitsToUint(texelFetch(_control_maps, index[1], 0).r),
		floatBitsToUint(texelFetch(_control_maps, index[2], 0).r),
		control[3]);
	}

	ivec4 t_id[2] = {ivec4(control >> uvec4(27u) & uvec4(0x1Fu)),
		ivec4(control >> uvec4(22u) & uvec4(0x1Fu))};
	ivec2 texture_ids[4] = ivec2[4](
		ivec2(t_id[0].x, t_id[1].x),
		ivec2(t_id[0].y, t_id[1].y),
		ivec2(t_id[0].z, t_id[1].z),
		ivec2(t_id[0].w, t_id[1].w));

	vec4 weights_id_1 = vec4(control >> uvec4(14u) & uvec4(0xFFu)) * DIV_255;
	vec4 weights_id_0 = 1.0 - weights_id_1;
	vec2 t_weights[4] = vec2[4](
				vec2(weights_id_0[0], weights_id_1[0]),
				vec2(weights_id_0[1], weights_id_1[1]),
				vec2(weights_id_0[2], weights_id_1[2]),
				vec2(weights_id_0[3], weights_id_1[3]));
	if (bilerp) {
		t_weights = {vec2(0), vec2(0), vec2(0), vec2(0)};
		weights_id_0 *= weights;
		weights_id_1 *= weights;
		for (int i = 0; i < 4; i++) {
			vec2 w_0 = vec2(weights_id_0[i]);
			vec2 w_1 = vec2(weights_id_1[i]);
			ivec2 id_0 = texture_ids[i].xx;
			ivec2 id_1 = texture_ids[i].yy;
			t_weights[0] += fma(w_0, vec2(equal(texture_ids[0], id_0)), w_1 * vec2(equal(texture_ids[0], id_1)));
			t_weights[1] += fma(w_0, vec2(equal(texture_ids[1], id_0)), w_1 * vec2(equal(texture_ids[1], id_1)));
			t_weights[2] += fma(w_0, vec2(equal(texture_ids[2], id_0)), w_1 * vec2(equal(texture_ids[2], id_1)));
			t_weights[3] += fma(w_0, vec2(equal(texture_ids[3], id_0)), w_1 * vec2(equal(texture_ids[3], id_1)));
		}
	}

	material mat = material(vec4(0.0), vec4(0.0), 0., 0., 0., 0.);
	vec3 proj_w = projection_weights(w_normal, base_ddx, base_ddy);

	accumulate_material(base_ddx, base_ddy, TNB, weights[3], index[3], control[3], t_weights[3],
		texture_ids[3], proj_w, mat);

	if (bilerp) {
		accumulate_material(base_ddx, base_ddy, TNB, weights[2], index[2], control[2], t_weights[2],
			texture_ids[2], proj_w, mat);
		accumulate_material(base_ddx, base_ddy, TNB, weights[1], index[1], control[1], t_weights[1],
			texture_ids[1], proj_w, mat);
		accumulate_material(base_ddx, base_ddy, TNB, weights[0], index[0], control[0], t_weights[0],
			texture_ids[0], proj_w, mat);
	}

	float weight_inv = 1.0 / max(mat.total_weight, 1e-8);
	mat.albedo_height *= weight_inv;
	mat.normal_rough *= weight_inv;
	mat.normal_map_depth *= weight_inv;
	mat.ao *= weight_inv;
	mat.ao_affect *= weight_inv;

	vec3 normal_map = fma(normalize(mat.normal_rough.xzy), vec3(0.5), vec3(0.5));
	float distant_normal_amplifier = clamp(max(length(base_ddx.xz), length(base_ddy.xz)), 1., distant_normal_scale);
	mat.normal_map_depth *= distant_normal_amplifier;

	{
		float noise1 = texture(noise_texture, fma(uv, vec2(noise1_scale * .1), noise1_offset)).r;
		float noise2 = texture(noise_texture, uv * noise2_scale * .1).r;
		vec3 macrov = mix(macro_variation1, vec3(1.), noise1);
		macrov *= mix(macro_variation2, vec3(1.), noise2);
		mat.albedo_height.rgb *= mix(vec3(1.0), macrov, clamp(w_normal.y + macro_variation_slope, 0., 1.));
	}

	float wetness = fma(color_map.a, -2., 1.);
	float roughness = mix(1.0, clamp(mat.normal_rough.a - wetness, 0., 1.), clamp(wetness * 10.0, 0., 1.));

	float terrain_facing_light = clamp(dot(w_normal, normalize(_light_direction)), 0.0, 1.0);
	float specular = 1. - mat.normal_rough.a;
	specular *= mix(0.0, 1.0, terrain_facing_light);
	specular = clamp(specular + wetness, 0., 1.);

	look.albedo = mat.albedo_height.rgb * color_map.rgb * cliff_tint(v_vertex, w_normal);
	look.roughness = roughness;
	look.specular = specular;
	look.normal_map = normal_map;
	look.normal_map_depth = mat.normal_map_depth;
	look.ao = clamp(mat.ao, 0., 1.);
	look.ao_affect = mat.ao_affect;

	return look;
}
