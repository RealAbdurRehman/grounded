class_name RutLayers
extends Node3D

const TERRAIN_SHADER: Shader = preload("res://shaders/effects/rut/rut_terrain.gdshader")

const MAX_TILES: int = 640

const CUT_WIDE: int = 1280
const CUT_LONG: int = 1280
const CUT_MIDDLE: Vector2i = Vector2i(CUT_WIDE >> 1, CUT_LONG >> 1)

const CUT_SLICE: int = 32
const CUT_BODIES: int = 4
const RECEIVERS: StringName = &"rut_receivers"

const DETAIL_M: float = 28.0
const REPLACE_M: float = 4.0

const NEAR_QUADS: int = 32
const FAR_QUADS: int = 4

const NOISE_SIZE: int = 256
const SLOPE_GAIN: float = 3.0

const TERRAIN_TEXTURES: int = 32
const APRON_SPACINGS: float = 1.1

const MID_M: float = 5.0
const MID_QUADS: int = 16

const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)


class Tile extends RefCounted:
	var ground: Ground
	var cell: Vector2i
	var slot: int = 0

	var data: PackedFloat32Array = PackedFloat32Array()
	var changed: bool = false
	var used: int = 0

	var level: float = 0.0


class Ground extends RefCounted:
	var body: int = 0
	var terrain: int = 0

	var material: ShaderMaterial = ShaderMaterial.new()

	var near: MultiMesh = MultiMesh.new()
	var mid: MultiMesh = MultiMesh.new()
	var far: MultiMesh = MultiMesh.new()

	var tiles: Dictionary[Vector2i, Tile] = { }
	var changed: bool = false


static var _shared: RutLayers

var _far_mesh: ArrayMesh = _make_grid(FAR_QUADS)
var _apron_mesh: ArrayMesh
var _mid_apron_mesh: ArrayMesh

var _noise: ImageTexture = _make_noise()

var _grounds: Dictionary[int, Ground] = { }
var _all: Array[Ground] = []

var _tiles: Array[Tile] = []
var _changed: Array[Tile] = []
var _cells: Dictionary[Vector2i, Array] = { }

var _heights: Texture2DArray = Texture2DArray.new()

var _cuts: Texture2DArray = Texture2DArray.new()
var _cut_images: Array[Image] = []
var _cut_changed: Dictionary[int, bool] = { }

var _slots: Texture2DArray = Texture2DArray.new()
var _slot_images: Array[Image] = []
var _slot_changed: Dictionary[int, bool] = { }

var _sun: DirectionalLight3D

var _bodies: int = 0
var _uses: int = 0
var _placed_from: Vector3 = Vector3.INF


static func shared(car: Node) -> RutLayers:
	if not is_instance_valid(_shared) or _shared.is_queued_for_deletion():
		_shared = RutLayers.new()
		car.get_parent().add_child.call_deferred(_shared)

	return _shared


func _init() -> void:
	name = "Ruts"
	top_level = true

	RutStamp.prepare()
	_make_textures()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for tile in _tiles:
			tile.ground = null


func _ready() -> void:
	var suns: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		_sun = suns[0]


func _process(_delta: float) -> void:
	_upload()

	if is_instance_valid(_sun):
		var toward: Vector3 = _sun.global_basis.z.normalized()

		for ground in _all:
			ground.material.set_shader_parameter("sun_direction", toward)

	var camera: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = camera.global_position if camera != null else Vector3.ZERO

	var moved: bool = eye.distance_to(_placed_from) > REPLACE_M
	if moved:
		_placed_from = eye

	for ground in _all:
		if moved or ground.changed:
			_place(ground, _placed_from)


func ground_for(body: Object) -> Ground:
	var node := body as Node3D
	if node == null or not node.is_class(SurfaceType.TERRAIN_CLASS):
		return null

	var key: int = node.get_instance_id()
	if not _grounds.has(key):
		_grounds[key] = _terrain_ground(node)

	return _grounds[key]


func press(ground: Ground, stamp: RutStamp) -> void:
	var area: Rect2 = stamp.area()

	_uses += 1

	var first := Vector2i((area.position / RutStamp.TILE_M).floor())
	var last := Vector2i((area.end / RutStamp.TILE_M).floor())

	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, z)

			var tile: Tile = ground.tiles.get(cell)
			if tile == null:
				tile = _take(ground, cell)

			if tile == null:
				continue

			tile.data = stamp.press(tile.data, Vector2(cell) * RutStamp.TILE_M)
			tile.used = _uses

			if not tile.changed:
				tile.changed = true
				_changed.append(tile)


func depth_at(ground: Ground, point: Vector3) -> float:
	var at := Vector2(point.x, point.z)
	var cell := Vector2i((at / RutStamp.TILE_M).floor())

	var tile: Tile = ground.tiles.get(cell)
	if tile == null:
		return 0.0

	var inside := Vector2i(((at - Vector2(cell) * RutStamp.TILE_M) / RutStamp.STEP_M).round())
	var k: int = (inside.y * RutStamp.SAMPLES + inside.x) * RutStamp.CHANNELS

	return maxf(-tile.data[k], 0.0)


func _take(ground: Ground, cell: Vector2i) -> Tile:
	if not Rect2i(0, 0, CUT_WIDE, CUT_LONG).has_point(cell + CUT_MIDDLE):
		return null

	var tile: Tile

	if _tiles.size() < MAX_TILES:
		tile = Tile.new()
		tile.slot = _tiles.size()
		_tiles.append(tile)
	else:
		tile = _tiles[0]

		for other in _tiles:
			if other.used < tile.used:
				tile = other

		_release(tile)

	tile.ground = ground
	tile.cell = cell

	tile.data.resize(RutStamp.SAMPLES * RutStamp.SAMPLES * RutStamp.CHANNELS)
	tile.data.fill(0.0)

	ground.tiles[cell] = tile
	ground.changed = true

	tile.level = _terrain_level(ground, cell)
	_mark_slot(cell, tile.slot + 1)

	if not _cells.has(cell):
		_cells[cell] = []

	_cells[cell].append(tile)
	_cut(cell)

	return tile


func _release(tile: Tile) -> void:
	tile.ground.tiles.erase(tile.cell)
	tile.ground.changed = true

	_mark_slot(tile.cell, 0)
	_cells[tile.cell].erase(tile)
	_cut(tile.cell)

	if _cells[tile.cell].is_empty():
		_cells.erase(tile.cell)


func _cut(cell: Vector2i) -> void:
	var value := Color(0.0, 0.0, 0.0, 0.0)
	var tiles: Array = _cells[cell]

	for i in range(mini(tiles.size(), CUT_BODIES)):
		var tile: Tile = tiles[i]
		value[i] = float(tile.ground.body) / 255.0

	var pixel: Vector2i = cell + CUT_MIDDLE
	var slice: int = floori(float(pixel.y) / CUT_SLICE)

	_cut_images[slice].set_pixel(pixel.x, pixel.y - slice * CUT_SLICE, value)
	_cut_changed[slice] = true


func _mark_slot(cell: Vector2i, value: int) -> void:
	if _slot_images.is_empty():
		return

	var pixel: Vector2i = cell + CUT_MIDDLE
	var slice: int = floori(float(pixel.y) / CUT_SLICE)
	var code := Color(float(value & 255) / 255.0, float(value >> 8) / 255.0, 0.0)

	_slot_images[slice].set_pixel(pixel.x, pixel.y - slice * CUT_SLICE, code)
	_slot_changed[slice] = true


func _upload() -> void:
	for tile in _changed:
		var image: Image = Image.create_from_data(
			RutStamp.SAMPLES,
			RutStamp.SAMPLES,
			false,
			Image.FORMAT_RGBAF,
			tile.data.to_byte_array(),
		)
		_heights.update_layer(image, tile.slot)
		tile.changed = false

	_changed.clear()

	for slice in _cut_changed:
		_cuts.update_layer(_cut_images[slice], slice)

	_cut_changed.clear()

	for slice in _slot_changed:
		_slots.update_layer(_slot_images[slice], slice)

	_slot_changed.clear()


func _place(ground: Ground, eye: Vector3) -> void:
	ground.changed = false

	var near: int = 0
	var mid: int = 0
	var far: int = 0

	for tile: Tile in ground.tiles.values():
		var corner: Vector2 = Vector2(tile.cell) * RutStamp.TILE_M
		var origin := Vector3(corner.x, tile.level, corner.y)
		var middle: Vector3 = origin + Vector3(0.5, 0.0, 0.5) * RutStamp.TILE_M

		var away: float = eye.distance_to(middle)
		var is_near: bool = away < DETAIL_M
		var is_mid: bool = is_near and away > MID_M

		var mesh: MultiMesh = ground.mid if is_mid else (ground.near if is_near else ground.far)
		var index: int = mid if is_mid else (near if is_near else far)

		mesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, origin))
		mesh.set_instance_custom_data(index, Color(tile.slot, 0.0, 0.0, 0.0))

		if is_mid:
			mid += 1
		elif is_near:
			near += 1
		else:
			far += 1

	ground.near.visible_instance_count = near
	ground.mid.visible_instance_count = mid
	ground.far.visible_instance_count = far


func _terrain_ground(terrain: Node3D) -> Ground:
	_bodies += 1

	var ground := Ground.new()
	ground.body = _bodies
	ground.terrain = terrain.get_instance_id()

	ground.material.shader = TERRAIN_SHADER
	ground.material.set_shader_parameter("heights", _heights)
	ground.material.set_shader_parameter("noise_tex", _noise)
	ground.material.set_shader_parameter("soil_tex", RutStyle.DIRT_ALBEDO)
	ground.material.set_shader_parameter("rut_cut", _cuts)
	ground.material.set_shader_parameter("rut_body", _bodies)

	_send_styles(ground.material, terrain)
	_copy_terrain_look(ground.material, terrain)

	var terrain_look: RID = terrain.material.get_material_rid()
	RenderingServer.material_set_param(terrain_look, "rut_cut", _cuts.get_rid())
	RenderingServer.material_set_param(terrain_look, "rut_body", _bodies)

	_make_slots()
	terrain.get_tree().call_group(RECEIVERS, &"show_ruts", _heights, _slots)

	if _apron_mesh == null:
		var apron: float = terrain.vertex_spacing * APRON_SPACINGS / RutStamp.TILE_M
		_apron_mesh = _make_grid(NEAR_QUADS, apron)
		_mid_apron_mesh = _make_grid(MID_QUADS, apron)

	_add_tiles(ground.near, _apron_mesh, ground.material)
	_add_tiles(ground.mid, _mid_apron_mesh, ground.material)
	_add_tiles(ground.far, _far_mesh, ground.material)

	_all.append(ground)

	return ground


func _send_styles(material: ShaderMaterial, terrain: Node3D) -> void:
	var style_a := PackedVector4Array()
	var style_b := PackedVector4Array()

	var floor_tints := PackedVector3Array()
	var berm_tints := PackedVector3Array()
	var shadow_tints := PackedVector3Array()

	var scatters := PackedVector3Array()

	for texture in range(TERRAIN_TEXTURES):
		var style: RutStyle = SurfaceType.of_texture(terrain, texture).rut
		if style == null:
			style = SurfaceType.preset(&"gravel").rut

		style_a.append(Vector4(style.tread_m, style.lumps_m, style.floor_gloss, style.flatten))
		style_b.append(Vector4(style.relief, style.water_depth_m, style.tear, style.slide_only))
		floor_tints.append(Vector3(style.floor_tint.r, style.floor_tint.g, style.floor_tint.b))
		berm_tints.append(Vector3(style.berm_tint.r, style.berm_tint.g, style.berm_tint.b))
		shadow_tints.append(Vector3(style.shadow_tint.r, style.shadow_tint.g, style.shadow_tint.b))
		scatters.append(Vector3(style.scatter.r, style.scatter.g, style.scatter.b))

	material.set_shader_parameter("style_a", style_a)
	material.set_shader_parameter("style_b", style_b)
	material.set_shader_parameter("floor_tints", floor_tints)
	material.set_shader_parameter("berm_tints", berm_tints)
	material.set_shader_parameter("shadow_tints", shadow_tints)
	material.set_shader_parameter("scatters", scatters)


func _copy_terrain_look(material: ShaderMaterial, terrain: Node3D) -> void:
	var source: RID = terrain.material.get_material_rid()
	var target: RID = material.get_rid()

	for uniform: Dictionary in RenderingServer.get_shader_parameter_list(TERRAIN_SHADER.get_rid()):
		var value: Variant = RenderingServer.material_get_param(source, uniform["name"])
		if value != null:
			RenderingServer.material_set_param(target, uniform["name"], value)


func _make_slots() -> void:
	if not _slot_images.is_empty():
		return

	for slice in range(_cut_images.size()):
		_slot_images.append(Image.create_empty(CUT_WIDE, CUT_SLICE, false, Image.FORMAT_RG8))

	_slots.create_from_images(_slot_images)


func _terrain_level(ground: Ground, cell: Vector2i) -> float:
	var terrain := instance_from_id(ground.terrain) as Node3D
	if terrain == null:
		return 0.0

	var middle: Vector2 = (Vector2(cell) + Vector2.ONE * 0.5) * RutStamp.TILE_M

	return terrain.data.get_height(Vector3(middle.x, 0.0, middle.y))


func _add_tiles(tiles: MultiMesh, mesh: ArrayMesh, material: ShaderMaterial) -> void:
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	tiles.use_custom_data = true
	tiles.mesh = mesh
	tiles.instance_count = MAX_TILES
	tiles.visible_instance_count = 0
	tiles.custom_aabb = EVERYWHERE

	var node := MultiMeshInstance3D.new()
	node.multimesh = tiles
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.custom_aabb = EVERYWHERE

	add_child(node)


func _make_textures() -> void:
	var flat: Image = Image.create_empty(
		RutStamp.SAMPLES,
		RutStamp.SAMPLES,
		false,
		Image.FORMAT_RGBAF,
	)

	var layers: Array[Image] = []
	layers.resize(MAX_TILES)
	layers.fill(flat)

	_heights.create_from_images(layers)

	for slice in range(ceili(float(CUT_LONG) / CUT_SLICE)):
		var image: Image = Image.create_empty(CUT_WIDE, CUT_SLICE, false, Image.FORMAT_RGBA8)

		_cut_images.append(image)

	_cuts.create_from_images(_cut_images)


static func _make_grid(quads: int, apron: float = 0.0) -> ArrayMesh:
	var points := PackedVector3Array()
	var order := PackedInt32Array()

	var wide: int = quads + 1

	for j in range(wide):
		for i in range(wide):
			points.append(Vector3(float(i) / quads, 0.0, float(j) / quads))

	for j in range(quads):
		for i in range(quads):
			var at: int = j * wide + i
			order.append_array([at, at + 1, at + wide + 1, at, at + wide + 1, at + wide])

	var rim: Array[int] = []
	for i in range(quads):
		rim.append(i)
	for j in range(quads):
		rim.append(j * wide + quads)
	for i in range(quads):
		rim.append(quads * wide + quads - i)
	for j in range(quads):
		rim.append((quads - j) * wide)

	var below: int = points.size()

	for index in rim:
		points.append(points[index] + Vector3.DOWN)

	for i in range(rim.size()):
		var next: int = (i + 1) % rim.size()
		order.append_array([rim[i], rim[next], below + next, rim[i], below + next, below + i])

	if apron > 0.0:
		var along: int = maxi(int(quads / 4.0), 1)
		var areas: Array[Rect2] = [
			Rect2(1.0, 0.0, apron, 1.0),
			Rect2(-apron, 0.0, apron, 1.0),
			Rect2(0.0, 1.0, 1.0, apron),
			Rect2(0.0, -apron, 1.0, apron),
			Rect2(1.0, 1.0, apron, apron),
			Rect2(-apron, 1.0, apron, apron),
			Rect2(1.0, -apron, apron, apron),
			Rect2(-apron, -apron, apron, apron),
		]

		for region in range(areas.size()):
			var area: Rect2 = areas[region]

			var across: int = along if area.size.x >= 1.0 else 2
			var down: int = along if area.size.y >= 1.0 else 2

			var first: int = points.size()

			for j in range(down + 1):
				for i in range(across + 1):
					var at: Vector2 = area.position + area.size * Vector2(
						float(i) / across,
						float(j) / down,
					)
					points.append(Vector3(at.x, region + 1, at.y))

			for j in range(down):
				for i in range(across):
					var at: int = first + j * (across + 1) + i
					order.append_array(
						[at, at + 1, at + across + 2, at, at + across + 2, at + across + 1]
					)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return mesh


static func _make_noise() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	noise.frequency = 0.035

	noise.seed = 61
	var heights: PackedByteArray = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()

	var data := PackedByteArray()
	data.resize(NOISE_SIZE * NOISE_SIZE * 3)

	for y in range(NOISE_SIZE):
		for x in range(NOISE_SIZE):
			var i: int = y * NOISE_SIZE + x

			var east: int = heights[y * NOISE_SIZE + (x + 1) % NOISE_SIZE]
			var west: int = heights[y * NOISE_SIZE + (x + NOISE_SIZE - 1) % NOISE_SIZE]

			var south: int = heights[((y + 1) % NOISE_SIZE) * NOISE_SIZE + x]
			var north: int = heights[((y + NOISE_SIZE - 1) % NOISE_SIZE) * NOISE_SIZE + x]

			data[i * 3] = clampi(128 + int(float(east - west) * SLOPE_GAIN), 0, 255)
			data[i * 3 + 1] = clampi(128 + int(float(south - north) * SLOPE_GAIN), 0, 255)
			data[i * 3 + 2] = heights[i]

	return EffectTextures.rgb(NOISE_SIZE, data)
