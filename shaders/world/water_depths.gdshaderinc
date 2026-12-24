uniform vec3 absorption = vec3(0.42, 0.09, 0.07);
uniform vec3 water_up : source_color = vec3(0.14, 0.6, 0.58);
uniform vec3 water_down : source_color = vec3(0.025, 0.24, 0.28);

uniform vec3 sun_direction = vec3(0.45, 0.46, 0.77);
uniform float haze = 0.048;

bool is_sky(float depth) {
	return depth < 0.000001 || depth > 0.999999;
}

vec3 view_at(vec2 uv, float depth, mat4 inverse_projection) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
#else
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
#endif

	return view.xyz / view.w;
}

vec3 sun_below() {
	vec3 flat_part = vec3(sun_direction.x, 0.0, sun_direction.z) / 1.333;

	return vec3(flat_part.x, sqrt(1.0 - dot(flat_part, flat_part)), flat_part.z);
}

vec3 water_light(vec3 dir) {
	vec3 colour = mix(water_down, water_up, smoothstep(-0.35, 0.85, dir.y));
	float toward = max(dot(dir, sun_below()), 0.0);

	return colour + water_up * pow(toward, 10.0) * 0.8;
}

vec3 through_water(vec3 colour, float away, vec3 dir) {
	float thick = haze * absorption.g / 0.09;
	vec3 left = exp(-(absorption * 0.45 + thick) * away);

	return colour * left + water_light(dir) * (1.0 - exp(-thick * 1.6 * away));
}
