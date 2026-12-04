mat3 turn(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);

	vec3 t = axis * (1.0 - c);

	return mat3(
		vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c)
	);
}
