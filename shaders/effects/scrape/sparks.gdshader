shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;

#include "res://shaders/common/display.gdshaderinc"

uniform float spark_time = 0.0;
uniform vec3 camera_velocity = vec3(0.0);

uniform float shutter_s = 0.0048;

uniform vec2 width_share = vec2(0.0012, 0.0033);
uniform vec2 length_share = vec2(0.0019, 0.019);

uniform float wisp_share = 0.16;

uniform float sharp_m = 5.0;
uniform float shrinks_m = 11.0;
uniform float pull_m = 0.15;

uniform float size_scale = 0.6;

uniform float body_light = 1.5;
uniform float glow_light = 0.24;

const float GRAVITY = 9.81;
const float GLINT_STREAK_M = 0.09;
const float NEAREST_M = 0.2;

varying vec2 place;

varying flat float long_px;
varying flat float thick_px;

varying flat float hot;
varying flat float light;
varying flat float pale;

void fly(inout vec3 at, inout vec3 velocity, float drag, float time) {
	float slowed = exp(-drag * time);
	vec3 settled = vec3(0.0, -GRAVITY / drag, 0.0);

	at += settled * time + (velocity - settled) * ((1.0 - slowed) / drag);
	velocity = settled + (velocity - settled) * slowed;
}

vec3 path(vec3 at, vec3 velocity, float drag, vec2 hits, vec3 normal, vec3 floor_point,
		vec2 bounce, float time) {
	for (int i = 0; i < 2; i++) {
		float hit = i == 0 ? hits.x : hits.y;
		if (time <= hit) break;

		fly(at, velocity, drag, hit);
		time -= hit;

		at -= normal * (dot(at - floor_point, normal) - 0.006);

		float into = dot(velocity, normal);
		velocity = (velocity - normal * into) * bounce.y + normal * (abs(into) * bounce.x);

		if (i == 1) {
			velocity -= normal * dot(velocity, normal);
			return at + velocity * ((1.0 - exp(-7.0 * time)) / 7.0);
		}
	}

	fly(at, velocity, drag, time);
	at -= normal * min(dot(at - floor_point, normal) - 0.006, 0.0);

	return at;
}

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 timing = MODEL_MATRIX[1].xyz;
	vec3 landing = MODEL_MATRIX[2].xyz;

	float age = spark_time - timing.x;
	float life = timing.y;

	bool alive = age >= 0.0 && age < life && life > 0.0;
	bool glint = COLOR.a > 0.5;

	float seed = fract(dot(velocity, vec3(12.9898, 78.233, 37.719)));

	vec3 head = vec3(0.0);
	vec3 tail = vec3(0.0);

	if (alive) {
		vec3 normal = normalize(COLOR.xyz);
		vec3 floor_point = start - normal * landing.z;

		if (glint) {
			head = start + velocity * age;
			tail = head - velocity * (GLINT_STREAK_M / max(length(velocity), 0.1));
		} else {
			float since = 0.0;
			if (age > landing.x) since = landing.x;
			if (age > landing.x + landing.y) since = landing.x + landing.y;

			float span = min(shutter_s * (0.55 + 0.9 * seed), age - since + 0.003);

			head = path(start, velocity, timing.z, landing.xy, normal, floor_point,
					INSTANCE_CUSTOM.xy, age);
			tail = path(start, velocity, timing.z, landing.xy, normal, floor_point,
					INSTANCE_CUSTOM.xy, max(age - span, since)) + camera_velocity * span;
		}

		head = (VIEW_MATRIX * vec4(head, 1.0)).xyz;
		tail = (VIEW_MATRIX * vec4(tail, 1.0)).xyz;

		alive = head.z < -NEAREST_M;
	}

	if (!alive) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		if (tail.z > -NEAREST_M) {
			tail = mix(head, tail, (-NEAREST_M - head.z) / (tail.z - head.z));
		}

		float depth = -head.z;
		vec2 lens = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE * 0.5;

		vec2 head_px = head.xy / depth * lens;
		vec2 run = head_px - tail.xy / -tail.z * lens;

		float motion = length(run);
		vec2 forward = motion > 0.01 ? run / motion : vec2(1.0, 0.0);
		vec2 side = vec2(-forward.y, forward.x);

		float size = INSTANCE_CUSTOM.z;
		float close = min(sqrt(sharp_m / depth), 1.15) * min(shrinks_m / depth, 1.0) * size_scale;

		float wanted = VIEWPORT_SIZE.y * mix(width_share.x, width_share.y, size) * close;
		float width = max(wanted, 1.1);

		float stretch = fract(seed * 17.31 + size * 3.7);
		float longest = VIEWPORT_SIZE.y * close * mix(0.75, 1.25, size)
				* mix(length_share.x, length_share.y, stretch * stretch * stretch);

		pale = glint ? 0.0 : step(fract(seed * 29.71 + size * 11.3), wisp_share);

		longest *= 1.0 + 1.5 * pale;
		long_px = clamp(motion * (1.0 + 1.2 * pale) * size_scale, width * 1.8, max(longest, width * 1.8));
		width = mix(width, max(width * 0.62, 1.2), pale);
		thick_px = width;

		float margin = width * 1.7 + 1.0;
		float along = mix(-margin, long_px + margin, UV.x);
		vec2 point = head_px + forward * (along - long_px) + side * (UV.y * margin);

		VERTEX = vec3(point / lens * depth, -depth) * (1.0 - min(pull_m, depth * 0.5) / depth);

		place = vec2(along, UV.y * margin);

		float spent = age / life;
		float flicker = 0.88 + 0.12 * sin(age * (90.0 + seed * 150.0) + seed * 40.0);

		if (glint) {
			hot = INSTANCE_CUSTOM.w + 0.35;
			light = 1.0 - spent * spent;
		} else {
			hot = INSTANCE_CUSTOM.w * (1.0 - 0.5 * spent * spent);
			light = flicker * mix(0.66, 1.0, clamp(size * 1.6, 0.0, 1.0))
					* mix(0.72, 1.0, fract(seed * 7.31)) * (1.0 - smoothstep(0.72, 1.0, spent))
					* (1.0 - 0.45 * pale);
		}

		light *= clamp(wanted / width, 0.25, 1.0);
	}
}

vec3 body_colour(float heat) {
	vec3 ember = vec3(0.34, 0.034, 0.012);
	vec3 red = vec3(0.76, 0.2, 0.11);
	vec3 orange = vec3(1.0, 0.39, 0.235);
	vec3 amber = vec3(1.0, 0.54, 0.34);

	if (heat > 0.8) return mix(orange, amber, clamp((heat - 0.8) * 3.0, 0.0, 1.0));
	if (heat > 0.48) return mix(red, orange, (heat - 0.48) / 0.32);

	return mix(ember, red, clamp(heat / 0.48, 0.0, 1.0));
}

void fragment() {
	float on = clamp(place.x, 0.0, long_px);
	float away = length(vec2(place.x - on, place.y));
	float t = on / max(long_px, 0.001);

	float half_width = thick_px * 0.5 * mix(0.68, 1.0, smoothstep(0.0, 0.4, t));

	float cover = smoothstep(half_width + 0.85, half_width - 0.65, away);
	float middle = clamp(1.2 - away / max(half_width, 0.9), 0.0, 1.0);

	float spread = thick_px * 1.05 + 0.6;
	float glow = exp(-away * away / (spread * spread));

	float heat = hot - (1.0 - t) * 0.12;
	float glowing = light * smoothstep(0.06, 0.3, hot);

	vec3 body = mix(body_colour(heat), vec3(1.0, 0.56, 0.42), pale);
	vec3 core = mix(body, vec3(1.0, 0.68, 0.48), clamp(heat * 1.8 - 0.55, 0.0, 1.0));

	ALBEDO = (mix(body, core, sqrt(middle)) * (cover * body_light)
			+ body_colour(heat * 0.62) * (glow * glow_light * (1.0 - cover))) * glowing;
	ALPHA = clamp(cover * glowing * 0.96, 0.0, 1.0);

	if (!OUTPUT_IS_SRGB) {
		float kept = pow(1.0 - ALPHA, 2.2);
		vec3 under = vec3(BEHIND * (1.0 - ALPHA));

		ALBEDO = max(to_linear(ALBEDO + under) - to_linear(vec3(BEHIND)) * kept, vec3(0.0));
		ALPHA = 1.0 - kept;
	}
}
