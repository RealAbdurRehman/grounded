shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;

uniform float spark_time = 0.0;
uniform vec3 camera_velocity = vec3(0.0);

uniform float shutter_s = 0.015;
uniform float longest_m = 0.11;
uniform float halo_radii = 7.0;
uniform float core_light = 3.6;
uniform float halo_light = 0.65;

const float GRAVITY = 9.81;
const float GLINT_STREAK_M = 0.035;

varying vec2 place;
varying flat float reach;
varying flat float thick;
varying flat float hot;
varying flat float light;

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

	if (age < 0.0 || age >= life || life <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 normal = normalize(COLOR.xyz);
		vec3 floor_point = start - normal * landing.z;
		bool glint = COLOR.a > 0.5;

		float seed = fract(dot(velocity, vec3(12.9898, 78.233, 37.719)));
		float spent = age / life;

		vec3 head;
		vec3 tail;

		if (glint) {
			head = start + velocity * age;
			tail = head - velocity * (GLINT_STREAK_M / max(length(velocity), 0.1));
		} else {
			float since = 0.0;
			if (age > landing.x) since = landing.x;
			if (age > landing.x + landing.y) since = landing.x + landing.y;

			float span = min(shutter_s * (0.6 + 0.8 * seed), age - since);

			head = path(start, velocity, timing.z, landing.xy, normal, floor_point,
					INSTANCE_CUSTOM.xy, age);
			tail = path(start, velocity, timing.z, landing.xy, normal, floor_point,
					INSTANCE_CUSTOM.xy, age - span) + camera_velocity * span;

			float length_m = length(tail - head);
			if (length_m > longest_m) tail = head + (tail - head) * (longest_m / length_m);
		}

		head = (VIEW_MATRIX * vec4(head, 1.0)).xyz;
		tail = (VIEW_MATRIX * vec4(tail, 1.0)).xyz;

		float depth = max(-head.z, 0.05);
		float pixel = depth * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);

		vec2 run = (head.xy / depth - tail.xy / max(-tail.z, 0.05)) * depth;
		reach = length(run);
		vec2 forward = reach > 0.00001 ? run / reach : vec2(1.0, 0.0);
		vec2 side = vec2(-forward.y, forward.x);

		float width = INSTANCE_CUSTOM.z;
		thick = max(width, pixel * 1.0);

		float margin = thick * halo_radii;
		float run_to = mix(-reach - margin, margin, UV.x);

		vec3 at = head;
		at.xy += forward * run_to + side * (UV.y * margin);
		at *= max(1.0 - margin / depth, 0.2);

		place = vec2(run_to + reach, UV.y * margin);

		float flicker = 0.7 + 0.3 * sin(age * (110.0 + seed * 170.0) + seed * 40.0);
		float shown = clamp(width / thick, 0.55, 1.0);

		if (glint) {
			hot = INSTANCE_CUSTOM.w;
			light = 1.0 - spent * spent;
		} else {
			hot = INSTANCE_CUSTOM.w * (1.0 - 0.7 * spent * spent);
			light = shown * flicker * mix(0.65, 1.0, fract(seed * 7.31))
					* smoothstep(0.0, 0.012, age) * (1.0 - smoothstep(0.6, 1.0, spent));
		}

		VERTEX = at;
	}
}

vec3 glow_colour(float heat) {
	vec3 red = vec3(0.75, 0.13, 0.0);
	vec3 orange = vec3(1.0, 0.36, 0.03);
	vec3 gold = vec3(1.0, 0.68, 0.22);
	vec3 pale = vec3(1.0, 0.9, 0.62);

	if (heat > 0.72) return mix(gold, pale, clamp((heat - 0.72) * 3.6, 0.0, 1.0));
	if (heat > 0.42) return mix(orange, gold, (heat - 0.42) / 0.3);

	return mix(red, orange, clamp(heat / 0.42, 0.0, 1.0));
}

void fragment() {
	float along = reach > 0.00001 ? clamp(place.x / reach, 0.0, 1.0) : 1.0;

	vec2 off = vec2(place.x - along * reach, place.y);
	float narrow = thick * mix(0.4, 1.0, along);
	float core = exp(-dot(off, off) / (narrow * narrow) * 1.6) * mix(0.05, 1.0, along * along);

	vec2 from_head = vec2(place.x - reach, place.y);
	float far = dot(from_head, from_head) / (thick * thick * halo_radii * halo_radii);
	float halo = max(exp(-far * 5.0) - exp(-5.0), 0.0);

	float heat = hot - (1.0 - along) * 0.4;
	float glowing = light * smoothstep(0.1, 0.4, hot);

	ALBEDO = (glow_colour(heat) * (core * core_light)
			+ glow_colour(heat * 0.55) * (halo * halo_light)) * glowing;
	ALPHA = clamp(core * glowing * 0.65, 0.0, 1.0);
}
