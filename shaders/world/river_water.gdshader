shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;

uniform vec3 deep_color : source_color = vec3(0.04, 0.18, 0.26);
uniform vec3 shallow_color : source_color = vec3(0.18, 0.4, 0.4);
uniform vec3 foam_color : source_color = vec3(0.88, 0.93, 0.95);

uniform float clarity : hint_range(0.0, 1.0) = 0.55;
uniform float ripple_m = 7.0;
uniform float ripple_speed = 0.025;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.45;
uniform float foam_width : hint_range(0.0, 0.3) = 0.14;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_a = world.xz / ripple_m + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.6);
	vec2 uv_b = world.xz / (ripple_m * 1.9) - vec2(TIME * ripple_speed * 0.7, -TIME * ripple_speed * 0.4);

	vec3 sample_a = texture(ripples, uv_a).rgb;
	vec3 sample_b = texture(ripples, uv_b).rgb;
	vec3 wave = normalize(sample_a + sample_b - 1.0);

	NORMAL_MAP = wave * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = ripple_strength;

	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);

	float across = min(UV.x, 1.0 - UV.x);
	float edge = smoothstep(0.0, 0.06, across);
	float churn = (sample_a.r + sample_b.r) * 0.5 - 0.5;
	float foam = smoothstep(foam_width, 0.02, across - churn * 0.12) * smoothstep(0.0, 0.05, across);

	vec3 water = mix(shallow_color, deep_color, smoothstep(0.02, 0.35, across) * (0.55 + 0.45 * fresnel));

	ALBEDO = mix(water, foam_color, foam * 0.8);
	ALPHA = max(mix(clarity, 0.96, fresnel) * edge, foam * 0.85 * edge);
	ROUGHNESS = mix(0.04, 0.5, foam);
	METALLIC = 0.0;
	SPECULAR = 0.55;
}
