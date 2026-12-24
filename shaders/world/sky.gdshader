shader_type sky;

uniform vec3 top_color : source_color = vec3(0.2, 0.42, 0.76);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.8, 0.92);
uniform vec3 ground_color : source_color = vec3(0.42, 0.48, 0.55);

uniform float horizon_reach = 3.0;

uniform vec3 sun_tint : source_color = vec3(1.0, 0.86, 0.62);
uniform float sun_radius = 0.02;

uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;

uniform vec3 cloud_lit : source_color = vec3(1.0, 0.97, 0.93);
uniform vec3 cloud_dark : source_color = vec3(0.62, 0.69, 0.82);

uniform float cloud_edge = 0.3;
uniform float cloud_amount = 1.0;
uniform float cloud_scale = 0.2;

uniform float wisp_amount = 0.4;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const float SUN_SCALE = 0.55;
#else
const float SUN_SCALE = 1.0;
#endif

void sky() {
	float up = EYEDIR.y;
	float angle = acos(clamp(dot(EYEDIR, LIGHT0_DIRECTION), -1.0, 1.0));

	float rise = 1.0 - clamp(up, 0.0, 1.0);
	float haze = pow(rise, horizon_reach);
	vec3 color = mix(top_color, horizon_color, haze);

	float wide = exp(-angle * 2.2);
	color = mix(color, sun_tint, wide * haze * 0.45);

	float cover = 0.0;
	if (up > 0.0) {
		vec2 along = normalize(LIGHT0_DIRECTION.xz + vec2(1e-4));
		vec2 plane = EYEDIR.xz / (up + 0.12);
		vec2 at = vec2(dot(plane, along), dot(plane, vec2(-along.y, along.x))) * cloud_scale;
		vec3 map = texture(cloud_map, at).rgb;

		float seen = smoothstep(0.015, 0.2, up);
		float body = smoothstep(cloud_edge, cloud_edge + 0.26, map.r);
		vec3 cloud = mix(cloud_dark, cloud_lit, map.g);
		cloud += sun_tint * exp(-angle * 4.0) * (1.0 - body * 0.75) * 0.7;
		cloud = mix(horizon_color, cloud, 0.35 + 0.65 * seen);

		color = mix(color, cloud_lit, map.b * wisp_amount * seen);
		cover = body * cloud_amount * seen;
		color = mix(color, cloud, cover);
	}

	float tight = angle / SUN_SCALE;
	float corona = exp(-tight * 30.0) * 2.4 + exp(-angle * 10.0) * 0.45 + exp(-angle * 3.5) * 0.12;
	color += sun_tint * corona * (1.0 - cover * 0.5);

	if (!AT_CUBEMAP_PASS) {
		float disk = 1.0 - smoothstep(sun_radius * 0.5, sun_radius * 1.5, tight);
		color += mix(sun_tint, vec3(1.0), 0.5) * disk * 18.0 * (1.0 - cover * 0.9);
	}

	COLOR = mix(color, ground_color, smoothstep(0.0, -0.06, up));
}
