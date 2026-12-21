shader_type canvas_item;

const float SWEEP = 4.712389;
const float RADIUS = 0.465;

const float RPM_R = 0.975;
const float RPM_HALF = 0.018;

const float SIDE_R = 0.47;
const float SIDE_HALF = 0.016;

const float ARC_FROM = 1.309;
const float ARC_TO = 2.0595;

const float LAMP_R = 0.8675;

const float LAMP_SIZE = 0.15;
const float LAMP_FIRST_DEG = 282.0;
const float LAMP_STEP_DEG = 16.5;

const float SHADE_REACH = 1.07;
const float SHADE_ALPHA = 0.44;

const float TRACK_ALPHA = 0.22;
const float LIT_ALPHA = 0.94;

const vec3 SHADE = vec3(0.02, 0.03, 0.04);
const vec3 WHITE = vec3(0.95, 0.96, 0.97);
const vec3 AMBER = vec3(0.95, 0.76, 0.26);
const vec3 ALERT = vec3(0.93, 0.3, 0.26);

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;

uniform float brightness = 1.0;

uniform float rpm_max = 8000.0;
uniform float redline_rpm = 7000.0;

uniform float rpm_shown = 0.0;

uniform float temp_frac = 0.4;
uniform float temp_level = 0.0;

uniform float oil_frac = 1.0;
uniform float oil_level = 0.0;

uniform float shift_light = 0.0;
uniform float shift_heat = 0.0;

uniform int lamp_count = 0;
uniform float lamp_cell[8];
uniform float lamp_level[8];

float fill(float d, float aq) {
	return clamp(0.5 - d / aq, 0.0, 1.0);
}

vec2 around(float u) {
	return vec2(-sin(u), cos(u));
}

float arc_distance(vec2 q, float u, float from, float to) {
	return length(q - SIDE_R * around(clamp(u, from, to)));
}

vec3 level_colour(float level, vec3 normal) {
	return level > 1.5 ? ALERT : (level > 0.5 ? AMBER : normal);
}

vec4 over(vec4 top, vec4 under) {
	float a = top.a + under.a * (1.0 - top.a);
	vec3 c = (top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / max(a, 0.0001);

	return vec4(c, a);
}

vec4 sprite(vec2 p, vec2 at, vec2 size, vec2 cell_at, vec2 cell_size, vec2 gx, vec2 gy) {
	vec2 q = (p - at) / size;
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0)
		return vec4(0.0);

	vec2 texel = cell_size / size;
	vec2 step_x = gx * texel;
	vec2 step_y = gy * texel;
	float foot = max(length(step_x), length(step_y));
	int taps = int(clamp(ceil(foot / 1.8), 1.0, 8.0));

	vec2 base = cell_at + q * cell_size;
	vec2 low = cell_at + vec2(0.5);
	vec2 high = cell_at + cell_size - vec2(0.5);

	vec4 sum = vec4(0.0);
	for (int j = 0; j < 8; j++) {
		if (j >= taps) {
			break;
		}

		float oy = (float(j) + 0.5) / float(taps) - 0.5;
		for (int i = 0; i < 8; i++) {
			if (i >= taps) {
				break;
			}

			float ox = (float(i) + 0.5) / float(taps) - 0.5;
			vec2 at_px = clamp(base + step_x * ox + step_y * oy, low, high);
			sum += textureLod(atlas, at_px / vec2(2048.0), 0.0);
		}
	}

	return sum / float(taps * taps);
}

vec4 icon(vec2 p, int cell, vec2 centre, float size, vec2 gx, vec2 gy) {
	return sprite(p, centre - vec2(size) * 0.5, vec2(size), vec2(float(cell) * 128.0, 1216.0), vec2(128.0), gx, gy);
}

void fragment() {
	vec2 p = UV;

	vec2 gx = dFdx(p);
	vec2 gy = dFdy(p);

	float aa = max(max(length(gx), length(gy)), 0.0005);
	float aq = aa / RADIUS;

	vec2 c = vec2(0.5);
	vec2 q = (p - c) / RADIUS;

	float r = length(q);
	float u = mod(atan(q.x, -q.y) + PI, TAU);

	float per_rpm = SWEEP / rpm_max;
	float red_from = redline_rpm * per_rpm;
	float now_u = clamp(rpm_shown * per_rpm, 0.0, SWEEP);

	vec4 o = vec4(0.0);

	o = over(vec4(SHADE, SHADE_ALPHA * (1.0 - pow(clamp(r / SHADE_REACH, 0.0, 1.0), 3.0))), o);

	float line_u = u > SWEEP + 0.5 * (TAU - SWEEP) ? 0.0 : u;
	float track_d = length(q - RPM_R * around(clamp(line_u, 0.0, SWEEP))) - RPM_HALF;
	float lit_d = length(q - RPM_R * around(clamp(line_u, 0.0, now_u))) - RPM_HALF;

	vec3 shift_colour = mix(AMBER, ALERT, shift_heat);

	float hot = fill((red_from - line_u) * r, aq);
	vec3 line_colour = mix(WHITE, AMBER, hot);

	o = over(vec4(line_colour, TRACK_ALPHA * fill(track_d, aq)), o);
	o = over(vec4(mix(line_colour, shift_colour, 0.85 * shift_light), LIT_ALPHA * fill(lit_d, aq)), o);

	float temp_on = step(0.5, temp_level);
	float temp_to = mix(ARC_FROM, ARC_TO, clamp(temp_frac, 0.0, 1.0));
	float temp_track = fill(arc_distance(q, u, ARC_FROM, ARC_TO) - SIDE_HALF, aq) * temp_on;
	float temp_fill = fill(arc_distance(q, u, ARC_FROM, temp_to) - SIDE_HALF, aq) * temp_on;

	o = over(vec4(WHITE, TRACK_ALPHA * temp_track), o);
	o = over(vec4(level_colour(temp_level, WHITE), LIT_ALPHA * temp_fill), o);

	float oil_from = TAU - ARC_TO;
	float oil_to = TAU - ARC_FROM;

	float oil_on = step(0.5, oil_level);
	float oil_top = mix(oil_to, oil_from, clamp(oil_frac, 0.0, 1.0));
	float oil_track = fill(arc_distance(q, u, oil_from, oil_to) - SIDE_HALF, aq) * oil_on;
	float oil_fill = fill(arc_distance(q, u, oil_top, oil_to) - SIDE_HALF, aq) * oil_on;

	o = over(vec4(WHITE, TRACK_ALPHA * oil_track), o);
	o = over(vec4(level_colour(oil_level, WHITE), LIT_ALPHA * oil_fill), o);

	vec4 sensor = icon(p, 6, c + RADIUS * vec2(-0.335, 0.28), 0.16 * RADIUS, gx, gy);
	o = over(vec4(level_colour(temp_level, WHITE), sensor.a * temp_on), o);

	vec4 oil = icon(p, 7, c + RADIUS * vec2(0.335, 0.28), 0.16 * RADIUS, gx, gy);
	o = over(vec4(level_colour(oil_level, WHITE), oil.a * oil_on), o);

	if (r > 0.7 && r < 1.0) {
		for (int i = 0; i < 5; i++) {
			if (i >= lamp_count) {
				break;
			}

			int level = int(lamp_level[i] + 0.5);
			if (level <= 0) {
				continue;
			}

			float slot = radians(LAMP_FIRST_DEG + LAMP_STEP_DEG * float(i));
			vec4 s = icon(p, int(lamp_cell[i] + 0.5), c + RADIUS * LAMP_R * around(slot), LAMP_SIZE * RADIUS, gx, gy);
			o = over(vec4(level == 1 ? AMBER : ALERT, s.a), o);
		}
	}

	COLOR = vec4(o.rgb * brightness, o.a);
}
