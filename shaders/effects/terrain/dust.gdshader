shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform;

#include "res://shaders/common/display.gdshaderinc"

uniform float dust_time = 0.0;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

const int MAX_KINDS = 8;

uniform vec4 dust_colors[MAX_KINDS] : source_color;
uniform float dust_rises[MAX_KINDS];

uniform vec3 sky_light : source_color = vec3(0.62, 0.65, 0.68);

uniform vec3 sun_color : source_color = vec3(0.68, 0.65, 0.58);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

uniform float widest_on_screen = 0.3;

const int MAX_BOXES = 16;

const int BODY_BOX = 0;
const int CABIN_BOX = 1;
const int OWN_BOXES = 2;

uniform vec4 box_center[MAX_BOXES];

uniform vec4 box_x[MAX_BOXES];
uniform vec4 box_y[MAX_BOXES];
uniform vec4 box_z[MAX_BOXES];

const float DRAG_S = 0.4;

const float RISE_DELAY_S = 0.6;

const float WANDER_M = 0.14;
const float GROUND_FADE_M = 0.12;

const float SOFT_RADII = 0.55;

const float MIN_SOFT_M = 0.05;
const float MAX_SOFT_M = 0.45;

const float CAR_ROUND_M = 0.18;
const float SILL_M = 0.1;

const float BODY_IN_M = 0.08;
const float BODY_LOW_OUT_M = 0.1;
const float BODY_HIGH_OUT_M = 0.45;

const float CABIN_IN_M = 0.3;
const float CABIN_OUT_M = 0.08;

const float FAINTEST = 0.02;
const float EDGE = 0.93;

const float PULL_RADII = 0.35;
const float MAX_PULL_M = 0.15;

varying vec2 disc;
varying vec2 noise_uv;

varying vec2 turn;

varying vec3 sun_view;
varying vec3 shade_light;
varying vec3 sun_light;

varying float strength;
varying float ragged;

varying float above_ground;

varying vec3 box_gap;
varying flat vec2 box_edge;

varying vec3 in_body;
varying vec3 in_cabin;

vec3 in_box(vec3 at, int box) {
	vec3 from = at - box_center[box].xyz;

	return vec3(dot(from, box_x[box].xyz), dot(from, box_y[box].xyz), dot(from, box_z[box].xyz));
}

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 push = MODEL_MATRIX[0].xyz;

	vec3 timing = MODEL_MATRIX[1].xyz;
	vec3 extra = MODEL_MATRIX[2].xyz;

	float life = max(timing.z, 0.001);
	float age = dust_time - timing.x;
	float alive = step(0.0, age) * step(age, life - 0.001);
	age = clamp(age, 0.0, life);

	float used = age / life;
	int kind = clamp(int(INSTANCE_CUSTOM.z), 0, MAX_KINDS - 1);
	float seed = fract(INSTANCE_CUSTOM.z);
	float phase = INSTANCE_CUSTOM.z * 61.7;

	vec3 wind = vec3(extra.x, 0.0, extra.y);
	float slowed = DRAG_S * (1.0 - exp(-age / DRAG_S));

	vec3 center = start + wind * age + (push - wind) * slowed;
	center.y += dust_rises[kind] * (age - RISE_DELAY_S * (1.0 - exp(-age / RISE_DELAY_S)));
	center += vec3(
		sin(age * 1.7 + phase) - sin(phase),
		0.4 * (sin(age * 2.3 + phase * 1.7) - sin(phase * 1.7)),
		cos(age * 1.5 + phase * 2.3) - cos(phase * 2.3)
	) * WANDER_M * min(age, 1.5);

	float first = extra.z;
	float radius = first + INSTANCE_CUSTOM.y * (sqrt(age + 0.04) - 0.2);
	center += COLOR.rgb;
	center.y = max(center.y, timing.y + radius * 0.45);

	vec3 view_center = (VIEW_MATRIX * vec4(center, 1.0)).xyz;

	float away = max(-view_center.z, 0.05);
	float cover = radius / away;

	float too_close = smoothstep(widest_on_screen, widest_on_screen * 2.5, cover);
	float thinning = pow(first / max(radius, 0.001), 0.55);

	strength = INSTANCE_CUSTOM.x * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.45, 1.0, used))
			* thinning * (1.0 - too_close) * smoothstep(0.3, 1.2, away) * alive;

	strength = max(strength - FAINTEST, 0.0) / (1.0 - FAINTEST);
	radius = min(radius * COLOR.a, away * widest_on_screen * 1.4) * step(0.001, strength);

	float soft_m = clamp(radius * SOFT_RADII * smoothstep(0.0, 0.8, age), MIN_SOFT_M, MAX_SOFT_M);
	ragged = 0.35 * used;

	float angle = phase + age * (seed - 0.5) * 1.6;
	turn = vec2(cos(angle), sin(angle));

	disc = VERTEX.xy;

	vec2 turned = vec2(disc.x * turn.x - disc.y * turn.y, disc.x * turn.y + disc.y * turn.x);
	noise_uv = turned * 0.34 + vec2(seed, fract(seed * 7.31)) + vec2(0.013, -0.021) * age;

	disc *= EDGE;
	vec3 corner = view_center + vec3(disc * radius, 0.0);
	vec3 corner_world = (INV_VIEW_MATRIX * vec4(corner, 1.0)).xyz;
	above_ground = (corner_world.y - timing.y) / GROUND_FADE_M;

	in_body = in_box(corner_world, BODY_BOX);
	in_cabin = in_box(corner_world, CABIN_BOX);

	box_gap = vec3(1.0, 0.0, 0.0);
	box_edge = vec2(0.0);

	int touching = int(INSTANCE_CUSTOM.w + 0.5) - 1;

	if (touching >= OWN_BOXES * 6) {
		int box = touching / 6;
		int side = touching - box * 6;

		int axis = side / 2;
		int across = (axis + 1) % 3;

		int up = (axis + 2) % 3;

		vec3 at = in_box(corner_world, box);
		vec3 size = vec3(box_x[box].w, box_y[box].w, box_z[box].w);

		float ahead = at[axis] * (side == axis * 2 ? 1.0 : -1.0) - size[axis];

		box_gap = vec3(ahead, at[across], at[up]) / soft_m;
		box_edge = vec2(size[across], size[up]) / soft_m;
	}

	float pull = min(radius * PULL_RADII, MAX_PULL_M);
	float nearer = 1.0 - min(pull / max(length(view_center), 0.1), 0.5);
	VERTEX = corner * nearer;

	sun_view = normalize((VIEW_MATRIX * vec4(sun_direction, 0.0)).xyz);
	float glow = pow(max(dot(normalize(view_center), sun_view), 0.0), 6.0);

	vec3 tone = AS_SET(dust_colors[kind].rgb) * mix(0.93, 1.06, fract(seed * 5.77));
	shade_light = tone * (AS_SET(sky_light) + AS_SET(sun_color) * (0.35 * glow));
	sun_light = tone * AS_SET(sun_color);
}

float outside_of(vec3 at, vec3 size) {
	vec3 past = abs(at) - size + CAR_ROUND_M;

	return length(max(past, 0.0)) + min(max(past.x, max(past.y, past.z)), 0.0) - CAR_ROUND_M;
}

void fragment() {
	float rim = dot(disc, disc);
	if (rim >= EDGE * EDGE) discard;
	

	vec4 noise = texture(noise_tex, noise_uv);
	vec2 swirl = noise.gb * 2.0 - 1.0;
	vec2 bump = vec2(swirl.x * turn.x + swirl.y * turn.y, swirl.y * turn.x - swirl.x * turn.y);

	vec2 torn = disc + bump * 0.25;

	float body = 1.0 - dot(torn, torn) + (noise.r - 0.6) * 1.1;
	float density = smoothstep(ragged * 0.6, 1.15, body) * (1.0 - smoothstep(0.45, EDGE * EDGE, rim));

	vec3 normal = vec3(disc * 0.6 + bump * 0.5, 1.25 - 0.7 * rim);
	float facing = clamp(dot(normal, sun_view) * 0.4 + 0.45, 0.0, 1.0);

	ALBEDO = (shade_light + sun_light * facing * facing) * mix(0.93, 1.05, noise.r);

	vec2 beside = abs(box_gap.yz) - box_edge;
	float clear_of = max(box_gap.x, max(beside.x, beside.y));

	vec3 body_half = vec3(box_x[BODY_BOX].w, box_y[BODY_BOX].w + SILL_M * 0.5, box_z[BODY_BOX].w);
	float body_m = outside_of(in_body + vec3(0.0, SILL_M * 0.5, 0.0), body_half);
	float cabin_m = outside_of(
		in_cabin,
		vec3(box_x[CABIN_BOX].w, box_y[CABIN_BOX].w, box_z[CABIN_BOX].w)
	);

	float high = smoothstep(-0.65, 0.05, in_body.y / max(box_y[BODY_BOX].w, 0.001));
	float body_out_m = mix(BODY_LOW_OUT_M, BODY_HIGH_OUT_M, high);

	float off_car = smoothstep(-BODY_IN_M, body_out_m, body_m)
			* smoothstep(-CABIN_IN_M, CABIN_OUT_M, cabin_m);

	ALPHA = density * strength * off_car * clamp(above_ground, 0.0, 1.0) * clamp(clear_of, 0.0, 1.0);

	if (!OUTPUT_IS_SRGB) {
		ALPHA = linear_alpha(ALBEDO, ALPHA);
		ALBEDO = to_linear(ALBEDO);
	}
}