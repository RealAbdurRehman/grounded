class_name CrashEffects
extends Node3D

const HISTORY_TICKS: int = 12
const MOST_PER_TICK: int = 280

const GLASS_PER_M2: float = 3800.0
const FEWEST_GLASS: int = 100
const MOST_GLASS: int = 1400

const LEAST_GLASS_M: float = 0.004
const MOST_GLASS_M: float = 0.022
const LUMP_CHANCE: float = 0.05

const LENS_PER_M2: float = 900.0
const FEWEST_LENS: int = 24
const MOST_LENS: int = 60

const LEAST_LENS_M: float = 0.012
const MOST_LENS_M: float = 0.055

const GLASS_DRAG: float = 0.55
const LENS_DRAG: float = 0.7

const LONGEST_LIE_S: float = 50.0
const SHORTEST_LIE_S: float = 30.0

const WHOLE_LENS_CHANCE: float = 0.4
const MOST_LOOSE: int = 6
const LENS_MASS_KG: float = 0.4

const CLEAR_COVER: Color = Color(0.68, 0.74, 0.8, 0.6)
const RED_COVER: Color = Color(0.5, 0.02, 0.015, 0.82)

const FLOOR_REACH_M: float = 8.0

const LEAST_CRASH_MPS: float = 3.0
const FULL_CRASH_MPS: float = 20.0

const SLOWED_RATIO: float = 1.2
const SLOWED_SLACK_MPS: float = 1.0

const FEWEST_PANELS: float = 1.0
const MOST_PANELS: float = 6.0

const FEWEST_TRIMS: float = 1.0
const MOST_TRIMS: float = 6.0

const FEWEST_SCRAPS: float = 3.0
const MOST_SCRAPS: float = 14.0

const MOST_METAL: float = 4.0

const BIG_PIECES_FROM: float = 0.3
const MOST_BIG_PIECES: float = 2.0

const FEWEST_FLAKES: float = 3.0
const MOST_FLAKES: float = 14.0

const FEWEST_GRIT: float = 8.0
const MOST_GRIT: float = 30.0

const LITTER_LIE_S: float = 60.0

const PAINT_SAMPLES: int = 48

const WARM_FRAMES: int = 20
const WARM_SIZE_M: float = 0.02

const PLASTIC_TINTS: Array[Color] = [
	Color(0.1, 0.1, 0.105),
	Color(0.14, 0.14, 0.145),
	Color(0.19, 0.192, 0.197),
	Color(0.33, 0.335, 0.34),
]


class Shower extends RefCounted:
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()

	var carried: Vector3
	var away: Vector3
	var floor_y: float = 0.0

	var shape: CrashShards.Shape = CrashShards.Shape.PEBBLE
	var matter: CrashShards.Matter = CrashShards.Matter.GLASS

	var size_m: Vector2 = Vector2(LEAST_GLASS_M, MOST_GLASS_M)
	var small_share: float = 2.2
	var lump_chance: float = LUMP_CHANCE

	var carry: Vector2 = Vector2(0.45, 0.95)

	var out_mps: float = 3.2
	var spread_mps: float = 1.7
	var lift_mps: float = 1.5

	var drag: float = GLASS_DRAG
	var lies_s: Vector2 = Vector2(SHORTEST_LIE_S, LONGEST_LIE_S)

	var tints: Array[Color] = [Color.WHITE]

	var age_s: float = 0.0
	var next: int = 0


var shards: CrashShards
var glass: CarGlass = CarGlass.new()

var _vehicle: RoadCar
var _own_shards: bool = true
var _boxes: TireSmokeObstacles

var _history: PackedVector3Array = PackedVector3Array()
var _head: int = 0

var _showers: Array[Shower] = []
var _loose: Array[RigidBody3D] = []

var _paint: Color = Color(0.0, 0.0, 0.0, 0.0)

var _sample: MeshInstance3D
var _warming: int = WARM_FRAMES


func _init(vehicle: RoadCar, shared_shards: CrashShards = null) -> void:
	name = "CrashEffects"

	_own_shards = shared_shards == null
	shards = CrashShards.new() if _own_shards else shared_shards

	_vehicle = vehicle
	_boxes = TireSmokeObstacles.new(vehicle)

	_history.resize(HISTORY_TICKS)

	if _own_shards:
		add_child(shards)

	vehicle.tree_exiting.connect(_drop_loose)


func _ready() -> void:
	_paint_colour()

	if not _own_shards:
		_warming = 0
		return

	var box := BoxMesh.new()
	box.size = Vector3.ONE * WARM_SIZE_M

	_sample = MeshInstance3D.new()
	_sample.mesh = box
	_sample.material_override = CarGlass.blank()
	add_child(_sample)


func _process(_delta: float) -> void:
	if _warming > 0:
		_warming -= 1

		if _warming == 0:
			_sample.queue_free()

	if not _own_shards or not shards.is_showing() or not _vehicle.is_inside_tree():
		return

	if _boxes.car_boxes().is_empty():
		_boxes.update(0.0, AABB(_vehicle.global_position, Vector3.ZERO))

	shards.hide_inside(_boxes.car_boxes())


func step(delta: float) -> void:
	_history[_head] = _vehicle.linear_velocity
	_head = (_head + 1) % HISTORY_TICKS

	if _own_shards:
		shards.advance(delta)

	_pour(delta)

	if _own_shards:
		shards.settle(delta)


func is_pouring() -> bool:
	return not _showers.is_empty()


func remember(velocity: Vector3) -> void:
	_history.fill(velocity)


func use_paint(color: Color) -> void:
	_paint = Color(color, 1.0)


func repair() -> void:
	glass.restore()
	_showers.clear()
	_drop_loose()

	_history.fill(_vehicle.linear_velocity)


func on_crash(points: PackedVector3Array, push: Vector3, delta_v: float) -> void:
	if points.is_empty() or not GameSettings.body_damage():
		return

	var carried: Vector3 = _carried()
	var slowed: float = (carried - _vehicle.linear_velocity).length()
	var hardness: float = minf(delta_v, slowed * SLOWED_RATIO + SLOWED_SLACK_MPS)

	if hardness < LEAST_CRASH_MPS:
		return

	var away: Vector3 = (_vehicle.global_basis * push).normalized()

	var spots := PackedVector3Array()
	for point in points:
		spots.append(_vehicle.to_global(point))

	var share: float = clampf(inverse_lerp(LEAST_CRASH_MPS, FULL_CRASH_MPS, hardness), 0.0, 1.0)

	_throw_litter(spots, away, carried, hardness, share)


func break_glass(nodes: Array[MeshInstance3D], push: Vector3) -> void:
	for node in nodes:
		if not is_instance_valid(node):
			continue

		if CarGlass.is_glass(node):
			var shower: Shower = _shower(node, push, GLASS_PER_M2, FEWEST_GLASS, MOST_GLASS)
			if shower != null:
				_showers.append(shower)

		glass.shatter(node)


func break_lens(nodes: Array[MeshInstance3D], tint: Color, push: Vector3) -> void:
	var matter: CrashShards.Matter = (
		CrashShards.Matter.RED_LENS if tint.r > tint.b * 2.0 else CrashShards.Matter.CLEAR_LENS
	)

	for node in nodes:
		if not is_instance_valid(node) or not node.visible:
			continue

		var shower: Shower = _shower(node, push, LENS_PER_M2, FEWEST_LENS, MOST_LENS)

		if shower != null:
			shower.shape = CrashShards.Shape.SHARD
			shower.matter = matter

			shower.size_m = Vector2(LEAST_LENS_M, MOST_LENS_M)
			shower.lump_chance = 0.0
			shower.drag = LENS_DRAG

			if randf() < WHOLE_LENS_CHANCE:
				_throw_whole(node, shower)
				shower.points.resize(int(shower.points.size() / 3.0))
				shower.normals.resize(shower.points.size())

			_showers.append(shower)

		node.visible = false


func _pour(delta: float) -> void:
	var room: int = MOST_PER_TICK

	for shower in _showers:
		var count: int = mini(shower.points.size() - shower.next, room)

		for i in range(shower.next, shower.next + count):
			_drop(shower, i)

		shower.next += count
		shower.age_s += delta
		room -= count

	_showers = _showers.filter(
		func(shower: Shower) -> bool:
			return shower.next < shower.points.size(),
	)


func _drop(shower: Shower, i: int) -> void:
	var normal: Vector3 = shower.normals[i]
	var at: Vector3 = shower.points[i] + normal * 0.008

	var outward: Vector3 = normal * (1.0 if randf() < 0.82 else -0.35)

	var velocity: Vector3 = (
		shower.carried * randf_range(shower.carry.x, shower.carry.y)
		+ outward * randf_range(0.2, shower.out_mps)
		+ _anywhere() * randf_range(0.0, shower.spread_mps)
		+ Vector3.UP * randf_range(-0.4, shower.lift_mps)
	)

	var into: float = velocity.dot(shower.away)
	if into < 0.0:
		velocity -= shower.away * (into * randf_range(1.0, 1.4))
		at += shower.away * 0.04

	var size_m: float = lerpf(shower.size_m.x, shower.size_m.y, pow(randf(), shower.small_share))

	if randf() < shower.lump_chance:
		size_m *= randf_range(1.5, 2.2)

	shards.add(
		shower.shape,
		shower.matter,
		at,
		velocity,
		shower.floor_y,
		size_m,
		shower.tints[randi() % shower.tints.size()],
		randf_range(shower.lies_s.x, shower.lies_s.y),
		shower.drag,
		shower.age_s,
	)


func _throw_litter(
	spots: PackedVector3Array,
	away: Vector3,
	carried: Vector3,
	hardness: float,
	share: float,
) -> void:
	var paint: Array[Color] = [_paint_colour()]

	var big: Shower = _litter(spots, away, carried, hardness * 0.6)
	_fill(big, spots, int(ceilf(maxf(share - BIG_PIECES_FROM, 0.0) * MOST_BIG_PIECES)))
	_kind(big, CrashShards.Shape.PANEL, CrashShards.Matter.PAINT, Vector2(0.2, 0.3), 0.35)
	big.tints = paint

	var panels: Shower = _litter(spots, away, carried, hardness)
	_fill(panels, spots, int(lerpf(FEWEST_PANELS, MOST_PANELS, share)))
	_kind(
		panels,
		CrashShards.Shape.PANEL,
		CrashShards.Matter.PAINT,
		Vector2(0.07, lerpf(0.13, 0.24, share)),
		0.45,
	)
	panels.tints = paint

	var trims: Shower = _litter(spots, away, carried, hardness)
	_fill(trims, spots, int(lerpf(FEWEST_TRIMS, MOST_TRIMS, share)))
	_kind(
		trims,
		CrashShards.Shape.TRIM,
		CrashShards.Matter.PLASTIC,
		Vector2(0.12, lerpf(0.18, 0.36, share)),
		0.35,
	)
	trims.tints = PLASTIC_TINTS

	var scraps: Shower = _litter(spots, away, carried, hardness)
	_fill(scraps, spots, int(lerpf(FEWEST_SCRAPS, MOST_SCRAPS, share)))
	_kind(scraps, CrashShards.Shape.SCRAP, CrashShards.Matter.PLASTIC, Vector2(0.025, 0.075), 0.55)
	scraps.tints = PLASTIC_TINTS

	var flakes: Shower = _litter(spots, away, carried, hardness)
	_fill(flakes, spots, int(lerpf(FEWEST_FLAKES, MOST_FLAKES, share)))
	_kind(flakes, CrashShards.Shape.FLAKE, CrashShards.Matter.PAINT, Vector2(0.018, 0.055), 1.3)
	flakes.tints = paint

	var metal: Shower = _litter(spots, away, carried, hardness)
	_fill(metal, spots, int(share * MOST_METAL))
	_kind(metal, CrashShards.Shape.SCRAP, CrashShards.Matter.METAL, Vector2(0.014, 0.04), 0.4)

	var grit: Shower = _litter(spots, away, carried, hardness)
	_fill(grit, spots, int(lerpf(FEWEST_GRIT, MOST_GRIT, share)))
	_kind(grit, CrashShards.Shape.SCRAP, CrashShards.Matter.PLASTIC, Vector2(0.006, 0.018), 0.8)
	grit.tints = PLASTIC_TINTS

	_showers.append_array([big, panels, trims, scraps, flakes, metal, grit])


func _litter(spots: PackedVector3Array, away: Vector3, carried: Vector3, hardness: float) -> Shower:
	var shower := Shower.new()

	shower.carried = carried
	shower.away = away
	shower.floor_y = _floor_under(spots[0] + away * 0.3)

	shower.carry = Vector2(0.1, 0.65)
	shower.out_mps = 1.5 + hardness * 0.22
	shower.spread_mps = 0.8 + hardness * 0.16
	shower.lift_mps = 1.0 + hardness * 0.14

	shower.lump_chance = 0.0
	shower.lies_s = Vector2(LITTER_LIE_S * 0.7, LITTER_LIE_S)

	return shower


func _fill(shower: Shower, spots: PackedVector3Array, count: int) -> void:
	for i in range(count):
		var spot: Vector3 = spots[randi() % spots.size()]

		shower.points.append(spot + _anywhere() * randf_range(0.0, 0.22) + shower.away * 0.06)
		shower.normals.append((shower.away + _anywhere() * 0.8).normalized())


func _kind(
	shower: Shower,
	shape: CrashShards.Shape,
	matter: CrashShards.Matter,
	size_m: Vector2,
	drag: float,
) -> void:
	shower.shape = shape
	shower.matter = matter
	shower.size_m = size_m
	shower.small_share = 1.8
	shower.drag = drag


func _paint_colour() -> Color:
	if _paint.a > 0.0:
		return _paint

	_paint = Color(0.2, 0.2, 0.2)

	var largest: float = 0.0
	var skin: CarDeformer.Piece

	for piece in _vehicle.deformer.pieces:
		var material := piece.material as BaseMaterial3D

		if (
			material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
			or not String(piece.node.get_parent().name).to_upper().contains("HOOD")
		):
			continue

		var size: float = piece.bounds.size.x * piece.bounds.size.z

		if size > largest:
			largest = size
			skin = piece

	if skin == null:
		return _paint

	var paint := skin.material as BaseMaterial3D
	var tone: Color = paint.albedo_color

	if paint.albedo_texture != null and skin.node.mesh != null:
		var image: Image = paint.albedo_texture.get_image()
		var arrays: Array = skin.node.mesh.surface_get_arrays(0)

		if image != null and arrays[Mesh.ARRAY_TEX_UV] != null:
			if image.is_compressed():
				image.decompress()

			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var sum := Color(0.0, 0.0, 0.0)

			for i in range(PAINT_SAMPLES):
				var at: int = int(float(i) / PAINT_SAMPLES * uvs.size())
				var uv: Vector2 = uvs[at].posmod(1.0)

				sum += image.get_pixel(
					int(uv.x * (image.get_width() - 1)),
					int(uv.y * (image.get_height() - 1)),
				)

			tone *= sum / float(PAINT_SAMPLES)

	_paint = tone
	_paint.a = 1.0

	return _paint


func _shower(node: MeshInstance3D, push: Vector3, per_m2: float, fewest: int, most: int) -> Shower:
	if node.mesh == null or node.mesh.get_surface_count() == 0:
		return null

	var arrays: Array = node.mesh.surface_get_arrays(0)

	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

	var frame: Transform3D = node.global_transform

	var sums := PackedFloat32Array()
	var total: float = 0.0

	for i in range(0, index.size(), 3):
		var a: Vector3 = frame * points[index[i]]

		total += 0.5 * ((frame * points[index[i + 1]] - a).cross(frame * points[index[i + 2]] - a).length())

		sums.append(total)

	if total <= 0.0:
		return null

	var shower := Shower.new()

	shower.carried = _carried()
	shower.away = (
		(_vehicle.global_basis * push).normalized() if not push.is_zero_approx() else Vector3.ZERO
	)
	shower.floor_y = _floor_under(frame * node.get_aabb().get_center())

	var turn: Basis = frame.basis.orthonormalized()

	for n in range(clampi(int(total * per_m2), fewest, most)):
		var t: int = mini(sums.bsearch(randf() * total), sums.size() - 1)

		var root: float = sqrt(randf())
		var other: float = randf()

		var a: int = index[t * 3]
		var b: int = index[t * 3 + 1]
		var c: int = index[t * 3 + 2]

		shower.points.append(
			frame
			* (
				points[a] * (1.0 - root) + points[b] * (root * (1.0 - other))
				+ points[c] * (root * other)
			),
		)
		shower.normals.append((turn * normals[a]).normalized())

	return shower


func _throw_whole(node: MeshInstance3D, shower: Shower) -> void:
	var arrays: Array = node.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]

	var box: AABB = node.get_aabb()
	var middle: Vector3 = box.get_center()

	for i in range(points.size()):
		points[i] -= middle

	var copy: Array = []
	copy.resize(Mesh.ARRAY_MAX)

	for kind: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		copy[kind] = arrays[kind]

	copy[Mesh.ARRAY_VERTEX] = points

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy)
	mesh.surface_set_material(0, _cover(node, shower.matter))

	var frame: Transform3D = node.global_transform
	var scale_by: Vector3 = frame.basis.get_scale()

	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.scale = scale_by

	var shape := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = (box.size * scale_by).max(Vector3.ONE * 0.03)
	shape.shape = bounds

	var body := RigidBody3D.new()
	body.mass = LENS_MASS_KG
	body.collision_layer = PanelDamage.PANEL_LAYER
	body.collision_mask = PanelDamage.WORLD_MASK
	body.continuous_cd = true

	body.add_child(view)
	body.add_child(shape)

	_vehicle.get_parent().add_child(body)
	body.add_collision_exception_with(_vehicle)

	var outward: Vector3 = Vector3.ZERO
	for normal in shower.normals:
		outward += normal

	outward = outward.normalized()

	body.global_transform = Transform3D(frame.basis.orthonormalized(), frame * middle)
	body.linear_velocity = (
		shower.carried * randf_range(0.55, 0.85)
		+ outward * randf_range(1.0, 2.5) + Vector3.UP * randf_range(0.8, 2.2)
	)
	body.angular_velocity = _anywhere() * randf_range(3.0, 11.0)

	_loose.append(body)

	if _loose.size() > MOST_LOOSE:
		var oldest: RigidBody3D = _loose.pop_front()

		if is_instance_valid(oldest):
			oldest.queue_free()


func _cover(node: MeshInstance3D, matter: CrashShards.Matter) -> Material:
	var own := node.mesh.surface_get_material(0).duplicate() as BaseMaterial3D
	if own == null:
		return node.mesh.surface_get_material(0)

	own.albedo_color = RED_COVER if matter == CrashShards.Matter.RED_LENS else CLEAR_COVER
	own.cull_mode = BaseMaterial3D.CULL_DISABLED
	own.metallic = 0.35
	own.roughness = 0.06

	CarBody.tame_gloss(own)

	return own


func _drop_loose() -> void:
	for body in _loose:
		if is_instance_valid(body):
			body.queue_free()

	_loose.clear()


func _carried() -> Vector3:
	var fastest: Vector3 = _vehicle.linear_velocity

	for velocity in _history:
		if velocity.length_squared() > fastest.length_squared():
			fastest = velocity

	return fastest


func _floor_under(point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.3,
		point + Vector3.DOWN * FLOOR_REACH_M,
		_vehicle.wheels[0].collision_mask,
		[_vehicle.get_rid()],
	)
	var hit: Dictionary = _vehicle.get_world_3d().direct_space_state.intersect_ray(query)

	return point.y - 1.0 if hit.is_empty() else (hit["position"] as Vector3).y


func _anywhere() -> Vector3:
	return Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
