shader_type canvas_item;
render_mode blend_disabled, unshaded;

const int SIZE = 128;
const float SCALE = 64.0;

uniform sampler2D source : filter_nearest, repeat_disable;

uniform int job = 0;
uniform int done = 1;

uniform int radix = 16;
uniform bool down = false;
uniform int cascade = -1;

uniform vec3 tile_m = vec3(37.0, 11.0, 3.5);
uniform float time = 0.0;

vec2 times(vec2 a, vec2 b) {
	return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

vec4 spectrum(ivec2 at) {
	ivec2 n = ivec2(at.x % SIZE, at.y);
	n -= ivec2(greaterThanEqual(n, ivec2(SIZE / 2))) * SIZE;

	vec2 k = vec2(n) * (6.2831853 / tile_m[at.x / SIZE]);
	float length_k = length(k);
	float angle = sqrt(9.81 * length_k + 0.000074 * length_k * length_k * length_k) * time;
	vec2 turn = vec2(cos(angle), sin(angle));

	vec4 start = texelFetch(source, at, 0);
	vec2 height = times(start.xy, vec2(turn.x, -turn.y)) + times(start.zw, turn);

	vec2 across = vec2(-height.y, height.x);
	vec2 slopes = across * k.x - height * k.y;

	return vec4(slopes, height) * SCALE;
}

vec4 butterfly(ivec2 at) {
	int first_of_tile = (at.x / SIZE) * SIZE;
	int along = down ? at.y : at.x - first_of_tile;
	int within = along % (done * radix);
	int from = (along / (done * radix)) * done + within % done;
	float angle = 6.2831853 * float(within) / float(done * radix);

	vec4 sum = vec4(0.0);

	for (int i = 0; i < radix; i++) {
		int pick = from + i * (SIZE / radix);
		vec4 value = texelFetch(source, down ? ivec2(at.x, pick) : ivec2(first_of_tile + pick, at.y), 0);
		vec2 turn = vec2(cos(angle * float(i)), sin(angle * float(i)));

		sum += vec4(times(turn, value.xy), times(turn, value.zw));
	}

	return sum;
}

void fragment() {
	if (cascade < 0) {
		ivec2 at = ivec2(UV * vec2(float(SIZE * 3), float(SIZE)));
		COLOR = job == 0 ? spectrum(at) : butterfly(at);
	} else {
		ivec2 at = ivec2(UV * float(SIZE)) + ivec2(cascade * SIZE, 0);
		COLOR = vec4(butterfly(at).xyz / SCALE, 1.0);
	}
}
