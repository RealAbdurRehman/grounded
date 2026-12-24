class_name GrassField
extends Node3D

const SHADER: Shader = preload("res://shaders/world/grass.gdshader")
const RECEIVERS: StringName = &"rut_receivers"

const TILE_M: float = 8.0
const MOVE_M: float = 2.0

const NEAR_BLADES: int = 8
const FAR_BLADES: int = 4
const FAR_SHARE: float = 0.34

const CARS: int = 8
const BENT: Array[Vector2] = [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(-0.7, 0.55), Vector2(0.0, 1.0)]
const FLAT: Array[Vector2] = [Vector2(-1.3, 0.0), Vector2(1.3, 0.0), Vector2(0.0, 1.0)]

const ROAD_CELL_M: float = 0.75
const ROAD_STEP_M: float = 1.4

const WATER_CELL_M: float = 2.0
const NO_WATER: float = -1000.0

const TERRAIN_PARAMS: Array[StringName] = [
	&"_height_maps",
	&"_control_maps",
	&"_color_maps",
	&"_texture_array_albedo",
	&"_texture_color_array",
	&"_texture_uv_scale_array",
	&"_region_map",
	&"_region_map_size",
	&"_region_size",
	&"_region_texel_size",
	&"_vertex_spacing",
	&"macro_variation1",
	&"macro_variation2",
	&"noise_texture",
]

@export var cover: Dictionary[String, float] = { "grass": 1.0, "grass green": 1.0 }

@export var height_m: float = 0.15
@export var blade_m: float = 0.009
@export var spacing_m: float = 0.27

@export var near_m: float = 11.0
@export var reach_m: float = 32.0

@export var tip_tint: Vector3 = Vector3(1.16, 1.2, 0.92)
@export var dry_tint: Vector3 = Vector3(2.0, 1.65, 0.7)
@export var dry_share: float = 0.2

@export var reeds_m: float = 0.0
@export var wade_m: float = 0.1

var _material: ShaderMaterial = ShaderMaterial.new()

var _near: MultiMesh
var _far: MultiMesh

var _tiles: Array[MultiMeshInstance3D] = []
var _bounds: Dictionary[Vector2i, AABB] = { }

var _terrain: Node3D
var _placed_from: Vector3 = Vector3.INF


func _ready() -> void:
	set_process(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(RECEIVERS)
	await get_tree().process_frame

	var found: Array[Node] = get_parent().find_children("*", SurfaceType.TERRAIN_CLASS, true, false)
	if found.is_empty():
		return

	_terrain = found[0]

	_copy_terrain()
	_send_style()
	_bake_roads()
	_bake_water()
	_make_tiles()

	set_process(true)


func show_ruts(heights: Texture2DArray, slots: Texture2DArray) -> void:
	_material.set_shader_parameter("ruts", true)
	_material.set_shader_parameter("rut_heights", heights)
	_material.set_shader_parameter("rut_slots", slots)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return

	var eye: Vector3 = camera.global_position
	if eye.distance_to(_placed_from) > MOVE_M:
		_placed_from = eye
		_place(eye)

	_send_cars(eye)


func _copy_terrain() -> void:
	_material.shader = SHADER

	var source: RID = _terrain.material.get_material_rid()

	for id in TERRAIN_PARAMS:
		var value: Variant = RenderingServer.material_get_param(source, id)
		if value != null:
			RenderingServer.material_set_param(_material.get_rid(), id, value)


func _send_style() -> void:
	var density := PackedFloat32Array()
	density.resize(32)

	var textures: Array = _terrain.assets.texture_list
	for i in range(mini(textures.size(), 32)):
		density[i] = cover.get(String(textures[i].name).to_lower(), 0.0)

	_material.set_shader_parameter("density", density)
	_material.set_shader_parameter("spacing_m", spacing_m)
	_material.set_shader_parameter("height_m", height_m)
	_material.set_shader_parameter("blade_m", blade_m)
	_material.set_shader_parameter("near_m", near_m)
	_material.set_shader_parameter("reach_m", reach_m)
	_material.set_shader_parameter("far_blades", float(FAR_BLADES))
	_material.set_shader_parameter("far_share", FAR_SHARE)
	_material.set_shader_parameter("tip_tint", tip_tint)
	_material.set_shader_parameter("dry_tint", dry_tint)
	_material.set_shader_parameter("dry_share", dry_share)
	_material.set_shader_parameter("reeds_m", reeds_m)
	_material.set_shader_parameter("wade_m", wade_m)


func _bake_roads() -> void:
	var roads: Node = get_parent().get_node_or_null("Roads")
	if roads == null:
		return

	var points := PackedVector3Array()
	for node: MeshInstance3D in roads.find_children("*", "MeshInstance3D", true, false):
		var faces: PackedVector3Array = node.global_transform * node.mesh.get_faces()

		for i in range(0, faces.size(), 3):
			var a: Vector3 = faces[i]
			var b: Vector3 = faces[i + 1]
			var c: Vector3 = faces[i + 2]

			if a.distance_squared_to(b) < b.distance_squared_to(c):
				var kept: Vector3 = a
				a = b
				b = c
				c = kept

			if a.distance_squared_to(b) < c.distance_squared_to(a):
				var kept: Vector3 = b
				b = a
				a = c
				c = kept

			var height: float = (b - a).cross(c - a).length() / maxf(a.distance_to(b), 0.001)
			var rows: int = maxi(ceili(height / ROAD_STEP_M), 1)

			for row in range(rows + 1):
				var from: Vector3 = a.lerp(c, float(row) / rows)
				var to: Vector3 = b.lerp(c, float(row) / rows)
				var steps: int = maxi(ceili(from.distance_to(to) / ROAD_STEP_M), 1)

				for step in range(steps + 1):
					points.append(from.lerp(to, float(step) / steps))

	if points.is_empty():
		return

	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point in points:
		low = low.min(Vector2(point.x, point.z))
		high = high.max(Vector2(point.x, point.z))

	low -= Vector2.ONE * ROAD_CELL_M * 3.0
	high += Vector2.ONE * ROAD_CELL_M * 3.0

	var size := Vector2i(((high - low) / ROAD_CELL_M).ceil())
	var mask := PackedByteArray()
	var seen := PackedByteArray()
	mask.resize(size.x * size.y)
	seen.resize(size.x * size.y)

	for point in points:
		var cell := Vector2i((Vector2(point.x, point.z) - low) / ROAD_CELL_M)
		var k: int = cell.y * size.x + cell.x
		if seen[k]:
			continue

		seen[k] = 1

		for z in range(-1, 2):
			for x in range(-1, 2):
				mask[k + z * size.x + x] = 255

	var image: Image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, mask)

	_material.set_shader_parameter("roads", true)
	_material.set_shader_parameter("road_mask", ImageTexture.create_from_image(image))
	_material.set_shader_parameter("road_rect", Vector4(low.x, low.y, size.x * ROAD_CELL_M, size.y * ROAD_CELL_M))


func _bake_water() -> void:
	if WaterArea.areas.is_empty():
		return

	var whole := Rect2(WaterArea.areas[0].map_origin, WaterArea.areas[0].map_size)
	for area in WaterArea.areas:
		whole = whole.merge(Rect2(area.map_origin, area.map_size))

	whole = whole.grow(WATER_CELL_M * 2.0)

	var size := Vector2i((whole.size / WATER_CELL_M).ceil())
	var levels := PackedFloat32Array()
	levels.resize(size.x * size.y)
	levels.fill(NO_WATER)

	for area in WaterArea.areas:
		var from := Vector2i((area.map_origin - whole.position) / WATER_CELL_M)
		var to := Vector2i((area.map_origin + area.map_size - whole.position) / WATER_CELL_M)

		for z in range(from.y, mini(to.y + 1, size.y)):
			for x in range(from.x, mini(to.x + 1, size.x)):
				var at: Vector2 = whole.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * WATER_CELL_M
				var level: float = WaterArea.level_at(Vector3(at.x, 0.0, at.y))
				if level > -INF:
					levels[z * size.x + x] = level

	var image: Image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, levels.to_byte_array())
	var covered := Vector2(size) * WATER_CELL_M

	_material.set_shader_parameter("water", true)
	_material.set_shader_parameter("water_levels", ImageTexture.create_from_image(image))
	_material.set_shader_parameter("water_rect", Vector4(whole.position.x, whole.position.y, covered.x, covered.y))


func _make_tiles() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7

	var across: int = int(TILE_M / spacing_m)
	var step: float = TILE_M / across
	var spots: Array[Vector2] = []

	for z in range(across):
		for x in range(across):
			spots.append(Vector2(x + 0.5, z + 0.5) * step)

	for i in range(spots.size() - 1, 0, -1):
		var j: int = random.randi_range(0, i)
		var kept: Vector2 = spots[i]
		spots[i] = spots[j]
		spots[j] = kept

	var blades: Array[Dictionary] = _blades(random)

	_near = _field(spots, spots.size(), _clump(blades, NEAR_BLADES, true))
	_far = _field(spots, int(spots.size() * FAR_SHARE), _clump(blades, FAR_BLADES, false))

	var wide: int = ceili((reach_m + TILE_M) / TILE_M)

	for i in range((wide * 2 + 1) * (wide * 2 + 1)):
		var tile := MultiMeshInstance3D.new()
		tile.material_override = _material
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		tile.visible = false
		add_child(tile)
		_tiles.append(tile)


func _field(spots: Array[Vector2], count: int, mesh: ArrayMesh) -> MultiMesh:
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = mesh
	field.instance_count = count

	for i in range(count):
		var spot: Vector2 = spots[i]
		field.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.y)))
		field.set_instance_custom_data(i, Color(float(i) / spots.size(), 0.0, 0.0, 0.0))

	return field


func _blades(random: RandomNumberGenerator) -> Array[Dictionary]:
	var blades: Array[Dictionary] = []

	for i in range(NEAR_BLADES):
		var angle: float = TAU * (i * 0.618034 + random.randf() * 0.12)
		var out := Vector2(cos(angle), sin(angle))
		var spread: float = sqrt(random.randf()) * spacing_m * 0.6

		blades.append({
			"base": out * spread,
			"face": out.rotated(random.randf_range(-0.9, 0.9)),
			"lean": out * random.randf_range(0.12, 0.6),
			"height": random.randf_range(0.6, 1.0),
		})

	return blades


func _clump(blades: Array[Dictionary], count: int, bent: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()

	var leans := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()

	for i in range(count):
		var blade: Dictionary = blades[i]
		var first: int = points.size()

		for corner: Vector2 in BENT if bent else FLAT:
			var side: float = corner.x
			var h: float = corner.y

			var base: Vector2 = blade["base"]
			var face: Vector2 = blade["face"]
			var lean: Vector2 = blade["lean"]

			var droop: float = 1.0 - 0.18 * h * h * lean.length()

			points.append(Vector3(base.x, h * float(blade["height"]) * droop, base.y))
			normals.append(Vector3(face.x, 0.0, face.y))
			uvs.append(Vector2(side, h))
			leans.append(lean * h * h)
			colors.append(Color(0.0, float(i) / 255.0, 0.0))

		order.append_array([first, first + 1, first + 2])
		if bent:
			order.append_array([first + 1, first + 3, first + 2])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = leans
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = order

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return mesh


func _place(eye: Vector3) -> void:
	var wide: int = ceili((reach_m + TILE_M) / TILE_M)
	var middle := Vector2i((Vector2(eye.x, eye.z) / TILE_M).floor())
	var here := Vector2(eye.x, eye.z)

	var used: int = 0

	for z in range(-wide, wide + 1):
		for x in range(-wide, wide + 1):
			var cell: Vector2i = middle + Vector2i(x, z)
			var corner: Vector2 = Vector2(cell) * TILE_M
			var closest: float = here.distance_to(here.clamp(corner, corner + Vector2.ONE * TILE_M))
			if closest > reach_m:
				continue

			var box: AABB = _box(cell)
			if box.size.y <= 0.0:
				continue

			var tile: MultiMeshInstance3D = _tiles[used]
			tile.position = Vector3(corner.x, 0.0, corner.y)
			tile.custom_aabb = box
			tile.multimesh = _near if closest < near_m else _far
			tile.visible = true
			used += 1

	for i in range(used, _tiles.size()):
		_tiles[i].visible = false


func _box(cell: Vector2i) -> AABB:
	if _bounds.has(cell):
		return _bounds[cell]

	var low: float = INF
	var high: float = -INF
	var corner: Vector2 = Vector2(cell) * TILE_M

	for z in range(3):
		for x in range(3):
			var at: Vector2 = corner + Vector2(x, z) * TILE_M * 0.5
			var height: float = _terrain.data.get_height(Vector3(at.x, 0.0, at.y))
			if is_nan(height):
				continue

			low = minf(low, height)
			high = maxf(high, height)

	var box := AABB()
	if low <= high:
		var top: float = maxf(height_m, reeds_m) * 1.6
		box = AABB(Vector3(-0.5, low - 1.5, -0.5), Vector3(TILE_M + 1.0, high - low + 3.0 + top, TILE_M + 1.0))

	_bounds[cell] = box

	return box


func _send_cars(eye: Vector3) -> void:
	var cars := PackedVector4Array()
	var heights := PackedFloat32Array()
	cars.resize(CARS)
	heights.resize(CARS)

	var count: int = 0

	for node in get_tree().get_nodes_in_group(CarDamage.CAR_GROUP):
		var car := node as Node3D
		if car == null or count >= CARS:
			continue

		var at: Vector3 = car.global_position
		if at.distance_to(eye) > reach_m:
			continue

		var ahead := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		cars[count] = Vector4(at.x, at.z, ahead.x, ahead.y)
		heights[count] = at.y - 0.6
		count += 1

	_material.set_shader_parameter("cars", cars)
	_material.set_shader_parameter("car_height", heights)
	_material.set_shader_parameter("car_count", count)
