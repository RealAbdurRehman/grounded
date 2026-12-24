shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 dark : source_color = vec4(0.06, 0.065, 0.075, 1.0);

uniform float width_m = 8.0;
uniform float square_m = 0.0;

uniform float strength : hint_range(0.0, 1.0) = 1.0;


float checker(vec2 at) {
	vec2 wide = fwidth(at) + 0.001;
	vec2 edge = 2.0 * (abs(fract((at - 0.5 * wide) * 0.5) - 0.5) - abs(fract((at + 0.5 * wide) * 0.5) - 0.5)) / wide;
	return 0.5 - 0.5 * edge.x * edge.y;
}


float inside(float away, float limit, float soft) {
	return 1.0 - smoothstep(limit - soft, limit + soft, away);
}


void vertex() {
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 toward = eye - VERTEX;
	VERTEX += normalize(toward) * min(length(toward) * 0.006, 0.08);
}


void fragment() {
	float away = abs(UV.y);
	float soft = fwidth(UV.y);
	float to_end = min(UV.x, width_m - UV.x);

	if (square_m > 0.0) {
		float board = inside(away, square_m, soft);
		float border = inside(away, square_m + 0.18, soft) - inside(away, square_m + 0.09, soft);
		vec2 squares = vec2(UV.x, UV.y + square_m) / square_m;

		ALBEDO = mix(tint.rgb, dark.rgb, checker(squares) * board);
		ALPHA = clamp(board + border, 0.0, 1.0) * 0.97;
	} else {
		float core = inside(away, 0.08, soft);
		float halo = exp(-away * away / 0.11) * 0.42 * (1.0 - smoothstep(0.55, 0.8, away));

		ALBEDO = tint.rgb;
		EMISSION = tint.rgb * 0.3;
		ALPHA = max(core * 0.92, halo) * smoothstep(0.0, 0.35, to_end);
	}

	ALPHA *= strength;
	ROUGHNESS = 0.85;
}
