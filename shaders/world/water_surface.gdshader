shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, unshaded;

uniform sampler2D screen_map : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;

uniform sampler2D swell_map : filter_linear, repeat_enable;
uniform sampler2D waves : filter_linear, repeat_enable;
uniform sampler2D chop_map : filter_linear, repeat_enable;
uniform sampler2D gust_map : filter_linear, repeat_enable;
uniform sampler2D ripples : filter_linear, repeat_disable;

uniform sampler2D water_map : filter_linear, repeat_disable;
uniform vec2 map_origin;
uniform vec2 map_size = vec2(1.0);
uniform float map_level = 0.0;

uniform vec2 lod_focus;
uniform float lod_snap = 0.0;
uniform vec2 lod_morph = vec2(1.0, 2.0);

uniform vec3 tile_m = vec3(37.0, 11.0, 3.5);
uniform vec3 tile_turn = vec3(0.0, -0.37, 0.61);
uniform vec2 wind_to = vec2(0.8, 0.6);
uniform float ripple_m = 36.0;
uniform float ripple_pixels = 384.0;
uniform vec2 ripple_origin = vec2(-10000.0);
uniform vec2 ripple_drift = vec2(0.0);
uniform float ripple_blend = 1.0;
uniform float ripple_scale = 0.65;

uniform vec3 strength = vec3(1.0);
uniform float ruffle = 0.5;
uniform float patchy = 1.0;
uniform float chop_m = 0.11;
uniform float ripple_rise = 1.2;
uniform float ripple_shine = 1.7;

uniform sampler2D froth_map : filter_linear_mipmap, repeat_enable;
uniform float flow_mps = 0.0;

uniform vec3 absorption = vec3(0.42, 0.09, 0.07);
uniform vec3 body_color : source_color = vec3(0.03, 0.2, 0.22);
uniform vec3 glow_color : source_color = vec3(0.08, 0.55, 0.45);
uniform vec3 foam_color : source_color = vec3(0.9, 0.94, 0.96);
uniform vec3 sun_direction = vec3(0.45, 0.46, 0.77);
uniform vec3 sun_light = vec3(2.0, 2.2, 2.45);
uniform vec3 sky_top : source_color = vec3(0.2, 0.42, 0.76);
uniform vec3 sky_horizon : source_color = vec3(0.7, 0.8, 0.92);
uniform float refraction = 0.09;
uniform float caustics = 0.9;

varying vec3 world;
varying vec2 base;
varying float crest;
varying vec2 swirl;
varying float ruffled;
varying float beat;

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

vec3 scene_at(vec2 uv, mat4 inverse_projection) {
	float depth = texture(depth_map, uv).r;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
#else
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
#endif

	return view.xyz / view.w;
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float away = distance(at.xz, lod_focus);
	vec2 spot = at.xz;

	if (lod_snap > 0.0) {
		float fold = smoothstep(lod_morph.x, lod_morph.y, away);
		spot = mix(at.xz, floor(at.xz / lod_snap + 0.5) * lod_snap, fold);
	}

	vec4 water = textureLod(water_map, (spot - map_origin) / map_size, 0.0);
	float shore = clamp(water.a, 0.0, 1.0);
	vec2 flow = water.gb * flow_mps;

	swirl = spot + (vec2(gust(spot / 97.0), gust(spot.yx / 83.0 + 0.37)) - 0.5) * 1.6;
	float breeze = gust((spot - wind_to * TIME * 1.3) / 67.0 + 0.7) * 0.65
			+ gust((spot - wind_to * TIME * 2.1) / 23.0) * 0.35;
	ruffled = smoothstep(ruffle - 0.09, ruffle + 0.09, breeze);
	beat = TIME / 2.4 + gust(spot / 131.0) * 1.2;

	float calm = 1.0 - smoothstep(32.0, 48.0, away) * 0.5;
	vec3 weight = wave_weights(ruffled);
	vec3 broad = wave_tile(swell_map, tile_m.x, tile_turn.x, swirl, flow, beat) * weight.x;
	broad += wave_tile(waves, tile_m.y, tile_turn.y, swirl, flow, beat)
			* weight.y * (1.0 - smoothstep(24.0, 40.0, away));

	vec3 all = broad;
	float close = 1.0 - smoothstep(6.0, 9.0, away);
	if (close > 0.0) {
		all += wave_tile(chop_map, tile_m.z, tile_turn.z, swirl, flow, beat) * weight.z * close * 0.7;
	}

	float lift = all.b * calm;
	vec2 shove = all.rg * calm * chop_m;

	vec2 near = ripple_uv(spot);
	if (ripple_inside(near) > 0.0) {
		float risen = ripple_height(near) * ripple_rise * (1.0 - smoothstep(22.0, 30.0, away));
		lift += risen;
		shove -= broad.rg * (calm * risen);
	}

	vec3 moved = vec3(spot.x + shove.x * shore, map_level + water.r + lift * shore, spot.y + shove.y * shore);
	if (water.a < -0.45) {
		moved.y -= 3.0;
	}

	VERTEX += moved - at;
	world = moved;
	base = spot;
	crest = lift * shore;
}

void fragment() {
	vec2 flow = texture(water_map, (base - map_origin) / map_size).gb * flow_mps;
	float away = length(VERTEX);

	vec3 weight = wave_weights(ruffled);
	vec3 broad = wave_tile(swell_map, tile_m.x, tile_turn.x, swirl, flow, beat)
			* weight.x * mix(1.0, 0.6, smoothstep(80.0, 260.0, away));
	broad += wave_tile(waves, tile_m.y, tile_turn.y, swirl, flow, beat)
			* weight.y * mix(1.0, 0.4, smoothstep(40.0, 180.0, away));

	vec2 slope = broad.rg;
	if (away < 60.0) {
		slope += wave_tile(chop_map, tile_m.z, tile_turn.z, swirl, flow, beat).rg
				* weight.z * (1.0 - smoothstep(14.0, 60.0, away));
	}
	slope *= 1.0 + clamp(broad.b * 9.0, -0.2, 0.35);

	vec2 at = ripple_uv(base);
	float wake = 0.0;
	float form = 0.0;
	float steep = 0.0;

	if (ripple_inside(at) > 0.0) {
		float step_uv = 1.0 / ripple_pixels;
		float span = 2.0 * ripple_m * step_uv;

		vec2 ripple_slope = vec2(
				ripple_height(at + vec2(step_uv, 0.0)) - ripple_height(at - vec2(step_uv, 0.0)),
				ripple_height(at + vec2(0.0, step_uv)) - ripple_height(at - vec2(0.0, step_uv))) / span;

		wake = texture(ripples, at).b;
		float risen = ripple_height(at);
		float swell = abs(risen);
		float stirred = max(smoothstep(0.05, 0.6, wake), min(length(ripple_slope) * 9.0 + swell * 40.0, 1.0));
		slope *= 1.0 - 0.25 * stirred;
		slope += ripple_slope * ripple_shine;

		float churned = max(smoothstep(0.02, 0.45, wake), stirred * 0.45);
		if (churned > 0.01 && away < 45.0) {
			vec2 boil = base - ripple_drift;
			slope += (texture(chop_map, boil / 1.9 + vec2(TIME * 0.09, 0.0)).rg
					+ texture(chop_map, boil.yx / 1.15 - vec2(0.0, TIME * 0.13)).rg) * churned * 0.75;
		}

		vec2 sunward = normalize(sun_direction.xz + vec2(0.0001));
		form = clamp(-dot(ripple_slope, sunward) * 1.9 + risen * 4.5, -0.3, 0.55);
		steep = clamp(length(ripple_slope) - 0.08, 0.0, 0.3);
	}

	vec3 up = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 level = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 normal = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	normal = normalize(mix(level, normal, clamp(abs(dot(level, VIEW)) * 2.5 + 0.35, 0.0, 1.0)));
	vec3 bend = (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz;

	vec3 behind = scene_at(SCREEN_UV, INV_PROJECTION_MATRIX);

	if (!FRONT_FACING) {
		float cosine = abs(dot(normal, VIEW));
		float window = smoothstep(0.60, 0.72, cosine);
		vec3 sky = texture(screen_map, SCREEN_UV + bend.xy * 0.04).rgb * vec3(0.65, 0.92, 0.95);

		float shimmer = clamp(1.0 + dot(slope, vec2(2.4, 1.7)), 0.55, 1.8);

		ALBEDO = mix(body_color * shimmer, sky, window);
		ALPHA = 1.0;
	} else {
		float straight = max(length(behind) - away, 0.0);

		vec2 bent_uv = SCREEN_UV + bend.xy * refraction * clamp(straight, 0.0, 1.0) / max(away * 0.12, 1.0);
		vec3 seen = scene_at(bent_uv, INV_PROJECTION_MATRIX);
		if (seen.z > VERTEX.z) {
			bent_uv = SCREEN_UV;
			seen = behind;
		}

		float path = max(length(seen) - away, 0.0);
		vec3 bed = (INV_VIEW_MATRIX * vec4(seen, 1.0)).xyz;
		float below = max(world.y - bed.y, 0.0);

		float light = 1.0;

		if (below > 0.02 && below < 4.0 && away < 35.0) {
			vec2 lit_at = bed.xz + vec2(0.3, 0.2) * below;
			float first = texture(waves, lit_at / 3.0).b;
			float second = texture(waves, lit_at / 2.2 + vec2(0.5)).b;
			float web = pow(1.0 - clamp(abs(first - second) * 36.0, 0.0, 1.0), 5.0);

			light += caustics * (web - 0.2) * smoothstep(0.02, 0.2, below) * exp(-below * 0.7);
		}

		vec3 through = exp(-absorption * (path + below * 0.5));
		vec3 inner = texture(screen_map, bent_uv).rgb * light * through + body_color * (1.0 - through);
		inner += vec3(0.004, 0.045, 0.04) * clamp(crest * 8.0 - 0.2, 0.0, 1.0);

		float facing = clamp(dot(normal, VIEW), 0.0, 1.0);
		float mirror = 0.02 + 0.98 * pow(1.0 - facing, 5.0);

		vec3 bounce = reflect(-VIEW, normalize(mix(level, normal, 0.3)));
		vec3 reflected = vec3(0.0);
		float hit = 0.0;
		vec3 probe = VERTEX;
		float stride = 0.8;
		float upward = (INV_VIEW_MATRIX * vec4(bounce, 0.0)).y;
		int steps = mirror > 0.045 && upward < 0.42 && away < 70.0 ? 7 : 0;

		for (int i = 0; i < steps; i++) {
			probe += bounce * stride;

			vec4 clip = PROJECTION_MATRIX * vec4(probe, 1.0);
			if (clip.w <= 0.0) {
				break;
			}

			vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
			if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
				break;
			}

			float depth = textureLod(depth_map, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			depth = depth * 2.0 - 1.0;
#endif
			float past = (INV_PROJECTION_MATRIX[2][2] * depth + INV_PROJECTION_MATRIX[3][2])
					/ (INV_PROJECTION_MATRIX[2][3] * depth + INV_PROJECTION_MATRIX[3][3]) - probe.z;
			if (past > 0.0 && past < stride * 1.5 + 0.4) {
				vec2 side = min(uv, 1.0 - uv);
				hit = smoothstep(0.0, 0.08, min(side.x, side.y));
				reflected = textureLod(screen_map, uv, 0.0).rgb;
				break;
			}

			stride *= 1.65;
		}

		if (hit <= 0.0 && mirror > 0.07 && away > 8.0) {
			vec4 clip = PROJECTION_MATRIX * vec4(reflect(-VIEW, normalize(mix(level, normal, 0.55))), 0.0);
			vec2 uv = clip.xy / max(clip.w, 0.0001) * 0.5 + 0.5;

			if (clip.w > 0.0 && uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
				float depth = textureLod(depth_map, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
				depth = depth * 2.0 - 1.0;
#endif
				float there = (INV_PROJECTION_MATRIX[2][2] * depth + INV_PROJECTION_MATRIX[3][2])
						/ (INV_PROJECTION_MATRIX[2][3] * depth + INV_PROJECTION_MATRIX[3][3]);

				if (there < VERTEX.z - 12.0) {
					vec2 side = min(uv, 1.0 - uv);
					hit = smoothstep(0.0, 0.07, min(side.x, side.y)) * 0.55;
					reflected = textureLod(screen_map, uv, 0.0).rgb;
				}
			}
		}

		float shore = 1.0 - smoothstep(0.0, 0.06, below);
		float foam = 0.0;

		if (wake > 0.03 || shore > 0.0) {
			vec2 carried = base - ripple_drift + slope * 0.08 + vec2(0.9, 0.6) * crest;
			float cells = texture(froth_map, carried * 0.62 + vec2(TIME * 0.011, 0.0)).r;
			float fine_cells = texture(froth_map, carried * 1.9 - vec2(0.0, TIME * 0.023)).r;
			float lace = cells * 0.55 + fine_cells * 0.45;

			float churn = smoothstep(0.82 - wake * 0.8, 1.08 - wake * 0.65, lace) * min(wake * 3.0, 0.9);
			float lapping = mix(0.1, 0.22, clamp(flow_mps, 0.0, 1.0));

			foam = clamp(churn + shore * smoothstep(0.35, 0.8, lace) * lapping, 0.0, 1.0);
		}

		vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 face = normalize((INV_VIEW_MATRIX * vec4(normal, 0.0)).xyz);

		float climb = asin(clamp(reflect(-eye, face).y, 0.0, 1.0)) / 1.5708;
		vec3 sky = mix(sky_horizon, sky_top, 1.0 - pow(1.0 - climb, 9.0)) * 0.92;

		float rough = mix(mix(0.115, 0.15, ruffled), 0.3, smoothstep(10.0, 120.0, away));
		float spread = rough * rough * rough * rough;
		vec3 halfway = normalize(eye + sun_direction);
		float aligned = max(dot(face, halfway), 0.0);
		float lobe = aligned * aligned * (spread - 1.0) + 1.0;
		float shine = 0.02 + 0.98 * pow(1.0 - max(dot(eye, halfway), 0.0), 5.0);
		float glint = min(spread / (lobe * lobe) * shine / (4.0 * max(dot(face, eye), 0.08)), 2.5);

		float toward = max(dot(-normalize(eye.xz + vec2(0.0001)), normalize(sun_direction.xz + vec2(0.0001))), 0.0);
		float thin = clamp(crest * 4.5 + dot(face.xz, eye.xz) * 0.8, 0.0, 1.0);
		inner += glow_color * (thin * thin * (0.12 + 0.5 * toward * toward));

		float sparkle = pow(aligned, 1400.0) * 9.0 * (1.0 - smoothstep(20.0, 90.0, away));

		vec3 water = mix(inner, mix(sky, reflected, hit), mirror * 0.9) + sun_light * (glint + sparkle * shine * 6.0);
		water *= 1.0 + form * 0.6;
		water += sky_horizon * steep * 0.1;
		vec3 froth = foam_color * (sun_light * max(dot(face, sun_direction), 0.0) * 0.5 + sky_top * 0.7 + sky_horizon * 0.15);

		float edge = smoothstep(0.0, 0.035, below);
		vec3 clear = edge < 1.0 ? texture(screen_map, SCREEN_UV).rgb : vec3(0.0);

		ALBEDO = mix(clear, mix(water, froth, foam), edge);
		ALPHA = 1.0;
	}
}
