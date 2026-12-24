uniform sampler2D swell_map : filter_linear, repeat_enable;
uniform sampler2D waves : filter_linear, repeat_enable;
uniform sampler2D chop_map : filter_linear, repeat_enable;
uniform sampler2D gust_map : filter_linear, repeat_enable;

uniform sampler2D ripples : filter_linear, repeat_disable;

uniform sampler2D water_map : filter_linear, repeat_disable;
uniform vec2 map_origin;
uniform vec2 map_size = vec2(1.0);
uniform float map_level = 0.0;

uniform vec3 tile_m = vec3(37.0, 11.0, 3.5);
uniform vec3 tile_turn = vec3(0.0, -0.37, 0.61);
uniform vec2 wind_to = vec2(0.8, 0.6);

uniform float ripple_m = 36.0;
uniform vec2 ripple_origin = vec2(-10000.0);
uniform vec2 ripple_drift = vec2(0.0);

uniform float ripple_blend = 1.0;
uniform float ripple_scale = 0.65;
uniform float ripple_rise = 1.2;

uniform vec3 strength = vec3(1.0);
uniform float ruffle = 0.5;
uniform float patchy = 1.0;

uniform float flow_mps = 0.0;

float ripple_inside(vec2 at) {
	vec2 side = min(at, 1.0 - at);

	return step(0.0, min(side.x, side.y));
}

vec2 ripple_uv(vec2 at) {
	return (at - ripple_drift - ripple_origin) / ripple_m;
}

float ripple_height(vec2 at) {
	vec2 state = textureLod(ripples, at, 0.0).rg;

	return mix(state.g, state.r, ripple_blend) * ripple_scale;
}

vec3 wave_tile(sampler2D map, float size, float angle, vec2 at, vec2 flow, float cycle) {
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec2 uv = turn * at / size;
	vec3 seen;

	if (dot(flow, flow) < 0.0001) {
		seen = textureLod(map, uv, 0.0).rgb;
	} else {
		vec2 drift = turn * flow * (2.4 / size);
		float first = fract(cycle);
		float second = fract(cycle + 0.5);
		float share = 1.0 - abs(2.0 * first - 1.0);

		seen = textureLod(map, uv - drift * first, 0.0).rgb * share
				+ textureLod(map, uv - drift * second + vec2(0.37, 0.61), 0.0).rgb * (1.0 - share);
		seen /= sqrt(share * share + (1.0 - share) * (1.0 - share));
	}

	return vec3(seen.xy * turn, seen.z);
}

vec3 wave_weights(float rough) {
	return strength * mix(vec3(1.0), mix(vec3(1.0, 0.6, 0.25), vec3(1.0, 1.25, 1.5), rough), patchy);
}

float gust(vec2 at) {
	return textureLod(gust_map, at, 0.0).r;
}

vec2 warped(vec2 spot) {
	return spot + (vec2(gust(spot / 97.0), gust(spot.yx / 83.0 + 0.37)) - 0.5) * 1.6;
}

float rough_at(vec2 spot) {
	float breeze = gust((spot - wind_to * TIME * 1.3) / 67.0 + 0.7) * 0.65
			+ gust((spot - wind_to * TIME * 2.1) / 23.0) * 0.35;

	return smoothstep(ruffle - 0.09, ruffle + 0.09, breeze);
}

float beat_at(vec2 spot) {
	return TIME / 2.4 + gust(spot / 131.0) * 1.2;
}

float surface_height(vec2 spot) {
	vec4 water = textureLod(water_map, (spot - map_origin) / map_size, 0.0);
	vec2 flow = water.gb * flow_mps;
	vec2 at = warped(spot);
	float cycle = beat_at(spot);
	vec3 weight = wave_weights(rough_at(spot));

	float lift = wave_tile(swell_map, tile_m.x, tile_turn.x, at, flow, cycle).b * weight.x
			+ wave_tile(waves, tile_m.y, tile_turn.y, at, flow, cycle).b * weight.y
			+ wave_tile(chop_map, tile_m.z, tile_turn.z, at, flow, cycle).b * weight.z * 0.7;

	vec2 near = ripple_uv(spot);
	if (ripple_inside(near) > 0.0) {
		lift += ripple_height(near) * ripple_rise;
	}

	return map_level + water.r + lift * clamp(water.a, 0.0, 1.0);
}

float caustic_web(vec3 spot, float below, vec2 slant) {
	vec2 lit_at = spot.xz + slant * below;
	float first = textureLod(waves, lit_at / 4.0, 0.0).b;
	float second = textureLod(waves, lit_at / 2.9 + vec2(0.5), 0.0).b;
	float web = pow(1.0 - clamp(abs(first - second) * 26.0, 0.0, 1.0), 4.0);

	return (web - 0.2) * smoothstep(0.03, 0.25, below) * exp(-below * 0.3);
}
