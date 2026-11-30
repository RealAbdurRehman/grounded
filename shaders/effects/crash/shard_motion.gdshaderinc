uniform float shard_time = 0.0;
uniform float thickness = 0.5;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

const int CAR_BOXES = 2;

uniform vec4 box_center[CAR_BOXES];

uniform vec4 box_x[CAR_BOXES];
uniform vec4 box_y[CAR_BOXES];
uniform vec4 box_z[CAR_BOXES];

const float GRAVITY = 9.81;

const float BOUNCE_KEEP = 0.62;
const float SLIDE_KEEP = 0.6;
const float FRICTION = 0.75;

const float SINK_S = 3.0;
const float BLUR_S = 0.004;
const float SMALLEST_ON_SCREEN = 0.0006;

const float LONGEST_FLIGHT_S = 6.0;
const int REFINEMENTS = 5;

struct Flight {
	vec3 center;
	vec3 moving;
	vec3 random;
	vec3 stretch;
	mat3 pose;
	float size;
	float settled;
};

vec3 hash3(float n) {
	return fract(sin(vec3(n, n + 17.17, n + 41.41)) * vec3(437.5453, 225.1459, 196.4237));
}

mat3 turn(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);

	vec3 t = axis * (1.0 - c);

	return mat3(
		vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c)
	);
}

vec3 flown(vec3 velocity, float drag, float time) {
	vec3 settled = vec3(0.0, -GRAVITY / drag, 0.0);

	return settled * time + (velocity - settled) * ((1.0 - exp(-drag * time)) / drag);
}

vec3 speed_after(vec3 velocity, float drag, float time) {
	vec3 settled = vec3(0.0, -GRAVITY / drag, 0.0);

	return settled + (velocity - settled) * exp(-drag * time);
}

float landing_s(float height, vec3 velocity, float drag) {
	float rise = velocity.y;
	float time = (rise + sqrt(rise * rise + 2.0 * GRAVITY * max(height, 0.0))) / GRAVITY;

	for (int i = 0; i < REFINEMENTS; i++) {
		float above = height + flown(velocity, drag, time).y;
		float falling = min(speed_after(velocity, drag, time).y, -0.5);

		time = clamp(time - above / falling, 0.0, LONGEST_FLIGHT_S);
	}

	return time;
}

bool inside_car(vec3 at) {
	for (int i = 0; i < CAR_BOXES; i++) {
		vec3 from = at - box_center[i].xyz;
		vec3 local = vec3(
			dot(from, box_x[i].xyz),
			dot(from, box_y[i].xyz),
			dot(from, box_z[i].xyz)
		);

		if (all(lessThan(abs(local), vec3(box_x[i].w, box_y[i].w, box_z[i].w) - 0.06))) return true;
	}

	return false;
}

Flight flight(mat4 model, vec4 custom, float age) {
	vec3 start = model[3].xyz;
	vec3 velocity = model[0].xyz;

	vec3 timing = model[1].xyz;
	vec3 body = model[2].xyz;

	float seed = custom.x;
	float bounce = custom.y;

	float life = timing.z;

	Flight it;
	it.size = body.x;
	float drag = max(body.z, 0.05);

	float rest = timing.y + it.size * thickness * 0.5 + 0.002;
	float first = landing_s(start.y - rest, velocity, drag);

	float hop = 0.0;

	if (age < first) {
		it.center = start + flown(velocity, drag, age);
		it.moving = speed_after(velocity, drag, age);
	} else {
		vec3 touch = start + flown(velocity, drag, first);
		vec3 coming = speed_after(velocity, drag, first);

		float up = max(-coming.y, 0.0) * bounce;
		vec3 skim = vec3(coming.x, 0.0, coming.z) * BOUNCE_KEEP;

		hop = 2.0 * up / GRAVITY;
		float after = age - first;

		if (after < hop) {
			it.center = touch + skim * after;
			it.center.y += up * after - 0.5 * GRAVITY * after * after;
			it.moving = skim + vec3(0.0, up - GRAVITY * after, 0.0);
		} else {
			vec3 slide = skim * SLIDE_KEEP;
			float pace = length(slide);
			float stop = pace / (FRICTION * GRAVITY);
			float time = min(after - hop, stop);

			it.center = touch + skim * hop + slide * time
					- slide / max(pace, 0.001) * (0.5 * FRICTION * GRAVITY * time * time);
			it.moving = slide * (1.0 - time / max(stop, 0.001));
		}

		it.center.y = max(it.center.y, rest);
	}

	it.random = hash3(seed * 91.7 + 0.5);
	it.stretch = vec3(0.8 + it.random.x * 0.4, 0.8 + it.random.z * 0.4, 0.8 + it.random.y * 0.4);

	float spun = min(age, first + hop * 0.5);
	mat3 flying = turn(normalize(it.random - vec3(0.5, 0.49, 0.48)), seed * 40.0 + spun * body.y);

	float flipped = fract(it.random.z * 5.3) < 0.4 ? PI : 0.0;
	mat3 lying = turn(vec3(0.0, 1.0, 0.0), seed * 18.85)
			* turn(vec3(1.0, 0.0, 0.0), flipped + (it.random.y - 0.5) * 0.16);

	it.settled = smoothstep(first + hop * 0.5, first + hop + 0.08, age);

	vec3 ax = normalize(mix(flying[0], lying[0], it.settled) + vec3(0.0001, 0.0, 0.0));
	vec3 ay = mix(flying[1], lying[1], it.settled);
	ay = normalize(ay - ax * dot(ax, ay) + vec3(0.0, 0.0001, 0.0));
	it.pose = mat3(ax, ay, cross(ax, ay));

	float sinking = smoothstep(life - SINK_S, life, age);
	it.center.y -= sinking * (it.size * thickness + 0.004);
	it.size *= 1.0 - sinking * 0.5;

	if (age > 0.3 && inside_car(it.center)) it.size = 0.0;

	return it;
}

float seen_size(float size, float away) {
	size = max(size, away * SMALLEST_ON_SCREEN * step(0.0001, size));

	return size * smoothstep(0.25, 0.9, away);
}

vec3 placed(Flight it, vec3 corner, float longest_blur) {
	vec3 spot = it.center + it.pose * (corner * it.stretch * it.size);

	float speed = length(it.moving);

	if (speed > 1.0 && it.settled < 0.5) {
		vec3 course = it.moving / speed;
		float ahead = clamp(dot(spot - it.center, course) / max(it.size, 0.001), -0.5, 0.5);

		spot += course * (ahead * min(speed * BLUR_S, it.size * longest_blur));
	}

	return spot;
}
