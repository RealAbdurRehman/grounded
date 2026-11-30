shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

#include "res://shaders/common/display.gdshaderinc"

uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 grime_color : source_color = vec3(0.13, 0.11, 0.09);
uniform vec3 primer_color : source_color = vec3(0.4, 0.4, 0.39);

uniform vec3 steel_color : source_color = vec3(0.66, 0.64, 0.6);
uniform vec3 crack_color : source_color = vec3(0.025, 0.022, 0.02);

uniform float bump_m = 0.003;

varying vec3 rest;
varying float wear;

void vertex() {
	rest = CUSTOM0.xyz;
	wear = 1.0 - COLOR.a;
}

void fragment() {
	if (wear < 0.03) {
		discard;
	}

	vec3 facing = abs(cross(dFdx(rest), dFdy(rest)));
	bool on_top = facing.y > max(facing.x, facing.z);

	vec2 at = rest.xy;
	if (on_top) at = rest.xz;
	 else if (facing.x > facing.z) at = rest.zy;
	

	vec2 stretch = on_top ? vec2(8.0, 0.35) : vec2(0.35, 8.0);

	vec3 broad = texture(grit, at * 0.8).rgb;
	vec3 middle = texture(grit, at * 2.3).rgb;
	vec3 fine = texture(grit, at * 6.0).rgb;

	float streak = texture(grit, at * stretch).r;

	float spots = smoothstep(0.35, 0.7, broad.r);
	float heavy = wear * mix(0.35, 1.0, spots);

	float chips = middle.r * 0.7 + fine.r * 0.3;
	float edge = 0.88 - heavy * 0.25;

	float primer = smoothstep(edge - 0.01, edge + 0.01, chips) * step(0.15, heavy);
	float steel = smoothstep(edge + 0.06, edge + 0.075, chips) * step(0.15, heavy);

	float scratch = smoothstep(0.72, 0.75, streak)
			* smoothstep(0.15, 0.7, heavy)
			* smoothstep(0.3, 0.55, middle.b);
	float crack = (1.0 - smoothstep(0.025, 0.1, middle.g))
			* smoothstep(0.25, 0.65, heavy)
			* smoothstep(0.42, 0.56, fine.r * 0.4 + broad.b * 0.6);

	float dirt = smoothstep(0.25, 0.75, middle.b * 0.45 + broad.b * 0.55) * heavy * 0.92;

	vec3 color = AS_SET(grime_color);

	float cover = dirt;
	float rough = 0.95;
	float metal = 0.0;

	color = mix(color, AS_SET(primer_color), primer);
	cover = max(cover, primer);
	rough = mix(rough, 0.7, primer);

	float bare = max(steel, scratch);
	color = mix(color, AS_SET(steel_color), bare);
	cover = max(cover, bare);
	rough = mix(rough, 0.25 + fine.r * 0.35, bare);
	metal = mix(metal, 0.75, bare);

	color = mix(color, AS_SET(crack_color), crack);
	cover = max(cover, crack);
	rough = mix(rough, 0.9, crack);
	metal *= 1.0 - crack;

	float height = (primer * 0.4 - crack + fine.b * cover * 0.3) * bump_m;
	vec3 across = dFdx(VERTEX);
	vec3 along = dFdy(VERTEX);

	vec3 first = cross(along, NORMAL);
	vec3 second = cross(NORMAL, across);

	float area = dot(across, first);
	vec3 slope = sign(area) * (dFdx(height) * first + dFdy(height) * second);
	NORMAL = normalize(abs(area) * NORMAL - slope);

	ALBEDO = color * (0.75 + fine.b * 0.5);
	ALPHA = cover;

	ROUGHNESS = rough;
	METALLIC = metal;

	if (!OUTPUT_IS_SRGB) {
		ALPHA = linear_alpha(ALBEDO, ALPHA);
		ALBEDO = to_linear(ALBEDO);
	}
}