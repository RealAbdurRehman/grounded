shader_type sky;

uniform vec3 backdrop : source_color = vec3(0.066, 0.074, 0.09);
uniform vec3 glow : source_color = vec3(0.2, 0.22, 0.25);

uniform vec3 studio_low : source_color = vec3(0.09, 0.09, 0.1);
uniform vec3 studio_high : source_color = vec3(0.36, 0.38, 0.42);


void sky() {
	float up = EYEDIR.y;

	if (AT_CUBEMAP_PASS) {
		float around = atan(EYEDIR.x, EYEDIR.z);
		float ceiling = smoothstep(0.8, 0.9, up);
		float strip = smoothstep(0.12, 0.18, up) * (1.0 - smoothstep(0.34, 0.4, up));
		float panels = smoothstep(0.35, 0.75, cos(around * 3.0 + 0.6));

		COLOR = mix(studio_low, studio_high, smoothstep(-0.1, 0.55, up));
		COLOR += vec3(2.4) * ceiling + vec3(1.3) * strip * panels;
	} else {
		float behind = max(dot(EYEDIR, normalize(vec3(0.08, -0.12, -1.0))), 0.0);

		COLOR = mix(backdrop, glow, pow(behind, 22.0));
	}
}
