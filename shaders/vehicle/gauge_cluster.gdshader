shader_type spatial;
render_mode unshaded, cull_back, specular_disabled;

#include "res://shaders/common/display.gdshaderinc"

const float SWEEP = 2.2689;
const float TILE_HALF = 1.0667;

const int LAMPS = 8;

const vec3 PANEL = vec3(0.012, 0.013, 0.017);
const vec3 WHITE = vec3(0.8, 0.82, 0.85);

const vec3 BOX = vec3(0.92, 0.93, 0.95);
const vec3 BLACK = vec3(0.02, 0.02, 0.025);

const vec3 NEEDLE = vec3(0.74, 0.08, 0.06);

const vec3 AMBER = vec3(0.86, 0.52, 0.05);
const vec3 RED = vec3(0.8, 0.09, 0.07);

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D shape : filter_linear, repeat_disable;

uniform float aspect = 2.0;

uniform vec3 dial_left = vec3(0.5, 0.5, 0.4);
uniform vec3 dial_right = vec3(1.5, 0.5, 0.4);

uniform vec3 middle = vec3(1.0, 0.5, 0.4);

uniform float speed_max = 240.0;
uniform float rpm_max = 8000.0;

uniform float speed_needle = 0.0;
uniform float rpm_needle = 0.0;

uniform int speed_digits = 0;

uniform int gear_cell = 11;
uniform int gear_second = -1;

uniform float gear_dim = 0.0;

uniform float shift_light = 0.0;
uniform float shift_heat = 0.0;

uniform int lamp_count = 0;
uniform float lamp_cell[8];
uniform float lamp_level[8];

uniform float brightness = 0.9;


float sd_round_box(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p) - half_size + vec2(radius);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}


float sd_segment(vec2 p, vec2 a, vec2 b, out float h) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);

	return length(pa - ba * h);
}


vec4 sprite(vec2 p, vec2 at, vec2 size, vec2 cell_at, vec2 cell_size, vec2 gx, vec2 gy) {
	vec2 q = (p - at) / size;
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) 
		return vec4(0.0);

	vec2 uv = (cell_at + q * cell_size) / vec2(2048.0);
	vec2 scale = cell_size / size / vec2(2048.0);

	return textureGrad(atlas, uv, gx * scale, gy * scale);
}


vec4 glyph(vec2 p, int cell, vec2 centre, vec2 size, vec2 gx, vec2 gy) {
	return sprite(p, centre - size * 0.5, size, vec2(float(cell) * 128.0, 1024.0), vec2(128.0, 192.0), gx, gy);
}


vec4 icon(vec2 p, int cell, vec2 centre, float size, vec2 gx, vec2 gy) {
	return sprite(p, centre - vec2(size) * 0.5, vec2(size), vec2(float(cell) * 128.0, 1216.0), vec2(128.0), gx, gy);
}


vec3 lay(vec3 base, vec3 colour, float amount) {
	return mix(base, colour, clamp(amount, 0.0, 1.0));
}


vec3 dial(vec3 base, vec2 p, vec3 d, float value, float vmax, vec2 origin, float shift, vec2 gx, vec2 gy, float aa) {
	vec2 q = (p - d.xy) / d.z;
	vec2 t = q / (TILE_HALF * 2.0) + 0.5;

	if (t.x >= 0.0 && t.y >= 0.0 && t.x <= 1.0 && t.y <= 1.0) {
		vec2 uv = (origin + t * 1024.0) / 2048.0;
		vec2 k = vec2(1.0 / (TILE_HALF * 2.0) * 1024.0 / 2048.0) / d.z;

		vec4 ink = textureGrad(atlas, uv, gx * k, gy * k);
		base = ink.rgb + base * (1.0 - ink.a);
	}

	float aq0 = aa / d.z;
	float rim_r = length(q);

	vec3 shift_colour = mix(vec3(1.0, 0.62, 0.1), vec3(1.0, 0.14, 0.08), shift_heat);

	float shift_out = pow(clamp(1.0 - (rim_r - 1.0) / 0.16, 0.0, 1.0), 2.5) * step(1.0, rim_r);
	float shift_in = pow(clamp(1.0 - (1.0 - rim_r) / 0.14, 0.0, 1.0), 2.0) * step(rim_r, 1.0);

	float shift_line = 1.0 - smoothstep(-aq0, aq0, abs(rim_r - 0.985) - 0.016);
	base = lay(base, shift_colour, shift * 0.7 * (shift_out + 0.6 * shift_in));
	base = lay(base, mix(shift_colour, vec3(1.0, 0.92, 0.85), 0.35 * shift), shift * shift_line);

	float theta = mix(-SWEEP, SWEEP, clamp(value / vmax, -0.02, 1.03));
	vec2 dir = vec2(sin(theta), -cos(theta));
	float aq = aa / d.z;

	float h;
	float body = sd_segment(q, -dir * 0.12, dir * 0.9, h) - mix(0.034, 0.012, h);
	base = lay(base, NEEDLE, 1.0 - smoothstep(-aq, aq, body));

	float hub = length(q) - 0.095;
	vec3 cap = mix(vec3(0.05, 0.052, 0.06), vec3(0.14, 0.15, 0.17), smoothstep(0.095, -0.095, hub));
	base = lay(base, cap, 1.0 - smoothstep(-aq, aq, hub));
	base = lay(base, vec3(0.34, 0.36, 0.4), 1.0 - smoothstep(-aq, aq, abs(hub + 0.006) - 0.006));

	return base;
}


void fragment() {
	float inside = texture(shape, UV).a;
	ALPHA = inside;
	ALPHA_SCISSOR_THRESHOLD = 0.5;

	vec2 p = vec2(UV.x * aspect, UV.y);

	vec2 gx = dFdx(p);
	vec2 gy = dFdy(p);

	float aa = max(max(length(gx), length(gy)), 0.0005);

	vec3 col = PANEL;

	col = dial(col, p, dial_left, speed_needle, speed_max, vec2(0.0, 0.0), 0.0, gx, gy, aa);
	col = dial(col, p, dial_right, rpm_needle, rpm_max, vec2(1024.0, 0.0), shift_light, gx, gy, aa);

	float u = middle.z;
	vec2 m = middle.xy;

	int digits = clamp(speed_digits, 0, 999);
	float count = digits >= 100 ? 3.0 : (digits >= 10 ? 2.0 : 1.0);
	vec2 digit_size = vec2(0.305, 0.458) * u;
	for (int i = 0; i < 3; i++) {
		float place = pow(10.0, float(2 - i));
	
		bool shown = i == 2 || float(digits) >= place;
		int digit = int(mod(floor(float(digits) / place), 10.0));

		float across = (float(i) - 1.0 - (3.0 - count) * 0.5) * 0.258 * u;
		vec4 g = glyph(p, digit, m + vec2(across, -0.2 * u), digit_size, gx, gy);
		col = lay(col, WHITE, g.a * (shown ? 1.0 : 0.0));
	}

	vec4 unit = sprite(p, m + vec2(-0.22, 0.045) * u, vec2(0.44, 0.11) * u, vec2(0.0, 1344.0), vec2(256.0, 64.0), gx, gy);
	col = lay(col, vec3(0.5, 0.52, 0.56), unit.a);

	vec2 box_at = m + vec2(0.0, -0.8) * u;
	float box = sd_round_box(p - box_at, vec2(0.18 * u), 0.05 * u);

	vec3 box_colour = BOX * (1.0 - 0.5 * gear_dim);
	col = lay(col, box_colour, 1.0 - smoothstep(-aa, aa, box));

	if (gear_second < 0) {
		vec4 gear = glyph(p, gear_cell, box_at, vec2(0.237, 0.355) * u, gx, gy);
		col = lay(col, BLACK, gear.a);
	} else {
		vec4 first = glyph(p, gear_cell, box_at + vec2(-0.075, 0.0) * u, vec2(0.17, 0.255) * u, gx, gy);
		vec4 second = glyph(p, gear_second, box_at + vec2(0.075, 0.0) * u, vec2(0.17, 0.255) * u, gx, gy);
		col = lay(col, BLACK, max(first.a, second.a));
	}

	for (int i = 0; i < LAMPS; i++) {
		if (i >= lamp_count) break;

		int level = int(lamp_level[i] + 0.5);
		if (level <= 0) continue;

		float pitch = min(0.16, 0.9 / float(max(lamp_count - 1, 1))) * u;
		float x = (float(i) - float(lamp_count - 1) * 0.5) * pitch;
		vec4 s = icon(p, int(lamp_cell[i] + 0.5), m + vec2(x, 0.3 * u), 0.14 * u, gx, gy);
		col = lay(col, level == 1 ? AMBER : RED, s.a);
	}

	col *= brightness;
	col += (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;

	if (!OUTPUT_IS_SRGB) col = to_linear(col);

	ALBEDO = col;
}
