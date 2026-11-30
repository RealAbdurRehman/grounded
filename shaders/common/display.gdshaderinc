const float BEHIND = 0.3;
const float SMOOTHEST = 0.089;

#define AS_SET(color) (OUTPUT_IS_SRGB ? (color) : to_srgb(color))

vec3 to_linear(vec3 color) {
	vec3 low = max(color, vec3(0.0));
	vec3 high = pow((low + vec3(0.055)) / 1.055, vec3(2.4));

	return mix(high, low / 12.92, step(low, vec3(0.04045)));
}

vec3 to_srgb(vec3 color) {
	vec3 low = max(color, vec3(0.0));
	vec3 high = 1.055 * pow(low, vec3(1.0 / 2.4)) - vec3(0.055);

	return mix(high, low * 12.92, step(low, vec3(0.0031308)));
}

float linear_alpha(vec3 color, float alpha) {
	float shade = dot(color, vec3(0.2126, 0.7152, 0.0722));
	if (abs(shade - BEHIND) < 0.08) return alpha;

	vec3 ends = to_linear(vec3(BEHIND, shade, mix(BEHIND, shade, alpha)));
	return clamp((ends.z - ends.x) / (ends.y - ends.x), 0.0, 1.0);
}
