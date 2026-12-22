class_name ShardMeshes
extends RefCounted

const OUTER: float = 0.0
const BROKEN: float = 0.5
const INNER: float = 1.0

const STRIP_STEPS: int = 7
const STRIP_WIDTH: float = 0.095

const STRIP_PROFILE: Array[Vector2] = [
	Vector2(-1.0, 0.22),
	Vector2(0.4, 0.22),
	Vector2(0.72, 0.85),
	Vector2(1.08, 0.7),
	Vector2(0.68, -0.16),
	Vector2(-1.0, -0.16),
]


class Form extends RefCounted:
	var mesh: ArrayMesh
	var height: float = 1.0

	var _points: PackedVector3Array = PackedVector3Array()
	var _normals: PackedVector3Array = PackedVector3Array()
	var _sides: PackedVector2Array = PackedVector2Array()


	func triangle(
		a: Vector3,
		b: Vector3,
		c: Vector3,
		na: Vector3,
		nb: Vector3,
		nc: Vector3,
		side: float,
	) -> void:
		if (c - a).cross(b - a).dot(na + nb + nc) < 0.0:
			_points.append_array([a, c, b])
			_normals.append_array([na, nc, nb])
		else:
			_points.append_array([a, b, c])
			_normals.append_array([na, nb, nc])

		for i in range(3):
			_sides.append(Vector2(side, 0.0))


	func flat(a: Vector3, b: Vector3, c: Vector3, outward: Vector3, side: float) -> void:
		var normal: Vector3 = (c - a).cross(b - a).normalized()
		if normal.dot(outward) < 0.0:
			normal = -normal

		triangle(a, b, c, normal, normal, normal, side)


	func finish() -> void:
		var lowest: float = INF
		var highest: float = -INF

		for point in _points:
			lowest = minf(lowest, point.y)
			highest = maxf(highest, point.y)

		var middle: float = (lowest + highest) * 0.5
		for i in range(_points.size()):
			_points[i].y -= middle

		height = highest - lowest

		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_TEX_UV] = _sides

		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


static func pebble(corners: int, random: RandomNumberGenerator) -> Form:
	var form := Form.new()

	var top := PackedVector3Array()
	var bottom := PackedVector3Array()

	for i in range(corners):
		var around: float = TAU * (float(i) + random.randf_range(0.2, 0.8)) / float(corners)
		var out := Vector3(cos(around), 0.0, sin(around)) * 0.56 * random.randf_range(0.72, 1.25)

		top.append(out * random.randf_range(0.55, 1.0) + Vector3.UP * random.randf_range(0.2, 0.42))
		bottom.append(
			out * random.randf_range(0.55, 1.0) + Vector3.DOWN * random.randf_range(0.2, 0.42),
		)

	for i in range(1, corners - 1):
		form.flat(top[0], top[i], top[i + 1], Vector3.UP, OUTER)
		form.flat(bottom[0], bottom[i], bottom[i + 1], Vector3.DOWN, OUTER)

	for i in range(corners):
		var j: int = (i + 1) % corners
		var outward: Vector3 = top[i] + top[j] + bottom[i] + bottom[j]

		form.flat(top[i], bottom[i], bottom[j], outward, OUTER)
		form.flat(top[i], bottom[j], top[j], outward, OUTER)

	form.finish()

	return form


static func sheet(
	corners: int,
	uneven: float,
	notches: float,
	bend: float,
	thick: float,
	random: RandomNumberGenerator,
) -> Form:
	var form := Form.new()

	var narrow: float = random.randf_range(0.5, 0.95)
	var curve := Vector3(
		random.randf_range(-bend, bend),
		random.randf_range(-bend, bend),
		random.randf_range(-bend, bend),
	)

	var rim := PackedVector2Array()

	for i in range(corners):
		var around: float = TAU * (float(i) + random.randf_range(0.15, 0.85)) / float(corners)
		var out: float = 0.55 * (1.0 + random.randf_range(-uneven, uneven))

		if random.randf() < notches:
			out *= random.randf_range(0.4, 0.65)

		rim.append(Vector2(cos(around), sin(around) * narrow) * out)

	var middle: Vector2 = Vector2.ZERO

	for i in range(corners):
		var j: int = (i + 1) % corners
		var near: Vector2 = rim[i] * 0.5
		var next: Vector2 = rim[j] * 0.5

		for face: float in [1.0, -1.0]:
			_patch(form, middle, near, next, curve, thick, face)
			_patch(form, near, rim[i], rim[j], curve, thick, face)
			_patch(form, near, rim[j], next, curve, thick, face)

		var top_a: Vector3 = _bent(rim[i], curve, thick * 0.5)
		var top_b: Vector3 = _bent(rim[j], curve, thick * 0.5)

		var low_a: Vector3 = _bent(rim[i], curve, -thick * 0.5)
		var low_b: Vector3 = _bent(rim[j], curve, -thick * 0.5)

		var middle_of_edge: Vector2 = rim[i] + rim[j]
		var outward := Vector3(middle_of_edge.x, 0.0, middle_of_edge.y)

		form.flat(top_a, low_a, low_b, outward, BROKEN)
		form.flat(top_a, low_b, top_b, outward, BROKEN)

	form.finish()

	return form


static func strip(random: RandomNumberGenerator) -> Form:
	var form := Form.new()

	var sideways: float = random.randf_range(-0.45, 0.45)
	var lift: float = random.randf_range(-0.35, 0.35)
	var twist: float = random.randf_range(-1.3, 1.3)

	var width: float = STRIP_WIDTH * random.randf_range(0.75, 1.3)

	var corners: int = STRIP_PROFILE.size()
	var rings: Array[PackedVector3Array] = []

	for s in range(STRIP_STEPS + 1):
		var along: float = float(s) / STRIP_STEPS - 0.5
		var frame := Basis(Vector3.RIGHT, twist * along)
		var center := Vector3(along, lift * along * along, sideways * along * along)

		var ring := PackedVector3Array()

		for corner in STRIP_PROFILE:
			var point: Vector3 = center + frame * (Vector3(0.0, corner.y, corner.x) * width)

			if s == 0:
				point.x += random.randf_range(0.0, 0.11)
			elif s == STRIP_STEPS:
				point.x -= random.randf_range(0.0, 0.11)

			ring.append(point)

		rings.append(ring)

	var outline := PackedVector2Array(STRIP_PROFILE)
	var turning: float = -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0

	for s in range(STRIP_STEPS):
		var frame := Basis(Vector3.RIGHT, twist * (float(s) + 0.5) / STRIP_STEPS - twist * 0.5)

		for i in range(corners):
			var j: int = (i + 1) % corners
			var run: Vector2 = STRIP_PROFILE[j] - STRIP_PROFILE[i]
			var outward: Vector3 = frame * Vector3(0.0, -run.x, run.y) * turning

			form.flat(rings[s][i], rings[s + 1][i], rings[s + 1][j], outward, OUTER)
			form.flat(rings[s][i], rings[s + 1][j], rings[s][j], outward, OUTER)

	var caps: PackedInt32Array = Geometry2D.triangulate_polygon(outline)

	for end: int in [0, STRIP_STEPS]:
		var outward: Vector3 = Vector3.LEFT if end == 0 else Vector3.RIGHT

		for i in range(0, caps.size(), 3):
			form.flat(
				rings[end][caps[i]],
				rings[end][caps[i + 1]],
				rings[end][caps[i + 2]],
				outward,
				BROKEN,
			)

	form.finish()

	return form


static func _patch(
	form: Form,
	a: Vector2,
	b: Vector2,
	c: Vector2,
	curve: Vector3,
	thick: float,
	face: float,
) -> void:
	var offset: float = thick * 0.5 * face

	form.triangle(
		_bent(a, curve, offset),
		_bent(b, curve, offset),
		_bent(c, curve, offset),
		_slope(a, curve) * face,
		_slope(b, curve) * face,
		_slope(c, curve) * face,
		OUTER if face > 0.0 else INNER,
	)


static func _bent(at: Vector2, curve: Vector3, offset: float) -> Vector3:
	var rise: float = curve.x * at.x * at.x + curve.y * at.y * at.y + curve.z * at.x * at.y

	return Vector3(at.x, rise + offset, at.y)


static func _slope(at: Vector2, curve: Vector3) -> Vector3:
	return Vector3(
		-(2.0 * curve.x * at.x + curve.z * at.y),
		1.0,
		-(2.0 * curve.y * at.y + curve.z * at.x),
	).normalized()
