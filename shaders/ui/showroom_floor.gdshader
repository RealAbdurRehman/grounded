shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;

uniform vec3 pool : source_color = vec3(0.19, 0.2, 0.225);
uniform vec3 edge : source_color = vec3(0.066, 0.074, 0.09);
uniform vec3 ring : source_color = vec3(0.95, 0.76, 0.26);

uniform vec2 footprint = vec2(0.9, 2.1);

varying vec2 at;


void vertex() {
	at = VERTEX.xz;
}


void fragment() {
	float away = length(at);

	vec2 reach = abs(at) - (footprint - vec2(0.45));
	float outside = length(max(reach, 0.0)) + min(max(reach.x, reach.y), 0.0) - 0.45;
	float shadow = 1.0 - smoothstep(-0.4, 0.6, outside);

	float circle = 1.0 - smoothstep(0.008, 0.022, abs(away - 2.95));

	vec3 color = mix(pool, edge, smoothstep(1.5, 6.5, away));
	color = mix(color, ring, circle * 0.35);

	ALBEDO = color * (1.0 - 0.86 * shadow);
	ALPHA = 1.0 - smoothstep(3.2, 7.5, away);
}
