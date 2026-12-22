@tool
class_name WaterArea
extends Node3D

const CELL_M: float = 4.0
const DEEPEST_M: float = 30.0

const MAP_M: float = 0.5

const OPEN_WATER_M: float = 150.0

const SPLITS: Array[int] = [32, 8, 4]

const NEAR_M: float = 9.0
const MIDDLE_M: float = 30.0
const MARGIN_M: float = 1.0

const CLEAR_COLOR := Vector3(0.03, 0.2, 0.22)
const CLEAR_GLOW := Vector3(0.08, 0.55, 0.45)

const CLEAR_UP := Vector3(0.14, 0.6, 0.58)
const CLEAR_DOWN := Vector3(0.025, 0.24, 0.28)

const CLEAR_CREST := Vector3(0.004, 0.045, 0.04)

const LEAST_TONE: float = 0.15
const MOST_TONE: float = 8.0

@export var shape: Mesh:
	set(value):
		shape = value
		_rebuild()

@export var flow_speed_mps: float = 0.0:
	set(value):
		flow_speed_mps = value
		restyle()

@export var wave_height: float = 1.0:
	set(value):
		wave_height = value
		restyle()

@export_range(0.0, 2.0, 0.05) var wind: float = 1.0:
	set(value):
		wind = value
		restyle()

@export_range(0.0, 2.0, 0.05) var ripple_scale: float = 0.65:
	set(value):
		ripple_scale = value
		restyle()

@export var murk: float = 1.0:
	set(value):
		murk = value
		restyle()

@export_color_no_alpha var color: Color = Color(0.03, 0.2, 0.22):
	set(value):
		color = value
		restyle()

static var areas: Array[WaterArea] = []
static var flow_found: Vector3 = Vector3.ZERO

static var _grids: Array[ArrayMesh] = []

var materials: Array[ShaderMaterial] = []

var map: ImageTexture
var map_origin: Vector2 = Vector2.ZERO
var map_size: Vector2 = Vector2.ONE
var map_level: float = 0.0

var _corners: PackedVector3Array = PackedVector3Array()

var _flows: PackedVector3Array = PackedVector3Array()
var _cells: Dictionary[Vector2i, Array] = { }

var _bounds: AABB = AABB()
var _flow_here: Vector3 = Vector3.ZERO

var _tiles: PackedVector2Array = PackedVector2Array()
var _layers: Array[MultiMesh] = []
var _nodes: Array[MultiMeshInstance3D] = []

var _assigned_at: Vector2 = Vector2(INF, INF)


static func is_near(point: Vector3, reach_m: float) -> bool:
	for area in areas:
		if area._bounds.grow(reach_m).has_point(point):
			return true

	return false


static func over(point: Vector3) -> WaterArea:
	var level: float = -INF
	var found: WaterArea = null

	for area in areas:
		var height: float = area._height_at(point)
		if height > level:
			level = height
			found = area

	return found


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
	set_notify_transform(Engine.is_editor_hint())
	_rebuild()


func _enter_tree() -> void:
	if not _corners.is_empty():
		_join()


func _exit_tree() -> void:
	areas.erase(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_rebuild.call_deferred()


func cover(list: Array[ShaderMaterial]) -> void:
	materials = list

	for i in range(_nodes.size()):
		_nodes[i].material_override = list[i]

	restyle()


func restyle() -> void:
	var still: bool = is_zero_approx(flow_speed_mps)
	var open: float = 1.0
	var mix_of_sizes := Vector3(0.45, 0.9, 1.0)
	if still:
		open = clampf(sqrt(sqrt(_bounds.size.x * _bounds.size.z) / OPEN_WATER_M), 0.25, 1.0)
		mix_of_sizes = Vector3(open * open, open, 1.0)

	var strength: Vector3 = mix_of_sizes * (wave_height * sqrt(wind))
	var ruffle: float = clampf(0.5 - (wind - 1.0) * 0.18 + (1.0 - open) * 0.1, 0.2, 0.8)

	for material in materials:
		material.set_shader_parameter("strength", strength)
		material.set_shader_parameter("ruffle", ruffle)
		material.set_shader_parameter("patchy", 1.0 if still else 0.4)
		material.set_shader_parameter("ripple_scale", ripple_scale)
		material.set_shader_parameter("flow_mps", flow_speed_mps)
		material.set_shader_parameter("absorption", absorption())
		material.set_shader_parameter("body_color", color)
		material.set_shader_parameter("glow_color", _toned(CLEAR_GLOW))
		material.set_shader_parameter("water_up", _toned(CLEAR_UP))
		material.set_shader_parameter("water_down", _toned(CLEAR_DOWN))
		material.set_shader_parameter("crest_color", CLEAR_CREST * tone())


func tone() -> Vector3:
	var shade := Vector3(color.r, color.g, color.b) / CLEAR_COLOR

	return shade.clamp(Vector3.ONE * LEAST_TONE, Vector3.ONE * MOST_TONE)


func absorption() -> Vector3:
	return WaterFx.ABSORPTION * murk / tone()


func _toned(base: Vector3) -> Color:
	var shade: Vector3 = tone()
	var spread: float = maxf(shade.x, maxf(shade.y, shade.z)) / minf(shade.x, minf(shade.y, shade.z))

	var shaded: Vector3 = (base * shade).clamp(Vector3.ZERO, Vector3.ONE)
	var grey: float = shaded.dot(Vector3(0.2126, 0.7152, 0.0722))
	var dull: float = clampf((spread - 1.0) * 0.05, 0.0, 0.5)

	shaded = shaded.lerp(Vector3.ONE * grey, dull) * (1.0 - dull * 0.5)

	return Color(shaded.x, shaded.y, shaded.z)


func follow(focus: Vector2) -> void:
	for material in materials:
		material.set_shader_parameter("lod_focus", focus)

	if focus.distance_to(_assigned_at) < MARGIN_M:
		return

	_assigned_at = focus

	var counts: Array[int] = [0, 0, 0]
	var span := Vector2(CELL_M, CELL_M)

	for tile in _tiles:
		var near: float = focus.distance_to(focus.clamp(tile, tile + span))
		var layer: int = 2
		if near < NEAR_M + MARGIN_M:
			layer = 0
		elif near < MIDDLE_M + MARGIN_M:
			layer = 1

		var place := Transform3D(Basis.IDENTITY, Vector3(tile.x, 0.0, tile.y))
		_layers[layer].set_instance_transform(counts[layer], place)
		counts[layer] += 1

	for i in range(_layers.size()):
		_layers[i].visible_instance_count = counts[i]


func _rebuild() -> void:
	if not is_inside_tree():
		return

	_clear()
	_read_shape()
	if _corners.is_empty():
		return

	_build_map()
	_build_layers()
	_join()


func _join() -> void:
	if not areas.has(self):
		areas.append(self)

	WaterFx.attach(self)


func _clear() -> void:
	areas.erase(self)

	for node in _nodes:
		node.queue_free()

	_nodes.clear()
	_layers.clear()
	materials = []

	_corners = PackedVector3Array()
	_flows = PackedVector3Array()
	_tiles = PackedVector2Array()
	_cells.clear()
	_bounds = AABB()
	_assigned_at = Vector2(INF, INF)


func _read_shape() -> void:
	if shape == null:
		return

	var frame: Transform3D = global_transform

	for surface in range(shape.get_surface_count()):
		var arrays: Array = shape.surface_get_arrays(surface)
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


func _build_map() -> void:
	var low := Vector2(
		floorf(_bounds.position.x / CELL_M),
		floorf(_bounds.position.z / CELL_M),
	) * CELL_M
	var high := Vector2(ceilf(_bounds.end.x / CELL_M), ceilf(_bounds.end.z / CELL_M)) * CELL_M

	var wide: int = int((high.x - low.x) / MAP_M) + 1
	var deep: int = int((high.y - low.y) / MAP_M) + 1

	map_level = _bounds.end.y
	map_origin = low - Vector2.ONE * MAP_M * 0.5
	map_size = Vector2(wide, deep) * MAP_M

	var heights := PackedFloat32Array()
	var flows := PackedVector2Array()
	heights.resize(wide * deep)
	flows.resize(wide * deep)

	for z in range(deep):
		for x in range(wide):
			var height: float = _height_at(Vector3(low.x + x * MAP_M, 0.0, low.y + z * MAP_M))
			var i: int = z * wide + x

			heights[i] = height - map_level if height > -INF else INF
			flows[i] = Vector2(_flow_here.x, _flow_here.z)

	var data := PackedFloat32Array()
	data.resize(wide * deep * 4)

	for z in range(deep):
		for x in range(wide):
			var i: int = z * wide + x
			var inside: bool = heights[i] != INF

			var ring: int = 3
			var from: int = i

			for dz in range(-2, 3):
				for dx in range(-2, 3):
					var nx: int = clampi(x + dx, 0, wide - 1)
					var nz: int = clampi(z + dz, 0, deep - 1)
					var other: int = nz * wide + nx
					if (heights[other] != INF) == inside:
						continue

					var reach: int = maxi(absi(dx), absi(dz))
					if reach < ring:
						ring = reach
						from = other

			var source: int = i if inside else from
			var level: float = heights[source] if heights[source] != INF else -DEEPEST_M
			var shore: float = -1.0
			if inside:
				shore = 0.0 if ring == 1 else (0.5 if ring == 2 else 1.0)

			data[i * 4] = level
			data[i * 4 + 1] = flows[source].x
			data[i * 4 + 2] = flows[source].y
			data[i * 4 + 3] = shore

	var image := Image.create_from_data(wide, deep, false, Image.FORMAT_RGBAF, data.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	map = ImageTexture.create_from_image(image)

	var per_cell: int = int(CELL_M / MAP_M)

	for cell: Vector2i in _cells:
		var first := Vector2i(
			cell.x * per_cell - int(low.x / MAP_M),
			cell.y * per_cell - int(low.y / MAP_M),
		)
		if _holds_water(heights, wide, deep, first, per_cell):
			_tiles.append(Vector2(cell) * CELL_M)


func _holds_water(
	heights: PackedFloat32Array,
	wide: int,
	deep: int,
	first: Vector2i,
	span: int,
) -> bool:
	for z in range(maxi(first.y, 0), mini(first.y + span + 1, deep)):
		for x in range(maxi(first.x, 0), mini(first.x + span + 1, wide)):
			if heights[z * wide + x] != INF:
				return true

	return false


func _build_layers() -> void:
	if _grids.is_empty():
		for splits in SPLITS:
			_grids.append(_grid(splits))

	var floor_y: float = minf(_bounds.end.y - 6.0, _bounds.position.y + DEEPEST_M - 2.0)
	var box := AABB(
		Vector3(map_origin.x, floor_y, map_origin.y),
		Vector3(map_size.x, _bounds.end.y + 2.0 - floor_y, map_size.y),
	)

	for i in range(SPLITS.size()):
		var tiles := MultiMesh.new()
		tiles.transform_format = MultiMesh.TRANSFORM_3D
		tiles.mesh = _grids[i]
		tiles.instance_count = _tiles.size()
		tiles.visible_instance_count = 0

		var layer := MultiMeshInstance3D.new()
		layer.multimesh = tiles
		layer.custom_aabb = box
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.top_level = true

		add_child(layer, false, Node.INTERNAL_MODE_BACK)
		_layers.append(tiles)
		_nodes.append(layer)


func _grid(splits: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	var step: float = CELL_M / float(splits)

	for z in range(splits + 1):
		for x in range(splits + 1):
			points.append(Vector3(x * step, 0.0, z * step))

	for z in range(splits):
		for x in range(splits):
			var a: int = z * (splits + 1) + x
			var d: int = a + splits + 1

			order.append_array([a, a + 1, d + 1, a, d + 1, d])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order

	var grid := ArrayMesh.new()
	grid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return grid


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
