shader_type canvas_item;
render_mode blend_disabled, unshaded;

const int SOURCES = 32;
const int HITS = 24;
const int REACH = 4;

const float DEEPEST = 0.45;
const float RIM = 0.575;

const float KERNEL[20] = float[](
		0.19345, 0.13172, 0.02059, -0.00790, 0.02570,
		0.04843, 0.02059, -0.00501, 0.01650, 0.0,
		-0.01142, -0.00790, 0.01650, 0.0, 0.0,
		0.01232, 0.02570, 0.0, 0.0, 0.0);

uniform sampler2D previous : filter_nearest, repeat_disable;

uniform vec2 origin;
uniform vec2 shift;

uniform float size_m = 36.0;
uniform float pixels = 384.0;

uniform float dt = 0.016667;
uniform float dt_before = 0.016667;

uniform float damping = 0.9972;
uniform float viscosity = 0.012;
uniform float push_gain = 0.75;

uniform int count = 0;

uniform vec4 now[SOURCES];
uniform vec4 was[SOURCES];
uniform vec2 halves[SOURCES];

uniform int hits = 0;
uniform vec4 hit[HITS];

vec4 state(vec2 at) {
	if (at.x < 0.0 || at.y < 0.0 || at.x > 1.0 || at.y > 1.0) {
		return vec4(0.0);
	}

	return texture(previous, at);
}

float pressed(vec2 at, vec4 source, vec2 half_size) {
	vec2 away = at - source.xy;
	vec2 axis = vec2(sin(source.w), cos(source.w));
	vec2 local = vec2(dot(away, vec2(axis.y, -axis.x)), dot(away, axis)) / half_size;
	float far = dot(local, local);

	float under = 1.0 - smoothstep(0.1, 1.8, far);
	float piled = smoothstep(0.9, 2.0, far) * (1.0 - smoothstep(2.0, 4.2, far));

	return source.z * (under - piled * RIM);
}

void fragment() {
	vec2 uv = UV + shift;
	float texel = 1.0 / pixels;

	vec4 here = state(uv);
	float h = here.r;

	float pull = 0.0;

	for (int i = 1; i <= REACH; i++) {
		for (int j = 0; j <= REACH; j++) {
			float weight = KERNEL[(i - 1) * 5 + j];
			if (weight == 0.0) {
				continue;
			}

			vec2 a = vec2(float(i), float(j)) * texel;
			vec2 b = vec2(-a.y, a.x);

			pull += weight * (state(uv + a).r + state(uv + b).r
					+ state(uv - a).r + state(uv - b).r - 4.0 * h);
		}
	}

	vec4 east = state(uv + vec2(texel, 0.0));
	vec4 west = state(uv - vec2(texel, 0.0));
	vec4 north = state(uv + vec2(0.0, texel));
	vec4 south = state(uv - vec2(0.0, texel));

	float lap = east.r + west.r + north.r + south.r - 4.0 * h;
	float lap_before = east.g + west.g + north.g + south.g - 4.0 * here.g;

	vec2 at = origin + UV * size_m;
	float push = 0.0;

	for (int i = 0; i < count; i++) {
		if (distance(at, now[i].xy) > max(halves[i].x, halves[i].y) * 2.1 + 0.4) {
			continue;
		}

		push += pressed(at, now[i], halves[i]) - pressed(at, was[i], halves[i]);
	}

	float held = h - push * push_gain;

	float cells = 9.81 * pixels / size_m;
	float next = held
			+ (h - here.g) * pow(damping, dt * 60.0) * (dt / dt_before)
			+ pull * cells * dt * (dt + dt_before) * 0.5
			+ (lap - lap_before) * viscosity;

	float splash = 0.0;

	for (int i = 0; i < hits; i++) {
		vec2 away = at - hit[i].xy;
		float far = dot(away, away) / (2.0 * hit[i].z * hit[i].z);
		if (far > 7.0) {
			continue;
		}

		float dip = hit[i].w * (1.0 - far) * exp(-far);
		held -= dip;
		next -= dip;
		splash += abs(hit[i].w) * exp(-far * 0.7);
	}

	float soft = (east.b + west.b + north.b + south.b) * 0.25;
	float foam = mix(here.b, soft, 0.18) * pow(0.988, dt * 60.0)
			+ max(abs(push) - 0.006, 0.0) * 2.2
			+ max(abs(next - held) - 0.016, 0.0) * 2.0
			+ splash * 0.9;

	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float keep = smoothstep(0.0, 0.09, edge);
	float settle = mix(0.92, 1.0, keep);

	COLOR = vec4(
			clamp(next, -DEEPEST, DEEPEST) * settle,
			clamp(held, -DEEPEST, DEEPEST) * settle,
			clamp(foam, 0.0, 1.0) * keep,
			1.0);
}
