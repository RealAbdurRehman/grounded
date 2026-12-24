shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, unshaded, fog_disabled;

#include "res://shaders/world/water_depths.gdshaderinc"
#include "res://shaders/world/water_shape.gdshaderinc"

uniform sampler2D screen_map : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;

uniform float surface_y = 0.0;
uniform float near_m = 0.05;

uniform float wobble = 0.012;
uniform float caustics = 3.0;
uniform float shafts = 1.8;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

void fragment() {
	vec3 ray = normalize(view_at(SCREEN_UV, 0.5, INV_PROJECTION_MATRIX));
	vec3 lens = (INV_VIEW_MATRIX * vec4(ray * (near_m / max(-ray.z, 0.01)), 1.0)).xyz;
	float waterline = abs(lens.y - surface_y) < 0.7 ? surface_height(lens.xz) : surface_y;
	if (lens.y > waterline) {
		discard;
	}

	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz);

	vec2 wide = SCREEN_UV * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	vec2 sway = texture(chop_map, wide * 0.5 + vec2(TIME * 0.045, TIME * 0.07)).rg
			+ texture(waves, wide * 0.42 - vec2(TIME * 0.02, TIME * 0.013)).rg;
	vec2 uv = clamp(SCREEN_UV + sway * wobble, vec2(0.001), vec2(0.999));

	float depth = textureLod(depth_map, uv, 0.0).r;
	bool open = is_sky(depth);
	vec3 seen = open ? ray * 200.0 : view_at(uv, depth, INV_PROJECTION_MATRIX);
	vec3 spot = (INV_VIEW_MATRIX * vec4(seen, 1.0)).xyz;
	float away = min(length(seen), 200.0);

	vec3 colour = textureLod(screen_map, uv, 0.0).rgb;
	float below = surface_y - spot.y;

	vec3 flat_normal = cross(dFdx(spot), dFdy(spot));
	if (!open && below > 0.03 && away < 40.0) {
		vec3 normal = normalize(flat_normal);
		normal *= dot(normal, spot - eye) > 0.0 ? -1.0 : 1.0;

		float web = caustic_web(spot, below, sun_direction.xz / max(sun_direction.y, 0.35));
		float reach = (1.0 - smoothstep(12.0, 30.0, away)) * clamp(normal.y * 0.8 + 0.2, 0.0, 1.0);
		colour *= 1.3 + caustics * web * reach;
	}

	float sunk = max(surface_y - eye.y, 0.0);
	float dim = exp(-sunk * 0.05);
	colour = through_water(colour, away, dir) * dim;

	float far = min(away, 14.0);
	float offset = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec2 slant = sun_direction.xz / max(sun_direction.y, 0.35);
	float beams = 0.0;

	for (int i = 0; i < 8; i++) {
		float along = (float(i) + offset) / 8.0 * far;
		vec3 at = eye + dir * along;
		float under = surface_y - at.y;
		if (under > 0.0) {
			float lift = textureLod(waves, (at.xz + slant * under) / 9.0, 0.0).b;
			beams += smoothstep(0.004, 0.028, lift) * exp(-under * 0.35 - along * 0.1);
		}
	}

	float toward = pow(max(dot(dir, sun_below()), 0.0), 3.0);
	colour += water_up * beams / 8.0 * (far / 14.0) * shafts * (0.45 + 1.6 * toward) * dim;

	vec2 middle = SCREEN_UV - 0.5;
	colour *= 1.0 - dot(middle, middle) * 0.35;

	float line = smoothstep(0.0, 0.0012, waterline - lens.y);
	ALBEDO = colour * mix(0.6, 1.0, line);
	ALPHA = 1.0;
}
