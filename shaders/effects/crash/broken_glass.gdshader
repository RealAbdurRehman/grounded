shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/common/display.gdshaderinc"

const int MOST_EDGES = 96;

uniform bool shattered = false;
uniform float metres = 1.0;

uniform vec3 across = vec3(1.0, 0.0, 0.0);
uniform vec3 upward = vec3(0.0, 1.0, 0.0);

uniform vec3 edge_from[MOST_EDGES];
uniform vec3 edge_to[MOST_EDGES];
uniform int edge_count = 0;

varying vec3 spot;

float hash(float n) {
	return fract(sin(n * 12.9898 + 4.1414) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float noise(float x, float seed) {
	float at = floor(x);
	float between = smoothstep(0.0, 1.0, x - at);

	return mix(hash(at + seed * 57.0), hash(at + 1.0 + seed * 57.0), between);
}

float cell_edge(vec2 p) {
	vec2 at = floor(p);
	vec2 inside = p - at;

	float first = 8.0;
	float second = 8.0;

	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 next = vec2(float(x), float(y));
			float away = length(next + hash2(at + next) - inside);

			if (away < first) {
				second = first;
				first = away;
			} else if (away < second) {
				second = away;
			}
		}
	}

	return second - first;
}

void vertex() {
	spot = VERTEX;
}

void fragment() {
	if (!shattered) discard;

	vec2 flat_at = vec2(dot(spot, across), dot(spot, upward)) * metres;

	float nearest = 10.0;

	for (int i = 0; i < edge_count; i++) {
		vec3 run = edge_to[i] - edge_from[i];
		float along = clamp(dot(spot - edge_from[i], run) / max(dot(run, run), 0.000001), 0.0, 1.0);

		nearest = min(nearest, distance(spot, edge_from[i] + run * along));
	}

	nearest *= metres;

	float ragged = noise((flat_at.x + flat_at.y * 0.4) * 45.0, 1.0)
			* noise((flat_at.y - flat_at.x * 0.3) * 19.0, 2.0);
	float teeth = cell_edge(flat_at * 95.0);
	float left = 0.006 + ragged * ragged * 0.13 + (teeth - 0.35) * 0.012;

	if (nearest > left) discard;

	float seams = 1.0 - smoothstep(0.03, 0.2, cell_edge(flat_at * 150.0));

	ALBEDO = mix(vec3(0.2, 0.32, 0.29), vec3(0.8, 0.9, 0.87), seams);
	ALPHA = 0.5 + 0.45 * seams;
	EMISSION = ALBEDO * 0.08;

	ROUGHNESS = 0.18;
	SPECULAR = 0.7;

	if (!OUTPUT_IS_SRGB) {
		ALPHA = linear_alpha(ALBEDO, ALPHA);
		ALBEDO = to_linear(ALBEDO);
		EMISSION = to_linear(EMISSION);
	}
}
