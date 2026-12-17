shader_type canvas_item;

const float SWEEP = 4.712389;
const float RADIUS = 0.465;

const float BAND_IN = 0.76;
const float BAND_OUT = 0.975;

const float NUMBER_R = 0.62;
const float ARC_R = 0.47;

const float ARC_HALF = 0.028;

const float LAMP_R = 0.8675;

const float LAMP_SIZE = 0.15;
const float LAMP_FIRST_DEG = 282.0;
const float LAMP_STEP_DEG = 16.5;

const float ARC_FROM = 1.309;
const float ARC_TO = 2.0595;

const vec3 PANEL = vec3(0.012, 0.013, 0.017);
const vec3 LIFT = vec3(0.05, 0.055, 0.065);

const vec3 BRIGHT = vec3(0.93, 0.94, 0.96);
const vec3 MUTED = vec3(0.58, 0.6, 0.65);

const vec3 SILVER = vec3(0.8, 0.82, 0.85);
const vec3 STEEL = vec3(0.46, 0.48, 0.52);

const vec3 BOX = vec3(0.92, 0.93, 0.95);
const vec3 BLACK = vec3(0.02, 0.02, 0.025);

const vec3 RED = vec3(0.86, 0.1, 0.08);
const vec3 DEEP_RED = vec3(0.46, 0.045, 0.04);
const vec3 AMBER = vec3(0.92, 0.55, 0.06);

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;

uniform float brightness = 1.0;

uniform float rpm_max = 8000.0;
uniform float redline_rpm = 7000.0;

uniform float rpm_shown = 0.0;

uniform float temp_frac = 0.4;
uniform float temp_level = 0.0;

uniform float oil_frac = 1.0;
uniform float oil_level = 0.0;

uniform int speed_digits = 0;

uniform int gear_cell = 11;
uniform int gear_second = -1;

uniform float gear_dim = 0.0;

uniform float shift_light = 0.0;
uniform float shift_heat = 0.0;

uniform int lamp_count = 0;
uniform float lamp_cell[8];
uniform float lamp_level[8];


float fill(float d, float aq) {
	return clamp(0.5 - d / aq, 0.0, 1.0);
}


float ring(float r, float inner, float outer, float aq) {
	return fill(inner - r, aq) * fill(r - outer, aq);
}


float sd_round_box(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + vec2(radius);
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}


vec2 around(float u) {
	return vec2(-sin(u), cos(u));
}


float arc_distance(vec2 q, float u, float from, float to) {
	return length(q - ARC_R * around(clamp(u, from, to)));
}


vec3 level_colour(float level, vec3 normal) {
	return level > 1.5 ? RED : (level > 0.5 ? AMBER : normal);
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


vec4 glyph(vec2 p, int cell, vec2 centre, vec2 size, vec2 gx, vec2 gy) {
	return sprite(p, centre - size * 0.5, size, vec2(float(cell) * 128.0, 1024.0), vec2(128.0, 192.0), gx, gy);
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

	vec4 o = vec4(0.0);

	float disc = fill(r - 1.0, aq);
	float inner = fill(r - BAND_IN, aq);
	float halo = clamp((1.08 - r) / 0.08, 0.0, 1.0);
	o = over(vec4(vec3(0.0), 0.3 * halo * halo * (1.0 - disc)), o);

	vec3 face = mix(PANEL, LIFT, smoothstep(0.4, -0.9, q.y));
	o = over(vec4(face, 0.7 * inner), o);
	o = over(vec4(PANEL, 0.84 * disc * (1.0 - inner)), o);
	o = over(vec4(STEEL, 0.9 * ring(r, 0.984, 1.0, aq)), o);

	vec3 shift_colour = mix(vec3(1.0, 0.62, 0.1), vec3(1.0, 0.14, 0.08), shift_heat);

	float shift_out = pow(clamp(1.0 - (r - 1.0) / 0.065, 0.0, 1.0), 2.5) * step(1.0, r);
	float shift_in = pow(clamp(1.0 - (1.0 - r) / 0.1, 0.0, 1.0), 2.0) * step(r, 1.0);
	float shift_line = fill(abs(r - 0.99) - 0.009, aq);
	o = over(vec4(shift_colour, shift_light * 0.7 * (shift_out + 0.6 * shift_in)), o);
	o = over(vec4(mix(shift_colour, vec3(1.0, 0.92, 0.85), 0.35 * shift_light), shift_light * shift_line), o);

	o = over(vec4(STEEL, 0.5 * ring(r, BAND_IN - 0.004, BAND_IN + 0.004, aq)), o);

	float band = ring(r, BAND_IN, BAND_OUT, aq);

	float red = band * fill((red_from - u) * r, aq) * fill((u - SWEEP) * r, aq);
	o = over(vec4(DEEP_RED, 0.9 * red), o);

	float now_u = clamp(rpm_shown * per_rpm, 0.0, SWEEP);

	float lit = band * fill((u - now_u) * r, aq);
	float hot = fill((red_from - u) * r, aq);
	float depth = clamp((r - BAND_IN) / (BAND_OUT - BAND_IN), 0.0, 1.0);

	vec3 silver = mix(vec3(0.62, 0.64, 0.68), BRIGHT, depth);
	vec3 scarlet = mix(vec3(0.6, 0.07, 0.055), RED, depth);
	o = over(vec4(mix(silver, scarlet, hot), 0.97 * lit), o);

	float half_step = 500.0 * per_rpm;
	float tick_k = floor(u / half_step + 0.5);

	bool major = mod(tick_k, 2.0) < 0.5;

	float tick_in = major ? 0.86 : 0.915;
	float tick_half = major ? 0.0085 : 0.005;
	float tick_on = step(1.0, tick_k) * step(tick_k * 500.0, rpm_max - 60.0) * step(u, SWEEP + 0.02);

	float tick = tick_on * ring(r, tick_in, 0.965, aq) * fill(abs(u - tick_k * half_step) * r - tick_half, aq);
	vec3 tick_colour = mix(tick_k * 500.0 >= redline_rpm - 1.0 ? RED : SILVER, BLACK, lit);
	o = over(vec4(tick_colour, 0.92 * tick), o);

	float edge = band * fill(abs(u - now_u) * r - 0.013, aq);
	o = over(vec4(mix(RED, BRIGHT, step(red_from, now_u)), edge), o);

	float temp_to = mix(ARC_FROM, ARC_TO, clamp(temp_frac, 0.0, 1.0));
	float temp_track = fill(arc_distance(q, u, ARC_FROM, ARC_TO) - ARC_HALF, aq);
	float temp_fill = fill(arc_distance(q, u, ARC_FROM, temp_to) - ARC_HALF, aq);

	o = over(vec4(vec3(0.0), 0.5 * temp_track), o);
	o = over(vec4(level_colour(temp_level, SILVER), temp_fill), o);

	float oil_from = TAU - ARC_TO;
	float oil_to = TAU - ARC_FROM;

	float oil_top = mix(oil_to, oil_from, clamp(oil_frac, 0.0, 1.0));
	float oil_track = fill(arc_distance(q, u, oil_from, oil_to) - ARC_HALF, aq);
	float oil_fill = fill(arc_distance(q, u, oil_top, oil_to) - ARC_HALF, aq);

	o = over(vec4(vec3(0.0), 0.5 * oil_track), o);
	o = over(vec4(level_colour(oil_level, SILVER), oil_fill), o);

	vec4 sensor = icon(p, 6, c + RADIUS * vec2(-0.335, 0.28), 0.16 * RADIUS, gx, gy);
	o = over(vec4(level_colour(temp_level, MUTED), sensor.a), o);

	vec4 oil = icon(p, 7, c + RADIUS * vec2(0.335, 0.28), 0.16 * RADIUS, gx, gy);
	o = over(vec4(level_colour(oil_level, MUTED), oil.a), o);

	if (r > 0.45 && r < 0.78) {
		for (int k = 1; k < 12; k++) {
			if (float(k) * 1000.0 > rpm_max - 500.0)
				break;

			vec2 at = c + RADIUS * NUMBER_R * around(float(k) * 1000.0 * per_rpm);
			vec4 n = glyph(p, k, at, vec2(0.08, 0.12) * RADIUS, gx, gy);
			o = over(vec4(float(k) * 1000.0 >= redline_rpm - 1.0 ? RED : BRIGHT, n.a), o);
		}
	}

	int digits = clamp(speed_digits, 0, 999);
	float count = digits >= 100 ? 3.0 : (digits >= 10 ? 2.0 : 1.0);
	for (int i = 0; i < 3; i++) {
		float place = pow(10.0, float(2 - i));
		bool shown = i == 2 || float(digits) >= place;

		int digit = int(mod(floor(float(digits) / place), 10.0));

		float across = (float(i) - 1.0 - (3.0 - count) * 0.5) * 0.18;
		vec4 g = glyph(p, digit, c + RADIUS * vec2(across, -0.285), vec2(0.186, 0.279) * RADIUS, gx, gy);
		o = over(vec4(BRIGHT, g.a * (shown ? 1.0 : 0.0)), o);
	}

	vec4 unit = sprite(p, c + RADIUS * vec2(-0.33, -0.0625), vec2(0.66, 0.165) * RADIUS, vec2(0.0, 1344.0), vec2(256.0, 64.0), gx, gy);
	o = over(vec4(MUTED, unit.a), o);

	vec4 caption = sprite(p, c + RADIUS * vec2(-0.392, 0.531), vec2(0.784, 0.098) * RADIUS, vec2(256.0, 1344.0), vec2(512.0, 64.0), gx, gy);
	o = over(vec4(MUTED, caption.a), o);

	vec2 box_at = c + RADIUS * vec2(0.0, 0.3);
	float box = sd_round_box(p - box_at, vec2(0.115 * RADIUS), 0.035 * RADIUS);
	o = over(vec4(BOX * (1.0 - 0.5 * gear_dim), fill(box, aa)), o);

	if (gear_second < 0) {
		vec4 g = glyph(p, gear_cell, box_at, vec2(0.13, 0.195) * RADIUS, gx, gy);
		o = over(vec4(BLACK, g.a), o);
	} else {
		vec4 first = glyph(p, gear_cell, box_at + RADIUS * vec2(-0.04, 0.0), vec2(0.087, 0.13) * RADIUS, gx, gy);
		vec4 second = glyph(p, gear_second, box_at + RADIUS * vec2(0.04, 0.0), vec2(0.087, 0.13) * RADIUS, gx, gy);
		o = over(vec4(BLACK, max(first.a, second.a)), o);
	}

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
			o = over(vec4(level == 1 ? AMBER : RED, s.a), o);
		}
	}

	COLOR = vec4(o.rgb * brightness, o.a);
}
