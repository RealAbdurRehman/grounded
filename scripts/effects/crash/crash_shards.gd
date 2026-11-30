class_name CrashShards
extends Node3D

enum Shape {
	PEBBLE,
	SHARD,
	PANEL,
	TRIM,
	SCRAP,
	FLAKE,
}

enum Matter {
	GLASS,
	CLEAR_LENS,
	RED_LENS,
	AMBER_LENS,
	PLASTIC,
	PAINT,
	METAL,
}

const SHADER: Shader = preload("res://shaders/effects/crash/shards.gdshader")
const GLASS_SHADER: Shader = preload("res://shaders/effects/crash/glass.gdshader")

const VARIANTS: Array[int] = [3, 2, 4, 3, 3, 2]
const MOST_PIECES: Array[int] = [1600, 450, 60, 60, 220, 140]

const MESH_SEED: int = 19

const REACH_M: float = 40.0
const BOUNDS_INTERVAL_S: float = 0.25

const WARM_UP_S: float = 0.5
const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)


class Pile extends RefCounted:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	var pieces: MultiMesh = MultiMesh.new()
	var material: ShaderMaterial = ShaderMaterial.new()

	var born_at: PackedVector3Array = PackedVector3Array()
	var dies_s: PackedFloat32Array = PackedFloat32Array()

	var next: int = 0
	var used: int = 0
	var empty_s: float = WARM_UP_S

	var bounds: AABB = AABB()
	var grown: bool = false


static var _meshes: Array[ShardMeshes.Form] = []

var _piles: Array[Pile] = []
var _first: PackedInt32Array = PackedInt32Array()

var _sun: DirectionalLight3D

var _clock_s: float = 0.0
var _since_bounds_s: float = 0.0


func _init() -> void:
	name = "Shards"
	top_level = true

	if _meshes.is_empty():
		_build_meshes()

	for shape in range(VARIANTS.size()):
		_first.append(_piles.size())

		for variant in range(VARIANTS[shape]):
			_piles.append(_make_pile(shape, _meshes[_piles.size()]))


func _ready() -> void:
	global_transform = Transform3D.IDENTITY

	var suns: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		_sun = suns[0]


func _process(_delta: float) -> void:
	var drawn_s: float = _clock_s - 1.0 / float(Engine.physics_ticks_per_second)

	for pile in _piles:
		if not pile.node.visible:
			continue

		pile.material.set_shader_parameter("shard_time", drawn_s)

		if is_instance_valid(_sun):
			pile.material.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())


func is_showing() -> bool:
	for pile in _piles:
		if pile.node.visible:
			return true

	return false


func hide_inside(boxes: Array[TireSmokeObstacles.Box]) -> void:
	var centers := PackedVector4Array()
	var axes_x := PackedVector4Array()
	var axes_y := PackedVector4Array()
	var axes_z := PackedVector4Array()

	for box in boxes:
		box.update()

		centers.append(Vector4(box.center.x, box.center.y, box.center.z, 0.0))

		var turn: Basis = box.turn
		axes_x.append(Vector4(turn.x.x, turn.x.y, turn.x.z, box.half.x))
		axes_y.append(Vector4(turn.y.x, turn.y.y, turn.y.z, box.half.y))
		axes_z.append(Vector4(turn.z.x, turn.z.y, turn.z.z, box.half.z))

	for pile in _piles:
		if pile.node.visible:
			pile.material.set_shader_parameter("box_center", centers)
			pile.material.set_shader_parameter("box_x", axes_x)
			pile.material.set_shader_parameter("box_y", axes_y)
			pile.material.set_shader_parameter("box_z", axes_z)


func advance(delta: float) -> void:
	_clock_s += delta


func settle(delta: float) -> void:
	_since_bounds_s += delta

	var shrink: bool = _since_bounds_s >= BOUNDS_INTERVAL_S
	if shrink:
		_since_bounds_s = 0.0

	for pile in _piles:
		if shrink:
			_shrink_bounds(pile)

		if pile.grown:
			pile.grown = false
			pile.node.custom_aabb = pile.bounds.grow(REACH_M)

		pile.node.visible = _clock_s < pile.empty_s


func add(
	shape: Shape,
	matter: Matter,
	at: Vector3,
	velocity: Vector3,
	floor_y: float,
	size_m: float,
	color: Color,
	life_s: float,
	drag: float,
	back_s: float,
) -> void:
	var pile: Pile = _piles[_first[shape] + randi() % VARIANTS[shape]]
	var born_s: float = _clock_s - back_s

	if _clock_s >= pile.empty_s:
		pile.next = 0
		pile.used = 0
		pile.bounds = AABB(at, Vector3.ZERO)
	else:
		pile.bounds = pile.bounds.expand(at)

	var data := Basis(
		velocity,
		Vector3(born_s, floor_y, life_s),
		Vector3(size_m, randf_range(7.0, 28.0), drag),
	)

	pile.pieces.set_instance_transform(pile.next, Transform3D(data, at))
	pile.pieces.set_instance_custom_data(
		pile.next,
		Color(randf(), randf_range(0.12, 0.34), float(matter), 0.0),
	)

	pile.pieces.set_instance_color(pile.next, color)

	var dies_s: float = born_s + life_s

	pile.born_at[pile.next] = at
	pile.dies_s[pile.next] = dies_s

	pile.used = maxi(pile.used, pile.next + 1)
	pile.next = (pile.next + 1) % pile.dies_s.size()
	pile.pieces.visible_instance_count = pile.used

	pile.empty_s = maxf(pile.empty_s, dies_s)
	pile.grown = true


func _make_pile(shape: int, form: ShardMeshes.Form) -> Pile:
	var pile := Pile.new()
	var most: int = MOST_PIECES[shape]

	pile.pieces.transform_format = MultiMesh.TRANSFORM_3D
	pile.pieces.use_custom_data = true
	pile.pieces.use_colors = true
	pile.pieces.mesh = form.mesh
	pile.pieces.instance_count = most

	var nothing := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	pile.pieces.set_instance_transform(0, nothing)
	pile.pieces.visible_instance_count = 1

	var glassy: bool = shape == Shape.PEBBLE or shape == Shape.SHARD

	pile.material.shader = GLASS_SHADER if glassy else SHADER
	pile.material.set_shader_parameter("thickness", form.height)

	pile.node.multimesh = pile.pieces
	pile.node.material_override = pile.material
	pile.node.custom_aabb = EVERYWHERE
	pile.node.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if shape == Shape.PANEL or shape == Shape.TRIM or shape == Shape.SCRAP
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	pile.born_at.resize(most)
	pile.dies_s.resize(most)

	add_child(pile.node)

	return pile


func _shrink_bounds(pile: Pile) -> void:
	var found: bool = false

	for i in range(pile.used):
		if pile.dies_s[i] <= _clock_s:
			continue

		if found:
			pile.bounds = pile.bounds.expand(pile.born_at[i])
		else:
			pile.bounds = AABB(pile.born_at[i], Vector3.ZERO)
			found = true

	if found:
		pile.node.custom_aabb = pile.bounds.grow(REACH_M)


static func _build_meshes() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = MESH_SEED

	for shape in range(VARIANTS.size()):
		for variant in range(VARIANTS[shape]):
			_meshes.append(_form(shape, variant, random))


static func _form(shape: int, variant: int, random: RandomNumberGenerator) -> ShardMeshes.Form:
	match shape:
		Shape.PEBBLE:
			return ShardMeshes.pebble(4 + variant, random)
		Shape.SHARD:
			return ShardMeshes.sheet(4 + variant * 2, 0.4, 0.0, 0.15, 0.1, random)
		Shape.PANEL:
			return ShardMeshes.sheet(13, 0.28, 0.12, 0.6, 0.045, random)
		Shape.TRIM:
			return ShardMeshes.strip(random)
		Shape.SCRAP:
			return ShardMeshes.sheet(7, 0.4, 0.15, 0.7, 0.14, random)

	return ShardMeshes.sheet(8, 0.45, 0.2, 0.2, 0.025, random)
