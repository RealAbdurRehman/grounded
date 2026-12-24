shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0);

uniform float width_m = 0.7;
uniform float far_width_per_m = 0.006;

uniform float strength : hint_range(0.0, 1.0) = 1.0;


void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 toward = CAMERA_POSITION_WORLD - foot;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
	float width = max(width_m, length(toward) * far_width_per_m);

	vec3 placed = foot + side * VERTEX.x * width + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(placed, 1.0);
}


void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float core = exp(-x * x * 32.0);
	float halo = exp(-x * x * 5.0) * (1.0 - x * x) * 0.34;
	float up = smoothstep(0.0, 0.05, UV.y) * (1.0 - smoothstep(0.3, 1.0, UV.y));

	ALBEDO = mix(tint.rgb, vec3(1.0), core * 0.45);
	ALPHA = clamp(core + halo, 0.0, 1.0) * up * strength;
}
