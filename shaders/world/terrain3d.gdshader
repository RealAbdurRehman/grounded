shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "res://shaders/world/terrain3d_look.gdshaderinc"

uniform sampler2DArray rut_cut : filter_nearest;
uniform int rut_body = 0;

const float RUT_TILE_M = 1.6;
const ivec2 RUT_CELLS = ivec2(1280, 1280);
const int RUT_SLICE = 32;
const float RUT_SINK_M = 0.9;
const float RUT_TUCK_M = 0.04;
const float RUT_SINK_RANGE_M = 23.0;

bool under_rut(vec3 at) {
	ivec2 cell = ivec2(floor(at.xz / RUT_TILE_M)) + RUT_CELLS / 2;
	if (cell.x < 0 || cell.y < 0 || cell.x >= RUT_CELLS.x || cell.y >= RUT_CELLS.y) return false;

	ivec3 texel = ivec3(cell.x, cell.y % RUT_SLICE, cell.y / RUT_SLICE);
	ivec4 bodies = ivec4(texelFetch(rut_cut, texel, 0) * 255.0 + 0.5);

	return any(equal(bodies, ivec4(rut_body)));
}

void vertex() {
	v_camera_pos = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vertex_xz_dist = length(v_vertex.xz - _target_pos.xz);

	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ?
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
			round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
		vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	vec2 start_pos = v_vertex.xz * _vertex_density;
	vec2 end_pos = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;

	UV = v_vertex.xz * _vertex_density;
	UV2 = fma(UV, vec2(_region_texel_size), vec2(0.5 * _region_texel_size));

	ivec3 v_region = get_index_coord(start_pos);
	uint control = floatBitsToUint(texelFetch(_control_maps, v_region, 0)).r;
	bool hole = DECODE_HOLE(control);

	if (!(CAMERA_VISIBLE_LAYERS == _mouse_layer) && (hole || (_background_mode == 0u && is_none_bg(UV)))) {
		v_vertex.x = 0. / 0.;
	} else {
		float h;
		if (scale < _vertex_spacing) {
			h = interpolated_height(UV);
		} else {
			ivec3 coord_a = get_index_coord(start_pos);
			ivec3 coord_b = get_index_coord(end_pos);
			h = mix(texelFetch(_height_maps, coord_a, 0).r, texelFetch(_height_maps, coord_b, 0).r, vertex_lerp);
		}

		v_vertex.y = h;
	}

	if (rut_body > 0 && v_vertex.x == v_vertex.x && under_rut(v_vertex)) {
		bool near = scale <= _vertex_spacing * 1.001 && distance(v_vertex, v_camera_pos) < RUT_SINK_RANGE_M;
		v_vertex.y -= near ? RUT_SINK_M : RUT_TUCK_M;
	}

	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	BINORMAL = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	TANGENT = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	TerrainLook look = terrain_look(uv, UV2, dFdxCoarse(v_vertex), dFdyCoarse(v_vertex));

	NORMAL = mat3(VIEW_MATRIX) * look.normal;
	TANGENT = mat3(VIEW_MATRIX) * look.tangent;
	BINORMAL = mat3(VIEW_MATRIX) * look.binormal;

	ALBEDO = look.albedo;
	ROUGHNESS = look.roughness;
	SPECULAR = look.specular;
	NORMAL_MAP = look.normal_map;
	NORMAL_MAP_DEPTH = look.normal_map_depth;
	AO = look.ao;
	AO_LIGHT_AFFECT = look.ao_affect;
}
