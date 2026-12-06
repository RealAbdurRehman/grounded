// Based on the Terrain3D particle grass example (MIT, Cory Petkovsek, Roope Palmroos, and Contributors).

shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, blend_mix, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common/display.gdshaderinc"

uniform vec2 wind_direction = vec2(1.0, 1.0);
uniform vec3 root_shade = vec3(0.72, 0.75, 0.64);
uniform vec3 tip_tint = vec3(1.32, 1.42, 0.98);
uniform vec3 green_bias = vec3(0.86, 1.08, 0.72);
uniform float green_share : hint_range(0.0, 1.0) = 0.45;
uniform float variation : hint_range(0.0, 1.0) = 0.22;
uniform vec3 backlight_color = vec3(0.14, 0.16, 0.06);

varying float v_height;
varying vec3 v_color;
varying float v_force;

float hash(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

void vertex() {
	v_height = UV.y;
	float bend = UV.y * UV.y;

	float seed = UV.x * 7.31 + INSTANCE_CUSTOM.r * 3.7 + INSTANCE_CUSTOM.g * 1.3;
	vec3 ground = mix(COLOR.rgb, COLOR.rgb * green_bias, green_share);
	float shade = 1.0 + (hash(seed) - 0.5) * 2.0 * variation;
	vec3 hue = mix(vec3(0.94, 1.04, 0.9), vec3(1.08, 1.0, 0.82), hash(seed + 4.1));
	v_color = ground * hue * shade;

	vec3 w_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float scale = pow(INSTANCE_CUSTOM[3] * INSTANCE_CUSTOM[3], 0.707);
	float force = INSTANCE_CUSTOM[2] * bend * scale;
	force = pow(max(force, 0.0), 0.707);

	float wobble = sin(TIME * 2.0 * (1.0 + INSTANCE_CUSTOM.r + INSTANCE_CUSTOM.g + UV.x)) * 0.25 * (1.0 - INSTANCE_CUSTOM[2]);
	vec2 direction = normalize(wind_direction);
	w_vertex.xz -= (vec2(-direction.y, direction.x) * wobble + direction) * force * 0.35;
	w_vertex.y -= INSTANCE_CUSTOM[2] * force * bend * 0.35;
	v_force = force;

	vec3 w_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	w_normal = normalize(mix(w_normal, vec3(0.0, 1.0, 0.0), 0.55));

	VERTEX = (VIEW_MATRIX * vec4(w_vertex, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * w_normal;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}

	vec3 color = v_color * mix(root_shade, tip_tint, smoothstep(0.0, 1.0, v_height));
	color = clamp(color, vec3(0.0), vec3(1.0));
	ALBEDO = OUTPUT_IS_SRGB ? color : to_linear(color);

	float shine = clamp(max(v_height * 0.6, v_force), 0.0, 1.0);
	ROUGHNESS = 1.0 - shine * 0.45;
	SPECULAR = 0.2 * shine;
	BACKLIGHT = OUTPUT_IS_SRGB ? backlight_color : to_linear(backlight_color);
}
