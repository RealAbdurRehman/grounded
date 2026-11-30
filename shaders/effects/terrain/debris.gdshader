shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;

#include "res://shaders/common/display.gdshaderinc"

uniform float debris_time = 0.0;
uniform int shape = 0;

uniform sampler2D soil_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D sand_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : filter_linear_mipmap_anisotropic, repeat_enable;

const int MAX_BOXES = 16;
const int CAR_BOXES = 2;

uniform vec4 box_center[MAX_BOXES];

uniform vec4 box_x[MAX_BOXES];
uniform vec4 box_y[MAX_BOXES];
uniform vec4 box_z[MAX_BOXES];

const int CLOD = 0;
const int STONE = 1;
const int TUFT = 2;
const int BLADE = 3;
const int GRAIN = 4;

const int SOIL = 0;
const int GRAVEL = 1;
const int SAND = 2;
const int SNOW = 3;
const int GRASS = 4;

const float GRAVITY = 9.81;

const float SKID = 0.8;
const float BLUR_S = 0.006;

const float STREAK_S = 0.004;
const float MAX_STREAK_M = 0.05;

const float TEXTURE_PATCH = 0.035;

const float SMALLEST_ON_SCREEN = 0.0007;

varying vec2 patch_uv;
varying vec2 card;

varying float shade;
varying float blade_part;
varying float blade_height;

varying flat vec3 tint;
varying flat int matter;

varying flat float shine;
varying flat float chance;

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

bool inside_car(vec3 at) {
	for (int i = 0; i < CAR_BOXES; i++) {
		vec3 from = at - box_center[i].xyz;
		vec3 local = vec3(
			dot(from, box_x[i].xyz),
			dot(from, box_y[i].xyz),
			dot(from, box_z[i].xyz)
		);

		if (all(lessThan(abs(local), vec3(box_x[i].w, box_y[i].w, box_z[i].w)))) return true;
	}

	return false;
}

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 velocity = MODEL_MATRIX[0].xyz;

	vec3 timing = MODEL_MATRIX[1].xyz;
	vec3 body = MODEL_MATRIX[2].xyz;

	float seed = INSTANCE_CUSTOM.x;
	float bounce = INSTANCE_CUSTOM.w;

	float age = debris_time - timing.x;
	float flight = clamp(age, 0.0, timing.y);

	float drag = max(body.z, 0.05);
	float slowed = exp(-drag * flight);
	float reach = (1.0 - slowed) / drag;

	vec3 center = start + velocity * reach;
	center.y -= GRAVITY / drag * (flight - reach);

	vec3 moving = velocity * slowed;
	moving.y -= GRAVITY / drag * (1.0 - slowed);

	float hop_up = max(-moving.y, 0.0) * bounce;
	float hop_s = 2.0 * hop_up / GRAVITY;
	float after = age - timing.y;

	if (after > 0.0) {
		float hopping = min(after, hop_s);
		vec3 skid = vec3(moving.x, 0.0, moving.z) * (bounce * SKID);

		center += skid * hopping;
		center.y += hop_up * hopping - 0.5 * GRAVITY * hopping * hopping;

		moving = after < hop_s ? skid + vec3(0.0, hop_up - GRAVITY * after, 0.0) : vec3(0.0);
	}

	float resting = max(after - hop_s, 0.0);
	float settled = step(timing.y + hop_s, age);

	float alive = step(0.0, age) * step(resting, timing.z);
	float sinking = smoothstep(timing.z * 0.6, timing.z, resting);

	float size = body.x * alive;
	center.y -= sinking * body.x * 0.9;

	vec3 random = hash3(seed * 91.7 + 0.5);

	if (inside_car(center)) size = 0.0;

	if (!IN_SHADOW_PASS) {
		float away = -(VIEW_MATRIX * vec4(center, 1.0)).z;
		size = max(size, away * SMALLEST_ON_SCREEN * step(0.0001, size));
		size *= smoothstep(0.35, 1.6, away);
	}

	float spun = min(age, timing.y + hop_s) * body.y;
	vec3 axis = normalize(random - vec3(0.5, 0.49, 0.48));

	tint = COLOR.rgb;
	matter = int(INSTANCE_CUSTOM.z + 0.5);
	shine = INSTANCE_CUSTOM.y;
	chance = fract(random.x * 7.0 + UV2.x);

	blade_part = UV.x;
	blade_height = UV.y;
	card = VERTEX.xy * 2.0;

	patch_uv = (VERTEX.xy + VERTEX.z * vec2(0.71, 0.43)) * TEXTURE_PATCH * 2.0 + random.xy * 7.0;
	shade = 1.0;

	vec3 spot = center;
	vec3 facing = NORMAL;

	if (shape == CLOD || shape == STONE || (shape == TUFT && UV.x < 0.5)) {
		float lumpy = hash3(seed * 53.0 + dot(VERTEX, vec3(3.7, 11.3, 23.9))).x;
		float rough = shape == STONE ? 0.75 : (matter == SNOW ? 0.62 : 0.65);
		float bulge = 1.0 + (lumpy - 0.5) * rough;

		vec3 stretch = shape == TUFT
				? vec3(1.0)
				: mix(vec3(0.75, 0.5, 0.75), vec3(1.4, 1.05, 1.4), random);

		vec3 local = VERTEX * stretch * bulge * size;

		mat3 pose = turn(axis, seed * 30.0 + spun * (shape == TUFT ? 0.3 : 1.0));
		if (shape == TUFT && settled > 0.5)
			pose = turn(vec3(0.0, 1.0, 0.0), seed * 6.283)
					* turn(vec3(1.0, 0.0, 0.0), (random.y - 0.5) * 2.4);


		spot += pose * local;
		spot.y += size * (shape == TUFT ? 0.06 : 0.14) * settled;

		facing = pose * (NORMAL / stretch);

		shade = clamp(0.55 + bulge * 0.45 + (pose * VERTEX).y * 0.3, 0.7, 1.15);
	} else if (shape == TUFT) {
		mat3 pose = turn(axis, seed * 30.0 + spun * 0.3);
		if (settled > 0.5)
			pose = turn(vec3(0.0, 1.0, 0.0), seed * 6.283)
					* turn(vec3(1.0, 0.0, 0.0), (random.y - 0.5) * 2.4);


		vec3 local = VERTEX * vec3(1.0, 0.75 + 0.5 * random.z, 1.0) * size;
		local.x += sin(age * 24.0 + seed * 60.0 + UV2.x * 9.0) * 0.08 * UV.y * size
				* (1.0 - settled);

		spot += pose * local;
		spot.y += size * 0.06 * settled;

		facing = normalize(pose * NORMAL + vec3(0.0, 0.35, 0.0));

		shade = mix(0.5, 1.2, UV.y);
		patch_uv = vec2(VERTEX.x * 0.12 + UV2.x * 5.0, UV.y * 0.06 + random.y);
	} else if (shape == BLADE) {
		vec3 local = VERTEX * vec3(0.6 + random.x * 0.7, 0.55 + random.y * 0.7, 0.4 + random.z * 1.4);
		local *= size;

		mat3 pose = turn(axis, seed * 30.0 + spun * 0.8);
		if (settled > 0.5) {
			float heading = seed * 6.283;
			spot += vec3(
				local.x * cos(heading) - local.y * sin(heading),
				0.008 + abs(local.z) * 0.25,
				local.x * sin(heading) + local.y * cos(heading)
			);

			facing = vec3(0.0, 1.0, 0.0);
		} else {
			spot += pose * local;
			facing = normalize(pose * NORMAL + vec3(0.0, 0.45, 0.0));
		}

		shade = mix(0.65, 1.2, UV.y);
		patch_uv = vec2(VERTEX.x * 0.12 + random.x * 5.0, UV.y * 0.06 + random.y);
	}

	if (shape == GRAIN) {
		vec3 view_center = (VIEW_MATRIX * vec4(center, 1.0)).xyz;
		vec2 flight_view = (VIEW_MATRIX * vec4(moving, 0.0)).xy * (1.0 - settled);

		float speed = length(flight_view);
		vec2 along = speed > 0.01 ? flight_view / speed : vec2(0.0, 1.0);

		float wide = size * (0.7 + random.x * 0.7);
		float long_m = wide + min(speed * STREAK_S, MAX_STREAK_M) * step(0.0001, size);

		vec2 offset = along * (VERTEX.y * long_m) + vec2(-along.y, along.x) * (VERTEX.x * wide);

		VERTEX = view_center + vec3(offset, 0.0);
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.7));

		patch_uv = card * 0.012 + random.xy * 7.0;
	} else {
		float speed = length(moving) * (1.0 - settled);

		if (speed > 0.5) {
			vec3 course = normalize(moving);

			float ahead = clamp(dot(spot - center, course) / max(size, 0.001), -0.5, 0.5);
			float smear = min(speed * BLUR_S * (1.0 + shine * 1.5), size * (1.2 + shine));
			spot += course * (ahead * smear);
		}

		VERTEX = (VIEW_MATRIX * vec4(spot, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	}
}

vec3 matter_color(int of, vec2 at) {
	if (of == GRAVEL) return texture(gravel_tex, at).rgb;
	if (of == SAND) return texture(sand_tex, at).rgb;
	if (of == SNOW) return texture(snow_tex, at).rgb;
	if (of == GRASS) return texture(grass_tex, at).rgb;

	return texture(soil_tex, at).rgb;
}

void fragment() {
	bool leaf = shape == BLADE || (shape == TUFT && blade_part > 0.5);

	int made_of = matter;
	if (shape == TUFT && !leaf) made_of = SOIL;
	

	vec3 base = matter_color(made_of, patch_uv);
	float grit = dot(base, vec3(0.3, 0.6, 0.1));
	vec3 color = base * tint;

	if (shape == TUFT && !leaf) color = base * vec3(1.15, 0.92, 0.66);
	

	if (leaf) {
		vec3 leaf_color = tint * mix(vec3(0.2, 0.25, 0.08), vec3(0.34, 0.3, 0.11), chance);
		leaf_color *= 0.75 + grit * 1.6;

		float dry = smoothstep(0.45, 1.0, blade_height) * step(0.4, chance);
		color = mix(leaf_color, vec3(0.5, 0.39, 0.17), dry * 0.75);

		BACKLIGHT = color * 0.8;
	}

	if (shape == GRAIN && dot(card, card) + (grit - 0.15) * 3.0 > 0.9) discard;

	if (shape == CLOD || shape == STONE || (shape == TUFT && !leaf)) {
		vec3 flat_side = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		if (dot(flat_side, VIEW) < 0.0) flat_side = -flat_side;
		

		float faceted = shape == STONE ? 0.85 : (made_of == SNOW ? 0.3 : 0.6);
		float wet = shape == CLOD ? shine : 0.0;
		NORMAL = normalize(mix(NORMAL, flat_side, faceted * (1.0 - wet * 0.8)));

		vec2 bumps = vec2(dFdx(grit), dFdy(grit));
		NORMAL = normalize(NORMAL + vec3(-bumps.x, bumps.y, 0.0) * 5.0);
	}

	ALBEDO = color * shade;
	ROUGHNESS = mix(0.95, 0.18, shine);
	SPECULAR = mix(0.15, 0.7, shine);
	EMISSION = ALBEDO * (leaf ? 0.18 : (made_of == SNOW ? 0.14 : 0.1));

	if (!OUTPUT_IS_SRGB) {
		ALBEDO = to_linear(ALBEDO);
		EMISSION = to_linear(EMISSION);
	}
}
