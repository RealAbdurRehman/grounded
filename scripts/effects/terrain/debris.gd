class_name TireDebris
extends Node3D

const SHADER: Shader = preload("res://shaders/effects/terrain/debris.gdshader")

const TEXTURES: Dictionary = {
	"soil_tex": preload("res://assets/textures/surfaces/dirt/diff.jpg"),
	"gravel_tex": preload("res://assets/textures/surfaces/gravel/diff.jpg"),
	"sand_tex": preload("res://assets/textures/surfaces/sand/diff.jpg"),
	"snow_tex": preload("res://assets/textures/surfaces/snow/diff.jpg"),
	"grass_tex": preload("res://assets/textures/surfaces/grass/diff.jpg"),
}

const MOST_PIECES: Array[int] = [1000, 800, 160, 800, 900]

const GRAVITY_MPS2: float = 9.81

const LONGEST_FLIGHT_S: float = 4.0
const LATE_PER_DRAG_S: float = 0.15

const REFINEMENTS: int = 4
const MIN_CLOSING_MPS: float = 0.5

const MIN_DRAG: float = 0.05

const BLADES_PER_TUFT: int = 15
const BLADE_SEGMENTS: int = 4

const TUFT_SEGMENTS: int = 3

const REACH_M: float = 30.0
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
	var empty_s: float = WARM_UP_S

	var bounds: AABB = AABB()


static var _meshes: Array[ArrayMesh] = []

var _piles: Array[Pile] = []

var _clock_s: float = 0.0
var _since_bounds_s: float = 0.0


func _init() -> void:
	name = "Debris"
	top_level = true

	if _meshes.is_empty():
		_build_meshes()

	for shape in range(MOST_PIECES.size()):
		_piles.append(_make_pile(shape))


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


func _process(_delta: float) -> void:
	var ahead_s: float = (
		Engine.get_physics_interpolation_fraction() / float(Engine.physics_ticks_per_second)
	)

	for pile in _piles:
		if pile.node.visible:
			pile.material.set_shader_parameter("debris_time", _clock_s + ahead_s)


func hide_inside(obstacles: TireSmokeObstacles) -> void:
	for pile in _piles:
		if pile.node.visible:
			obstacles.send(pile.material)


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

		pile.node.visible = _clock_s < pile.empty_s


func add(
	layer: SprayStyle.Layer,
	at: Vector3,
	velocity: Vector3,
	ground: Plane,
	size_m: float,
	color: Color,
	back_s: float,
) -> void:
	var pile: Pile = _piles[layer.shape]
	var born_s: float = _clock_s - back_s

	var drag: float = maxf(layer.drag, MIN_DRAG)
	var flight_s: float = _landing_s(at, velocity, drag, ground, size_m * 0.1)
	var lies_s: float = layer.lies_for_s * randf_range(0.6, 1.3)

	var falling_mps: float = (
		GRAVITY_MPS2 / drag * (1.0 - exp(-drag * flight_s)) - velocity.y * exp(-drag * flight_s)
	)

	var hop_s: float = 2.0 * maxf(falling_mps, 0.0) * layer.bounce / GRAVITY_MPS2

	var data := Basis(
		velocity,
		Vector3(born_s, flight_s, lies_s),
		Vector3(size_m, randf_range(5.0, 18.0), drag),
	)

	pile.pieces.set_instance_transform(pile.next, Transform3D(data, at))
	pile.pieces.set_instance_custom_data(
		pile.next,
		Color(randf(), layer.gloss, float(layer.matter), layer.bounce),
	)

	pile.pieces.set_instance_color(pile.next, color)

	var dies_s: float = born_s + flight_s + hop_s + lies_s

	pile.born_at[pile.next] = at
	pile.dies_s[pile.next] = dies_s
	pile.next = (pile.next + 1) % pile.dies_s.size()

	if _clock_s >= pile.empty_s:
		pile.bounds = AABB(at, Vector3.ZERO)
	else:
		pile.bounds = pile.bounds.expand(at)

	pile.empty_s = maxf(pile.empty_s, dies_s)
	pile.node.custom_aabb = pile.bounds.grow(REACH_M)


func _make_pile(shape: int) -> Pile:
	var pile := Pile.new()

	pile.pieces.transform_format = MultiMesh.TRANSFORM_3D
	pile.pieces.use_custom_data = true
	pile.pieces.use_colors = true
	pile.pieces.mesh = _meshes[shape]
	pile.pieces.instance_count = MOST_PIECES[shape]

	var nothing := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for i in range(MOST_PIECES[shape]):
		pile.pieces.set_instance_transform(i, nothing)

	pile.material.shader = SHADER
	pile.material.set_shader_parameter("shape", shape)
	for texture_name: String in TEXTURES:
		pile.material.set_shader_parameter(texture_name, TEXTURES[texture_name])

	pile.node.multimesh = pile.pieces
	pile.node.material_override = pile.material
	pile.node.custom_aabb = EVERYWHERE
	pile.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	pile.born_at.resize(MOST_PIECES[shape])
	pile.dies_s.resize(MOST_PIECES[shape])

	add_child(pile.node)

	return pile


static func _landing_s(
	at: Vector3,
	velocity: Vector3,
	drag: float,
	ground: Plane,
	rest_m: float,
) -> float:
	var rise: float = velocity.dot(ground.normal)
	var height: float = maxf(ground.distance_to(at) - rest_m, 0.0)

	var age: float = (rise + sqrt(rise * rise + 2.0 * GRAVITY_MPS2 * height)) / GRAVITY_MPS2
	age *= 1.0 + drag * LATE_PER_DRAG_S

	for i in range(REFINEMENTS):
		var slowed: float = exp(-drag * age)
		var reach: float = (1.0 - slowed) / drag

		var point: Vector3 = at + velocity * reach
		point.y -= GRAVITY_MPS2 / drag * (age - reach)

		var moving: Vector3 = velocity * slowed
		moving.y -= GRAVITY_MPS2 / drag * (1.0 - slowed)

		var closing: float = moving.dot(ground.normal)
		if closing > -MIN_CLOSING_MPS:
			closing = -MIN_CLOSING_MPS

		age -= (ground.distance_to(point) - rest_m) / closing
		age = clampf(age, 0.0, LONGEST_FLIGHT_S)

	return age


func _shrink_bounds(pile: Pile) -> void:
	var found: bool = false

	for i in range(pile.dies_s.size()):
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
	random.seed = 7

	var clod := Shaper.new()
	clod.ball(1, Vector3.ONE)

	var stone := Shaper.new()
	stone.ball(0, Vector3.ONE)

	var tuft := Shaper.new()
	tuft.ball(1, Vector3(0.55, 0.32, 0.55))

	for i in range(BLADES_PER_TUFT):
		var around: float = float(i) * 2.4 + random.randf_range(-0.4, 0.4)
		var out := Vector3(cos(around), 0.0, sin(around))
		var lean: float = random.randf_range(0.05, 0.85)

		var up: Vector3 = (Vector3.UP * cos(lean) + out * sin(lean)).normalized()
		var side: Vector3 = up.cross(out).normalized()

		tuft.blade(
			out * random.randf_range(0.0, 0.22),
			up,
			side,
			random.randf_range(0.4, 1.2),
			random.randf_range(0.022, 0.042),
			random.randf_range(0.2, 0.75),
			TUFT_SEGMENTS,
			random.randf(),
		)

	var blade := Shaper.new()
	blade.blade(
		Vector3(0.0, -0.5, 0.0),
		Vector3.UP,
		Vector3.RIGHT,
		1.0,
		0.026,
		0.32,
		BLADE_SEGMENTS,
		0.5,
	)

	var grain := Shaper.new()
	grain.card()

	for builder: Shaper in [clod, stone, tuft, blade, grain]:
		_meshes.append(builder.mesh())


class Shaper extends RefCounted:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()

	var parts := PackedVector2Array()
	var tones := PackedVector2Array()

	var order := PackedInt32Array()


	func point(at: Vector3, normal: Vector3, part: Vector2, tone: float) -> void:
		points.append(at)
		normals.append(normal)
		parts.append(part)
		tones.append(Vector2(tone, 0.0))


	func ball(splits: int, squash: Vector3) -> void:
		var long: float = (1.0 + sqrt(5.0)) * 0.5

		var tips: Array[Vector3] = []
		for a in [-1.0, 1.0]:
			for b in [-long, long]:
				tips.append(Vector3(0.0, a, b).normalized())
				tips.append(Vector3(a, b, 0.0).normalized())
				tips.append(Vector3(b, 0.0, a).normalized())

		var faces: Array[Vector3i] = []
		var edge: float = 1.2

		for i in range(tips.size()):
			for j in range(i + 1, tips.size()):
				for k in range(j + 1, tips.size()):
					if (
						tips[i].distance_to(tips[j]) > edge or tips[j].distance_to(tips[k]) > edge
						or tips[k].distance_to(tips[i]) > edge
					):
						continue

					var face := Vector3i(i, j, k)
					var turn: Vector3 = (tips[j] - tips[i]).cross(tips[k] - tips[i])
					if turn.dot(tips[i] + tips[j] + tips[k]) > 0.0:
						face = Vector3i(i, k, j)

					faces.append(face)

		for split in range(splits):
			var middles: Dictionary[Vector2i, int] = { }
			var finer: Array[Vector3i] = []

			for face in faces:
				var ab: int = _middle(tips, middles, face.x, face.y)
				var bc: int = _middle(tips, middles, face.y, face.z)
				var ca: int = _middle(tips, middles, face.z, face.x)

				finer.append(Vector3i(face.x, ab, ca))
				finer.append(Vector3i(ab, face.y, bc))
				finer.append(Vector3i(ca, bc, face.z))
				finer.append(Vector3i(ab, bc, ca))

			faces = finer

		var first: int = points.size()

		for tip in tips:
			point(tip * 0.5 * squash, (tip / squash).normalized(), Vector2.ZERO, 0.0)

		for face in faces:
			order.append_array([first + face.x, first + face.y, first + face.z])


	func blade(
		from: Vector3,
		up: Vector3,
		side: Vector3,
		length: float,
		width: float,
		bend: float,
		segments: int,
		tone: float,
	) -> void:
		var forward: Vector3 = side.cross(up).normalized()
		var first: int = points.size()

		for i in range(segments + 1):
			var along: float = float(i) / float(segments)
			var half: float = width * (1.0 - along * along * 0.93)

			var middle: Vector3 = (
				from + up * (along * length) + forward * (bend * length * along * along)
			)
			var normal: Vector3 = (forward - up * (2.0 * bend * along)).normalized()

			point(middle - side * half, normal, Vector2(1.0, along), tone)
			point(middle + side * half, normal, Vector2(1.0, along), tone)

		for i in range(segments):
			var at: int = first + i * 2
			order.append_array([at, at + 2, at + 1, at + 1, at + 2, at + 3])


	func card() -> void:
		var first: int = points.size()

		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			point(Vector3(corner.x, corner.y, 0.0) * 0.5, Vector3.BACK, Vector2.ZERO, 0.0)

		order.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = parts
		arrays[Mesh.ARRAY_TEX_UV2] = tones
		arrays[Mesh.ARRAY_INDEX] = order

		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		return made


	func _middle(tips: Array[Vector3], middles: Dictionary[Vector2i, int], a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not middles.has(key):
			middles[key] = tips.size()
			tips.append((tips[a] + tips[b]).normalized())

		return middles[key]
