class_name WaterArea
extends MeshInstance3D

const CELL_M: float = 4.0
const DEEPEST_M: float = 30.0

@export var flow_speed_mps: float = 0.0

static var areas: Array[WaterArea] = []
static var flow_found: Vector3 = Vector3.ZERO

var _corners: PackedVector3Array = PackedVector3Array()

var _flows: PackedVector3Array = PackedVector3Array()
var _cells: Dictionary[Vector2i, Array] = { }

var _bounds: AABB = AABB()
var _flow_here: Vector3 = Vector3.ZERO


static func is_near(point: Vector3, reach_m: float) -> bool:
	for area in areas:
		if area._bounds.grow(reach_m).has_point(point):
			return true

	return false


static func level_at(point: Vector3) -> float:
	var level: float = -INF
	flow_found = Vector3.ZERO

	for area in areas:
		var height: float = area._height_at(point)
		if height > level:
			level = height
			flow_found = area._flow_here * area.flow_speed_mps

	return level


func _ready() -> void:
	_read_mesh()
	areas.append(self)


func _exit_tree() -> void:
	areas.erase(self)


func _read_mesh() -> void:
	if mesh == null:
		return

	var frame: Transform3D = global_transform

	for surface in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]

		var order := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			order = arrays[Mesh.ARRAY_INDEX]
		if order.is_empty():
			order = PackedInt32Array(range(points.size()))

		var uvs := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			uvs = arrays[Mesh.ARRAY_TEX_UV]

		for i in range(0, order.size() - 2, 3):
			var a: Vector3 = frame * points[order[i]]
			var b: Vector3 = frame * points[order[i + 1]]
			var c: Vector3 = frame * points[order[i + 2]]

			var downstream: Vector3 = Vector3.ZERO
			if not uvs.is_empty():
				downstream = _along_v(
					b - a,
					c - a,
					uvs[order[i + 1]] - uvs[order[i]],
					uvs[order[i + 2]] - uvs[order[i]],
				)

			_add_triangle(a, b, c, downstream)


func _along_v(side_b: Vector3, side_c: Vector3, uv_b: Vector2, uv_c: Vector2) -> Vector3:
	var area: float = uv_b.x * uv_c.y - uv_c.x * uv_b.y
	if is_zero_approx(area):
		return Vector3.ZERO

	var along: Vector3 = (side_c * uv_b.x - side_b * uv_c.x) / area
	along.y = 0.0

	return along.normalized()


func _add_triangle(a: Vector3, b: Vector3, c: Vector3, downstream: Vector3) -> void:
	var index: int = _flows.size()

	_corners.append(a)
	_corners.append(b)
	_corners.append(c)
	_flows.append(downstream)

	var low: Vector3 = a.min(b).min(c)
	var high: Vector3 = a.max(b).max(c)

	var box := AABB(low - Vector3(0.0, DEEPEST_M, 0.0), high - low + Vector3(0.0, DEEPEST_M, 0.0))
	_bounds = box if index == 0 else _bounds.merge(box)

	for x in range(floori(low.x / CELL_M), floori(high.x / CELL_M) + 1):
		for z in range(floori(low.z / CELL_M), floori(high.z / CELL_M) + 1):
			var cell := Vector2i(x, z)
			if not _cells.has(cell):
				_cells[cell] = []

			_cells[cell].append(index)


func _height_at(point: Vector3) -> float:
	var cell := Vector2i(floori(point.x / CELL_M), floori(point.z / CELL_M))
	if not _cells.has(cell):
		return -INF

	for index: int in _cells[cell]:
		var a: Vector3 = _corners[index * 3]
		var b: Vector3 = _corners[index * 3 + 1]
		var c: Vector3 = _corners[index * 3 + 2]

		var area: float = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if is_zero_approx(area):
			continue

		var u: float = ((b.z - c.z) * (point.x - c.x) + (c.x - b.x) * (point.z - c.z)) / area
		var v: float = ((c.z - a.z) * (point.x - c.x) + (a.x - c.x) * (point.z - c.z)) / area
		var w: float = 1.0 - u - v

		if u >= -0.001 and v >= -0.001 and w >= -0.001:
			_flow_here = _flows[index]

			return u * a.y + v * b.y + w * c.y

	return -INF
