shader_type spatial;
render_mode cull_back, skip_vertex_transform;

#include "res://shaders/common/display.gdshaderinc"
#include "res://shaders/effects/crash/shard_motion.gdshaderinc"

const int PLASTIC = 4;
const int PAINT = 5;
const int METAL = 6;

uniform float paint_light = 1.05;

const float INNER_FROM = 0.75;
const float OUTER_TO = 0.25;

varying flat vec3 tint;
varying flat int matter;
varying flat float chance;

varying vec3 local;
varying flat float side;

float speckle(vec3 p) {
	vec3 at = floor(p);
	vec3 between = fract(p);
	between = between * between * (3.0 - 2.0 * between);

	float n = dot(at, vec3(1.0, 57.0, 113.0));

	vec4 low = fract(sin(vec4(n, n + 1.0, n + 57.0, n + 58.0)) * 437.585);
	vec4 high = fract(sin(vec4(n + 113.0, n + 114.0, n + 170.0, n + 171.0)) * 437.585);

	vec4 both = mix(low, high, between.z);
	vec2 line = mix(both.xz, both.yw, between.x);

	return mix(line.x, line.y, between.y);
}

void vertex() {
	vec3 timing = MODEL_MATRIX[1].xyz;
	float age = shard_time - timing.x;

	if (age < 0.0 || age >= timing.z) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		Flight it = flight(MODEL_MATRIX, INSTANCE_CUSTOM, age);

		if (!IN_SHADOW_PASS) {
			it.size = seen_size(it.size, -(VIEW_MATRIX * vec4(it.center, 1.0)).z);
		}

		local = VERTEX;
		side = UV.x;

		VERTEX = (VIEW_MATRIX * vec4(placed(it, VERTEX, 0.35), 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(it.pose * (NORMAL / it.stretch), 0.0)).xyz);

		tint = COLOR.rgb;
		matter = int(INSTANCE_CUSTOM.z + 0.5);
		chance = fract(it.random.x * 7.31 + it.random.y);
	}
}

void fragment() {
	float grain = speckle(local * 46.0 + chance * 17.0);
	float blotch = speckle(local * 8.0 + chance * 31.0);

	if (matter == PAINT) {
		if (side < OUTER_TO) {
			float scuff = smoothstep(0.67, 0.74, blotch * 0.72 + grain * 0.28);

			vec3 paint = clamp(tint * (paint_light + 0.2 * chance), vec3(0.0), vec3(1.0));

			ALBEDO = mix(paint, vec3(0.42, 0.41, 0.39), scuff);
			METALLIC = mix(0.3, 0.0, scuff);
			ROUGHNESS = mix(0.18, 0.7, scuff);
			SPECULAR = 0.6;
		} else if (side < INNER_FROM) {
			ALBEDO = vec3(0.4, 0.39, 0.37) * (0.6 + 0.8 * grain);
			ROUGHNESS = 0.85;
		} else {
			float rib = smoothstep(0.72, 0.82, abs(fract(local.x * 7.0) - 0.5) * 2.0);

			ALBEDO = vec3(0.14, 0.14, 0.145) * (0.7 + 0.6 * grain + 0.5 * rib) + tint * 0.35 * blotch * blotch;
			ROUGHNESS = 0.6;
			SPECULAR = 0.35;
		}
	} else if (matter == METAL) {
		ALBEDO = vec3(0.75, 0.73, 0.7) * (0.7 + 0.5 * grain);
		METALLIC = 0.9;
		ROUGHNESS = 0.2 + 0.3 * blotch;
	} else {
		vec3 plastic = tint * (0.6 + 0.8 * grain);
		if (side > OUTER_TO && side < INNER_FROM) plastic = tint * 1.4 + vec3(0.07);

		ALBEDO = mix(plastic, vec3(0.34, 0.31, 0.27), smoothstep(0.6, 0.9, blotch) * 0.45);
		ROUGHNESS = 0.38 + 0.35 * blotch;
		SPECULAR = 0.5;
	}

	EMISSION = ALBEDO * 0.05;

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		EMISSION = to_linear(EMISSION);
	}
}
