shader_type spatial;
render_mode blend_premul_alpha, depth_draw_always, cull_back, unshaded, skip_vertex_transform, shadows_disabled;

#include "res://shaders/common/display.gdshaderinc"

#include "res://shaders/effects/crash/shard_motion.gdshaderinc"

const int GLASS = 0;

const int CLEAR_LENS = 1;
const int RED_LENS = 2;
const int AMBER_LENS = 3;

uniform vec3 sky_color : source_color = vec3(0.7, 0.8, 0.92);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.88, 0.86);
uniform vec3 ground_color : source_color = vec3(0.27, 0.25, 0.22);

uniform float body_light = 1.0;
uniform float glint_light = 3.5;

varying flat int matter;
varying flat float chance;
varying flat vec3 sun_view;
varying flat vec3 face;

void vertex() {
	vec3 timing = MODEL_MATRIX[1].xyz;
	float age = shard_time - timing.x;

	if (age < 0.0 || age >= timing.z) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		Flight it = flight(MODEL_MATRIX, INSTANCE_CUSTOM, age);

		it.size = seen_size(it.size, -(VIEW_MATRIX * vec4(it.center, 1.0)).z);

		face = NORMAL;
		VERTEX = (VIEW_MATRIX * vec4(placed(it, VERTEX, 2.0), 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(it.pose * (NORMAL / it.stretch), 0.0)).xyz);

		matter = int(INSTANCE_CUSTOM.z + 0.5);
		chance = fract(it.random.x * 7.31 + it.random.y);
		sun_view = normalize((VIEW_MATRIX * vec4(sun_direction, 0.0)).xyz);
	}
}

void fragment() {
	vec3 facing = normalize(NORMAL);
	if (dot(facing, VIEW) < 0.0) facing = -facing;

	float slant = 1.0 - clamp(dot(facing, VIEW), 0.0, 1.0);
	float fresnel = slant * slant * slant;

	vec3 bounced = reflect(-VIEW, facing);
	float height = (INV_VIEW_MATRIX * vec4(bounced, 0.0)).y;

	vec3 around = mix(AS_SET(ground_color), AS_SET(horizon_color), smoothstep(-0.3, 0.05, height));
	around = mix(around, AS_SET(sky_color), smoothstep(0.1, 0.7, height));

	float facet = fract(sin(dot(face, vec3(12.99, 78.23, 37.72)) + chance * 61.0) * 4375.85);
	float lit = abs(dot(facing, sun_view));

	float glint = pow(max(dot(bounced, sun_view), 0.0), 24.0) * glint_light
			* (matter == CLEAR_LENS ? 0.35 : 1.0);
	float sparkle = step(0.74, facet) * smoothstep(0.1, 0.9, lit);

	vec3 tint = mix(vec3(0.16, 0.36, 0.29), vec3(0.62, 0.8, 0.72), chance);
	float solid = 0.26 + 0.34 * facet * facet;

	if (matter == CLEAR_LENS) {
		tint = vec3(0.4, 0.45, 0.5) * (0.7 + 0.5 * chance);
		solid = 0.32 + 0.3 * facet;
		around *= 0.65;
	} else if (matter == RED_LENS) {
		tint = vec3(0.45, 0.012, 0.008) * (0.7 + 0.6 * chance);
		solid = 0.75 + 0.2 * facet;
		around *= vec3(1.0, 0.45, 0.4);
	} else if (matter == AMBER_LENS) {
		tint = vec3(0.8, 0.3, 0.01) * (0.7 + 0.6 * chance);
		solid = 0.75 + 0.2 * facet;
		around *= vec3(1.0, 0.75, 0.45);
	}

	vec3 color = tint * (0.35 + 0.65 * lit) * solid * body_light
			+ around * (0.1 + 0.85 * fresnel + 0.5 * facet * facet * facet)
			+ mix(tint, vec3(1.0), 0.7) * sparkle * 0.75
			+ vec3(0.95, 1.0, 0.97) * glint;

	ALBEDO = color;
	ALPHA = clamp(solid + fresnel * 0.5 + sparkle * 0.5 + glint, 0.0, 1.0);

	if (!OUTPUT_IS_SRGB) {
		float kept = pow(1.0 - ALPHA, 2.2);
		vec3 under = vec3(BEHIND * (1.0 - ALPHA));

		ALBEDO = max(to_linear(ALBEDO + under) - to_linear(vec3(BEHIND)) * kept, vec3(0.0));
		ALPHA = 1.0 - kept;
	}
}
