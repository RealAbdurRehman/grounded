vec3 in_box(vec3 at, int box) {
	vec3 from = at - box_center[box].xyz;

	return vec3(dot(from, box_x[box].xyz), dot(from, box_y[box].xyz), dot(from, box_z[box].xyz));
}
