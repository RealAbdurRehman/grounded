class_name CarDeformer
extends RefCounted

signal crashed(points: PackedVector3Array, push: Vector3, delta_v: float)
signal dented(box: AABB)

## Force it takes to crush the car.
const CRUSH_A_N_PER_M: float = 67700.0
const CRUSH_B_N_PER_M2: float = 996000.0

const RESTITUTION: float = 0.1

const MIN_WIDTH_M: float = 0.5
const MAX_WIDTH_M: float = 1.8

const SIDE_ZONE_M: float = 0.45
const ROOF_ZONE_M: float = 0.3
const FLOOR_ZONE_M: float = 0.15

const STIFF_ZONE_M: float = 0.12

const MAX_STRAIN: float = 0.65

const EDGE_M: float = 0.2
const EDGE_PER_CRUSH: float = 0.8
const MAX_EDGE_REACH_M: float = 0.6

const AHEAD_M: float = 0.35

const STRAIGHT_ALIGNMENT: float = 0.85

const FOLD_PER_CRUSH: float = 0.35
const MAX_FOLD_M: float = 0.11

const FOLD_AT: float = 0.45
const FOLD_HALF_M: float = 0.3

const CRINKLE_ALONG: float = 0.12
const CRINKLE_ASIDE: float = 0.09
const CRINKLE_UP_TO_M: float = 0.3

const SCUFF_DEPTH_M: float = 0.35

const TIRE_ROOM_M: float = 0.04
const TIRE_SOFT_M: float = 0.25
const TIRE_GAP_KEEP: float = 0.85

const SIDE_OPEN_M: float = 3.0

const LEAST_SHIFT_M: float = 0.002

const GRIT_DEPTH_M: float = 0.7
const GRIT_EDGE_M: float = 0.4
const GRIT_FULL_CRUSH_M: float = 0.4

const LEAST_GRIT: float = 0.02
const VISIBLE_GRIT: float = 0.1

const SCRAPE_DEPTH_M: float = 0.18
const SCRAPE_EDGE_M: float = 0.05

const JAG_M: float = 0.07
const CREASE_SHARPEN: float = 0.8

const MAX_WHEEL_BACK_M: float = 0.4
const MAX_WHEEL_IN_M: float = 0.12

const BROAD_LUMPS_PER_M: float = 7.0
const FINE_LUMPS_PER_M: float = 22.0
const CREASES_PER_M: float = 14.0

const BROAD_SHARE: float = 0.1
const FINE_SHARE: float = 0.5
const CREASE_SHARE: float = 0.45

## Color of the scrape marks left behind.
const SCUFF_COLOR: Color = Color(0.5, 0.48, 0.47)

const MAX_EDGE_M: float = 0.07
const MAX_SPLIT_PASSES: int = 5

const CELL_M: float = 0.25

## Rays finding how wide the collided thing is.
const PROBE_STEP_M: float = 0.25
const PROBE_STEPS_SIDE: int = 4
const PROBE_STEPS_UP: int = 2

const PROBE_LEAD_M: float = 0.4
const PROBE_TOLERANCE_M: float = 0.15

## Time spent bending metal per physics tick.
const BUDGET_USEC: int = 2000
const MAX_JOBS: int = 8

const FORGIVEN_DELTA_V_MPS: float = 3.0
const DENT_FROM_MPS: float = 1.5
const SMALL_DENT_FULL_MPS: float = 2.5

const CAR_HIT_GAIN: float = 2.0

const SAME_CRASH_S: float = 0.03
const SAME_CRASH_M: float = 1.2
const SAME_CRASH_ALIGNMENT: float = 0.7

const ANIMATION_S: float = 0.18
const SETTLE_S: float = 0.5

const UPLOAD_BUDGET_USEC: int = 3000

const START_AFTER_TICKS: int = 30

const SHARED_FIELDS: Array[StringName] = [
	&"rest_pos",
	&"rest_floats",
	&"rest_face",
	&"auth_normal",
	&"auth_tangent",
	&"uv",
	&"uv2",
	&"index",
	&"weld",
	&"w_rest",
	&"w_normal_rest",
	&"w_rough",
	&"w_jag",
	&"w_vert_start",
	&"w_verts",
	&"w_tri_start",
	&"w_tris",
	&"cells",
	&"tags",
	&"runs",
]

const TAGS: int = 64

const CARVE_MAX_M: float = 0.6
const CARVE_CLEARANCE_M: float = 0.012
const CARVE_OVERSHOOT_M: float = 0.006

const WELD_BIAS: int = 1 << 19
const WELD_SPAN: int = 1 << 20


class Piece extends RefCounted:
	var node: MeshInstance3D
	var mesh: ArrayMesh
	var material: Material

	var to_car: Transform3D
	var from_car: Transform3D
	var turn: Quaternion

	var bounds: AABB

	var reach: float = 0.0

	var stage: int = 0
	var passes: int = 0
	var max_edge_m: float = MAX_EDGE_M

	var ready: bool = false
	var skip: bool = false

	var dirty: bool = false
	var deformed: bool = false

	var painted: bool = false
	var worn: bool = false
	var foot: Vector3

	var coat: Material
	var worn_coat: Material

	var busy: bool = false
	var task: int = -1

	var source: Mesh

	var shown_pos: PackedVector3Array
	var shown_normal: PackedVector3Array
	var shown_tangent: PackedFloat32Array

	var anim_pos: PackedVector3Array
	var anim_normal: PackedVector3Array
	var anim_tangent: PackedFloat32Array

	var waiting: bool = false
	var animating: bool = false
	var progress: float = 0.0

	var rest_pos: PackedVector3Array
	var rest_floats: PackedFloat32Array
	var pos: PackedVector3Array

	var auth_normal: PackedVector3Array
	var normal: PackedVector3Array

	var auth_tangent: PackedFloat32Array
	var tangent: PackedFloat32Array

	var uv: PackedVector2Array
	var uv2: PackedVector2Array

	var color: PackedColorArray
	var index: PackedInt32Array

	var tags: PackedByteArray
	var runs: PackedInt32Array

	var weld: PackedInt32Array

	var w_rest: PackedVector3Array
	var w_pos: PackedVector3Array
	var w_normal_rest: PackedVector3Array

	var w_dirt: PackedFloat32Array
	var w_rough: PackedFloat32Array

	var w_grit: PackedFloat32Array
	var w_scrape: PackedFloat32Array
	var w_jag: PackedVector3Array

	var w_vert_start: PackedInt32Array
	var w_verts: PackedInt32Array

	var w_tri_start: PackedInt32Array
	var w_tris: PackedInt32Array

	var rest_face: PackedVector3Array
	var face: PackedVector3Array

	var w_stamp: PackedInt32Array
	var t_stamp: PackedInt32Array
	var stamp: int = 0

	var cells: Dictionary = { }


class WheelSpot extends RefCounted:
	var wheel: Wheel

	var built: Vector3
	var moved: Vector3 = Vector3.ZERO

	var radius: float
	var width: float


class WheelBlock extends RefCounted:
	var center: Vector3

	var radius: float
	var half: float

	var move: float
	var sideways: bool

	var area: AABB


	func copy() -> WheelBlock:
		var made := WheelBlock.new()
		made.center = center
		made.radius = radius

		made.half = half
		made.move = move

		made.sideways = sideways
		made.area = area

		return made


class Job extends RefCounted:
	var pieces: Array[Piece] = []
	var next: int = 0

	var push: Vector3
	var side: Vector3

	var up: Vector3
	var axis: Vector3

	var plane: float
	var crush: float

	var zone: float
	var edge: float

	var grit: float = 0.0
	var blocks: Array[WheelBlock] = []

	var center_side: float
	var center_up: float

	var half_side: float
	var half_up: float

	var box: AABB

	var low: Vector3i
	var high: Vector3i

	var slab: int = 0
	var started: bool = false

	var carve: bool = false

	var tire_radius: float = 0.0
	var tire_half: float = 0.0
	var tire_push: float = 0.0

	var tire_center: PackedVector3Array = PackedVector3Array()
	var tire_axis: PackedVector3Array = PackedVector3Array()


var pieces: Array[Piece] = []

var on_hold: bool = false

var _car: RigidBody3D
var _all_bounds: AABB

var _crush_share: float = 1.0
var _small_dent_m: float = 0.025
var _crumple_zone_m: float = 1.2

var _wheels: Array[WheelSpot] = []
var _grit: CrashGrit = CrashGrit.new()

var _queue: Array[Piece] = []
var _jobs: Array[Job] = []

var _ticks: int = 0
var _clock: float = 0.0

var _threaded: bool = OS.has_feature("threads")
var _next_prepare: int = 0

var _gone: PackedByteArray = PackedByteArray()

var _hits: Array[Dictionary] = []
var _first_hit: float = 0.0

var _group: int = -1
var _group_job: Job = null

var _applied: Array[Job] = []

var _hull_shapes: Dictionary = { }
var _hull_queue: Array[CollisionShape3D] = []

var _hull_due: bool = false
var _hull_restore: bool = false
var _last_change: float = 0.0


func _init(car: RigidBody3D, model: Node3D) -> void:
	_car = car

	if model == null:
		return

	var body := car.get_node_or_null(^"Body") as CarBody
	var panels: Array[CarPanel] = []
	if body != null and body.definition != null:
		use_definition(body.definition)
		panels = body.definition.damage_panels()

	CrashGrit.overlay()

	car.tree_exiting.connect(_stop_threads)
	var to_car_root: Transform3D = car.global_transform.affine_inverse()

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D

		if mesh_node.mesh == null or mesh_node.mesh.get_surface_count() != 1:
			continue

		if not mesh_node.is_visible_in_tree():
			continue

		var piece := Piece.new()
		piece.node = mesh_node
		piece.material = mesh_node.mesh.surface_get_material(0)

		for panel in panels:
			if panel.hinge_at != Vector3.ZERO and panel.matches(mesh_node):
				piece.foot = panel.hinge_at

		var paint := piece.material as BaseMaterial3D
		if paint != null and paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			piece.painted = true
			paint.vertex_color_use_as_albedo = true
			paint.vertex_color_is_srgb = true

		piece.to_car = to_car_root * mesh_node.global_transform
		piece.from_car = piece.to_car.affine_inverse()
		piece.turn = Quaternion(piece.to_car.basis.orthonormalized())

		piece.bounds = piece.to_car * mesh_node.get_aabb()
		_all_bounds = piece.bounds if pieces.is_empty() else _all_bounds.merge(piece.bounds)

		pieces.append(piece)
		_queue.append(piece)


func use_definition(definition: CarDefinition) -> void:
	_crush_share = definition.crush_share
	_small_dent_m = definition.small_dent_m
	_crumple_zone_m = definition.crumple_zone_m


func is_prepared() -> bool:
	for piece in pieces:
		if not piece.ready and not piece.skip:
			return false

	return true


func has_work() -> bool:
	if not _hits.is_empty() or not _jobs.is_empty() or _group >= 0:
		return true

	if _hull_due or _hull_restore:
		return true

	for piece in pieces:
		if piece.dirty or piece.waiting or piece.animating:
			return true

	return false


func copy_pieces(from: CarDeformer) -> void:
	for i in range(pieces.size()):
		var piece: Piece = pieces[i]
		var done: Piece = from.pieces[i]

		piece.skip = done.skip
		if piece.skip:
			continue

		for field in SHARED_FIELDS:
			piece.set(field, done.get(field))

		piece.pos = done.rest_pos.duplicate()
		piece.normal = done.auth_normal.duplicate()
		piece.tangent = done.auth_tangent.duplicate()

		piece.w_pos = done.w_rest.duplicate()

		var welds: int = done.w_rest.size()
		piece.w_dirt.resize(welds)
		piece.w_grit.resize(welds)
		piece.w_scrape.resize(welds)
		piece.w_stamp.resize(welds)

		piece.t_stamp.resize(int(done.index.size() / 3.0))
		piece.face = done.face.duplicate()

		piece.color.resize(piece.pos.size())
		piece.color.fill(Color.WHITE)

		piece.shown_pos = piece.pos
		piece.shown_normal = piece.normal
		piece.shown_tangent = piece.tangent

		piece.stage = done.stage
		piece.ready = true

	_queue.clear()
	_next_prepare = pieces.size()


func release() -> void:
	_stop_threads()

	if is_instance_valid(_car) and _car.tree_exiting.is_connected(_stop_threads):
		_car.tree_exiting.disconnect(_stop_threads)


func step() -> void:
	_ticks += 1
	_clock += 1.0 / float(Engine.physics_ticks_per_second)

	_prepare_pieces()

	_start_crashes()
	_run_jobs()
	_slide()

	_upload_pieces()
	_follow_with_hull()


func _stop_threads() -> void:
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
		_group_job = null

	for piece in pieces:
		if piece.task >= 0:
			WorkerThreadPool.wait_for_task_completion(piece.task)
			piece.task = -1


func is_busy() -> bool:
	if _group >= 0 and not WorkerThreadPool.is_group_task_completed(_group):
		return true

	for piece in pieces:
		if piece.task >= 0 and not WorkerThreadPool.is_task_completed(piece.task):
			return true

	return false


func repair() -> void:
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
		_group_job = null

	_jobs.clear()
	_hits.clear()
	_applied.clear()

	for spot in _wheels:
		spot.moved = Vector3.ZERO

	_hull_due = false
	_hull_restore = true
	_hull_queue.clear()

	for piece in pieces:
		if not piece.ready or not piece.deformed:
			continue

		piece.pos = piece.rest_pos.duplicate()
		piece.normal = piece.auth_normal.duplicate()
		piece.tangent = piece.auth_tangent.duplicate()

		piece.w_pos = piece.w_rest.duplicate()

		piece.w_dirt.fill(0.0)
		piece.w_grit.fill(0.0)
		piece.w_scrape.fill(0.0)

		piece.color.fill(Color.WHITE)

		piece.face = piece.rest_face.duplicate()

		piece.worn = false
		piece.deformed = false
		piece.dirty = true

		piece.reach = 0.0


func dent(
	_part_name: String,
	points: PackedVector3Array,
	direction: Vector3,
	delta_v: float,
	from_car: bool = false,
) -> void:
	if points.is_empty() or direction.is_zero_approx():
		return

	var push: Vector3 = direction.normalized()

	var middle: Vector3 = Vector3.ZERO
	for point in points:
		middle += point

	middle /= float(points.size())

	if push.dot(_car.center_of_mass - middle) < 0.0:
		push = -push

	if _hits.is_empty():
		_first_hit = _clock

	_hits.append(
		{
			"points": points,
			"push": push,
			"middle": middle,
			"delta_v": delta_v,
			"gain": CAR_HIT_GAIN if from_car else 1.0,
		}
	)


func _start_crashes() -> void:
	if _hits.is_empty() or _clock - _first_hit < SAME_CRASH_S:
		return

	var crashes: Array[Dictionary] = []

	for hit in _hits:
		var merged: bool = false

		for crash in crashes:
			if (
				(crash["push"] as Vector3).dot(hit["push"]) > SAME_CRASH_ALIGNMENT
				and absf(
					((crash["middle"] as Vector3) - (hit["middle"] as Vector3)).dot(hit["push"])
				)
				< SAME_CRASH_M
			):
				crash["points"] = (crash["points"] as PackedVector3Array) + (
					hit["points"] as PackedVector3Array
				)
				crash["delta_v"] += hit["delta_v"]
				crash["gain"] = maxf(crash["gain"], hit["gain"])

				merged = true
				break

		if not merged:
			crashes.append(hit.duplicate())

	_hits.clear()

	for crash in crashes:
		crashed.emit(crash["points"], crash["push"], crash["delta_v"])

		if GameSettings.body_damage():
			_start_job(crash["points"], crash["push"], crash["delta_v"] * crash["gain"])


func _start_job(points: PackedVector3Array, push: Vector3, delta_v: float) -> void:
	if _jobs.size() >= MAX_JOBS:
		return

	var main: int = push.abs().max_axis_index()
	if absf(push[main]) > STRAIGHT_ALIGNMENT:
		var straight := Vector3.ZERO
		straight[main] = signf(push[main])
		push = straight

	var touch: PackedVector3Array = _probe(points, push)

	var job := Job.new()
	job.push = push

	var axes: Basis = push_axes(push)
	job.side = axes.x
	job.up = axes.y

	var side_low: float = INF
	var side_high: float = -INF

	var up_low: float = INF
	var up_high: float = -INF

	job.plane = INF
	job.axis = Vector3.ZERO

	for point in touch:
		var a: float = point.dot(job.side)
		var b: float = point.dot(job.up)

		side_low = minf(side_low, a)
		side_high = maxf(side_high, a)

		up_low = minf(up_low, b)
		up_high = maxf(up_high, b)

		job.plane = minf(job.plane, point.dot(push))
		job.axis += point

	job.axis /= float(touch.size())

	job.center_side = (side_low + side_high) * 0.5
	job.center_up = (up_low + up_high) * 0.5
	job.half_side = (side_high - side_low) * 0.5
	job.half_up = (up_high - up_low) * 0.5

	var surface: Vector2 = _surface(job)
	job.plane = maxf(job.plane, surface.x)

	var already: float = maxf(job.plane - surface.y, 0.0) if surface.y < INF else 0.0
	job.zone = _zone_left(job)

	var width: float = clampf(side_high - side_low, MIN_WIDTH_M, MAX_WIDTH_M)
	var reach: float = job.zone * MAX_STRAIN

	var small_m: float = _small_dent_m * smoothstep(
		0.0,
		SMALL_DENT_FULL_MPS,
		delta_v - DENT_FROM_MPS,
	)

	job.crush = reach * tanh((_crush_m(delta_v, width, already) + small_m) / reach)
	if job.crush < 0.005:
		return

	job.edge = minf(EDGE_M + EDGE_PER_CRUSH * job.crush, MAX_EDGE_REACH_M)

	var full_crush: float = _crush_m(delta_v, width, 0.0) / _crush_share
	job.grit = smoothstep(0.02, GRIT_FULL_CRUSH_M, full_crush)

	_block_wheels(job)
	_queue_job(job)


func add_wheel(wheel: Wheel) -> void:
	var spot := WheelSpot.new()
	spot.wheel = wheel
	spot.built = _car.to_local(wheel.global_position)
	spot.radius = wheel.suspension_config.wheel_radius
	spot.width = wheel.suspension_config.width_m()

	_wheels.append(spot)


func wheel_moved(wheel: Wheel) -> Vector3:
	for spot in _wheels:
		if spot.wheel == wheel:
			return spot.moved

	return Vector3.ZERO


func _block_wheels(job: Job) -> void:
	if absf(job.push.y) > STRAIGHT_ALIGNMENT:
		return

	var flat := Vector3(job.push.x, 0.0, job.push.z)
	var limit := Vector3(MAX_WHEEL_IN_M, 0.0, MAX_WHEEL_BACK_M)

	for spot in _wheels:
		var center: Vector3 = spot.built + spot.moved

		if not is_instance_valid(spot.wheel) or spot.wheel.detached:
			continue

		center.y = _car.to_local(spot.wheel.hub_world_position()).y

		var depth: float = center.dot(job.push) - job.plane
		if depth - spot.radius >= job.zone:
			continue

		var move: float = 0.0
		if depth < job.zone:
			move = job.crush * minf(1.0 - depth / job.zone, 1.0) * _edge_weight(job, center)

		for axis in [0, 2]:
			if absf(flat[axis]) > 0.01:
				var room: float = limit[axis] - spot.moved[axis] * signf(flat[axis])
				move = minf(move, maxf(room, 0.0) / absf(flat[axis]))

		var block := WheelBlock.new()
		block.center = center
		block.radius = spot.radius + TIRE_ROOM_M
		block.half = spot.width * 0.5 + TIRE_ROOM_M
		block.move = move
		block.sideways = absf(job.push.x) > absf(job.push.z)

		block.area = _block_area(block, maxf(job.crush * 1.3, move) / TIRE_GAP_KEEP)

		job.blocks.append(block)
		spot.moved += flat * move


func _block_area(block: WheelBlock, reach: float) -> AABB:
	var outer: float = block.radius + TIRE_SOFT_M

	var low := Vector3(block.half + reach, outer, outer)
	var high: Vector3 = low

	if not block.sideways:
		low = Vector3(block.half + TIRE_SOFT_M, outer, block.radius + reach)
		high = low

		if block.center.x > 0.0:
			high.x = SIDE_OPEN_M
		else:
			low.x = SIDE_OPEN_M

	return AABB(block.center - low, low + high)


func _tire_hold(block: WheelBlock, point: Vector3) -> float:
	var from: Vector3 = point - block.center
	var outer: float = block.radius + TIRE_SOFT_M

	if block.sideways:
		var around: float = Vector2(from.y, from.z).length()
		if around >= outer or point.x * block.center.x <= 0.0:
			return 0.0

		return 1.0 - smoothstep(block.radius, outer, around)

	var height: float = absf(from.y)
	var inward: float = absf(block.center.x) - block.half - point.x * signf(block.center.x)
	if height >= outer or inward >= TIRE_SOFT_M:
		return 0.0

	return (
		(1.0 - smoothstep(block.radius, outer, height))
		* (1.0 - smoothstep(0.0, TIRE_SOFT_M, inward))
	)


func _against_tire(block: WheelBlock, point: Vector3, push: Vector3, along: float) -> float:
	var from: Vector3 = point - block.center

	var chord: float = block.half
	if not block.sideways:
		chord = sqrt(maxf(block.radius * block.radius - from.y * from.y, 0.0))

	var ahead: float = -from.dot(push)
	var gap: float = (absf(ahead) - chord) * TIRE_GAP_KEEP

	if gap <= 0.0:
		return block.move

	if ahead >= 0.0:
		return minf(along, block.move + gap)

	return maxf(along, block.move - gap)


func _queue_job(job: Job) -> void:
	var far: float = job.plane + job.zone
	for block in job.blocks:
		if block.move > 0.0:
			far = maxf(far, block.center.dot(job.push) + block.radius + block.move / TIRE_GAP_KEEP)

	var corners: Array[Vector3] = []
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			for c in [job.plane - AHEAD_M, far]:
				corners.append(
					job.side * (job.center_side + a * (job.half_side + job.edge))
					+ job.up * (job.center_up + b * (job.half_up + job.edge)) + job.push * c
				)

	job.box = AABB(corners[0], Vector3.ZERO)
	for corner in corners:
		job.box = job.box.expand(corner)

	for piece in pieces:
		if not piece.skip and piece.bounds.grow(piece.reach).intersects(job.box):
			job.pieces.append(piece)

	job.pieces.sort_custom(
		func(a: Piece, b: Piece) -> bool:
			return a.bounds.get_center().distance_squared_to(job.axis) < b \
					.bounds \
					.get_center() \
					.distance_squared_to(job.axis),
	)

	_jobs.append(job)


func _surface(job: Job) -> Vector2:
	var found := Vector2(INF, INF)

	for child in _car.get_children():
		var node := child as CollisionShape3D
		if node == null or not node.shape is ConvexPolygonShape3D:
			continue

		var now: PackedVector3Array = (node.shape as ConvexPolygonShape3D).points
		var built: PackedVector3Array = _hull_shapes.get(node, now)

		found.x = minf(found.x, _front_of(job, node.transform, now))
		found.y = minf(found.y, _front_of(job, node.transform, built))

	if found.x == INF:
		found.x = job.plane

	return found


func _front_of(job: Job, frame: Transform3D, points: PackedVector3Array) -> float:
	var front: float = INF

	for point in points:
		var at: Vector3 = frame * point

		if (
			absf(at.dot(job.side) - job.center_side) <= job.half_side
			and absf(at.dot(job.up) - job.center_up) <= job.half_up
		):
			front = minf(front, at.dot(job.push))

	return front


func _zone_left(job: Job) -> float:
	var push: Vector3 = job.push
	var upright: float = ROOF_ZONE_M if push.y < 0.0 else FLOOR_ZONE_M

	var zone: float = (
		_crumple_zone_m * push.z * push.z
		+ SIDE_ZONE_M * push.x * push.x + upright * push.y * push.y
	)

	var surface: float = INF
	for i in range(8):
		surface = minf(surface, _all_bounds.get_endpoint(i).dot(push))

	return clampf(surface + zone - job.plane, STIFF_ZONE_M, maxf(zone, STIFF_ZONE_M))


func _edge_weight(job: Job, point: Vector3) -> float:
	var across: float = maxf(absf(point.dot(job.side) - job.center_side) - job.half_side, 0.0)
	var over: float = maxf(absf(point.dot(job.up) - job.center_up) - job.half_up, 0.0)

	return 1.0 - smoothstep(0.0, job.edge, sqrt(across * across + over * over))


static func push_axes(push: Vector3) -> Basis:
	var side: Vector3 = push.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT

	side = side.normalized()

	return Basis(side, push.cross(side).normalized(), push)


func _probe(points: PackedVector3Array, push: Vector3) -> PackedVector3Array:
	var space: PhysicsDirectSpaceState3D = _car.get_world_3d().direct_space_state
	if space == null:
		return points

	var axes: Basis = push_axes(push)
	var side: Vector3 = axes.x
	var up: Vector3 = axes.y

	var plane: float = INF
	var middle: Vector3 = Vector3.ZERO

	for point in points:
		plane = minf(plane, point.dot(push))
		middle += point

	middle /= float(points.size())
	var base: Vector3 = middle + push * (plane - middle.dot(push))

	var found: PackedVector3Array = points.duplicate()

	var inside: AABB = _all_bounds.grow(0.1)
	var skip: Array[RID] = [_car.get_rid()]

	for i in range(-PROBE_STEPS_SIDE, PROBE_STEPS_SIDE + 1):
		for j in range(-PROBE_STEPS_UP, PROBE_STEPS_UP + 1):
			var spot: Vector3 = base + side * (float(i) * PROBE_STEP_M) + up * (
				float(j) * PROBE_STEP_M
			)

			if not inside.has_point(spot):
				continue

			var from: Vector3 = _car.to_global(spot + push * PROBE_LEAD_M)
			var to: Vector3 = _car.to_global(spot - push * PROBE_LEAD_M)

			var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, skip)
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				continue

			var hit_at: Vector3 = _car.to_local(hit["position"])
			if absf(hit_at.dot(push) - plane) <= PROBE_TOLERANCE_M:
				found.append(hit_at)

	return found


func _crush_m(delta_v: float, width_m: float, already_m: float) -> float:
	var felt: float = delta_v - DENT_FROM_MPS
	if felt <= 0.0:
		return 0.0

	var approach: float = felt / (1.0 + RESTITUTION)
	var energy: float = 0.5 * _car.mass * approach * approach * (1.0 - RESTITUTION * RESTITUTION)

	var before_m: float = already_m
	var stored: float = CRUSH_A_N_PER_M + CRUSH_B_N_PER_M2 * before_m

	var total: float = (
		stored * stored - CRUSH_A_N_PER_M * CRUSH_A_N_PER_M
		+ 2.0 * CRUSH_B_N_PER_M2 * energy / width_m
	)
	var after_m: float = (sqrt(maxf(total, 0.0)) - CRUSH_A_N_PER_M) / CRUSH_B_N_PER_M2

	return maxf(after_m - before_m, 0.0) * _crush_share


func _work() -> void:
	var stop: int = Time.get_ticks_usec() + BUDGET_USEC

	while not _jobs.is_empty() and Time.get_ticks_usec() < stop:
		var job: Job = _jobs[0]

		if job.next >= job.pieces.size():
			_finish_job(_jobs.pop_front())
			continue

		var piece: Piece = job.pieces[job.next]

		if not piece.ready:
			_prepare(piece)

		if not job.started:
			job.started = true

			if piece.ready and not job.carve:
				var cells: Array[Vector3i] = _cells_in(piece, job)
				job.low = cells[0]
				job.high = cells[1]

			job.slab = job.low.x

		if piece.ready:
			if job.carve:
				_carve_piece(piece, job, job.next)
			elif job.slab <= job.high.x:
				_crush_slab(piece, job, job.slab, job.low, job.high)

		job.slab += 1

		if job.carve or job.slab > job.high.x or not piece.ready:
			job.next += 1
			job.started = false

			if piece.deformed and not job.carve:
				piece.dirty = true


func _cells_in(piece: Piece, job: Job) -> Array[Vector3i]:
	var area: AABB = job.box.grow(piece.reach).intersection(piece.bounds.grow(CELL_M))
	var cells: Array[Vector3i] = [
		Vector3i((area.position / CELL_M).floor()),
		Vector3i((area.end / CELL_M).floor()),
	]

	return cells


func _crush_slab(piece: Piece, job: Job, x: int, low: Vector3i, high: Vector3i) -> void:
	var push: Vector3 = job.push
	var side: Vector3 = job.side
	var up: Vector3 = job.up

	var plane: float = job.plane
	var crush: float = job.crush

	var zone: float = job.zone
	var edge: float = job.edge

	var center_side: float = job.center_side
	var center_up: float = job.center_up

	var half_side: float = job.half_side
	var half_up: float = job.half_up

	var fold_height: float = minf(crush * FOLD_PER_CRUSH, MAX_FOLD_M)
	var fold_at: float = zone * FOLD_AT

	var scuff: float = clampf(crush * 5.0, 0.0, 1.0)
	var job_grit: float = job.grit

	var blocks: Array[WheelBlock] = []
	var wheel_area := AABB()

	for shared in job.blocks:
		wheel_area = shared.area if blocks.is_empty() else wheel_area.merge(shared.area)
		blocks.append(shared.copy())

	var cells: Dictionary = piece.cells

	var rest_of: PackedVector3Array = piece.w_rest
	var now_of: PackedVector3Array = piece.w_pos

	var normal_of: PackedVector3Array = piece.w_normal_rest
	var rough_of: PackedFloat32Array = piece.w_rough

	var dirt_of: PackedFloat32Array = piece.w_dirt
	var grit_of: PackedFloat32Array = piece.w_grit
	var scrape_of: PackedFloat32Array = piece.w_scrape

	var jag_of: PackedVector3Array = piece.w_jag

	var furthest: float = piece.reach
	var moved := PackedInt32Array()
	var worn: bool = false

	for y in range(low.y, high.y + 1):
		for z in range(low.z, high.z + 1):
			var list: Variant = cells.get(Vector3i(x, y, z))
			if list == null:
				continue

			for w in list:
				var now: Vector3 = now_of[w]

				var depth: float = now.dot(push) - plane
				if depth < -AHEAD_M:
					continue

				var across: float = maxf(absf(now.dot(side) - center_side) - half_side, 0.0)
				var over: float = maxf(absf(now.dot(up) - center_up) - half_up, 0.0)
				var aside: float = sqrt(across * across + over * over)

				var weight: float = 0.0
				if depth < zone and aside < edge:
					weight = 1.0 - smoothstep(0.0, edge, aside)

				var grit: float = 0.0
				if aside < GRIT_EDGE_M and depth < GRIT_DEPTH_M:
					grit = (
						job_grit * (1.0 - smoothstep(0.0, GRIT_EDGE_M, aside))
						* (1.0 - smoothstep(GRIT_DEPTH_M * 0.4, GRIT_DEPTH_M, depth))
					)

				var shift: float = crush * minf(1.0 - depth / zone, 1.15) * weight
				var near_wheel: bool = wheel_area.has_point(now)
				if shift < LEAST_SHIFT_M and grit < LEAST_GRIT and not near_wheel:
					continue

				var rest: Vector3 = rest_of[w]
				var offset: Vector3 = now - rest

				var done: float = clampf(offset.dot(push), 0.0, CRINKLE_UP_TO_M)
				var fresh: float = clampf(done + shift, 0.0, CRINKLE_UP_TO_M) - done

				var along: float = shift + fresh * rough_of[w * 2] * CRINKLE_ALONG
				var free: float = 1.0

				if near_wheel:
					for block in blocks:
						if not block.area.has_point(now):
							continue

						var hold: float = _tire_hold(block, now)
						if hold > 0.0:
							along = lerpf(along, _against_tire(block, now, push, along), hold)
							free *= 1.0 - hold

				if (shift < LEAST_SHIFT_M and grit < LEAST_GRIT and absf(along) < LEAST_SHIFT_M):
					continue

				var normal: Vector3 = normal_of[w]

				var outward: Vector3 = Vector3.UP
				if absf(normal.y) <= 0.6:
					outward = Vector3(rest.x, 0.0, rest.z)
					outward -= push * outward.dot(push)
					outward = outward.normalized()

				now += push * along
				now += outward * (fresh * rough_of[w * 2 + 1] * CRINKLE_ASIDE * free)

				var parallel: float = 1.0 - absf(normal.dot(push))
				var hump: float = 1.0 - absf(depth - fold_at) / FOLD_HALF_M

				if hump > 0.0:
					var fold: float = fold_height * hump * weight * free * parallel * parallel
					now += outward * maxf(fold - maxf(offset.dot(outward), 0.0), 0.0)

				if grit >= LEAST_GRIT:
					var before: float = grit_of[w]
					var after: float = 1.0 - (1.0 - before) * (1.0 - grit)

					now += jag_of[w] * ((after - before) * JAG_M * free)
					grit_of[w] = after

				var scrape: float = (
					job_grit * (1.0 - smoothstep(0.0, SCRAPE_EDGE_M, aside))
					* (1.0 - smoothstep(SCRAPE_DEPTH_M * 0.5, SCRAPE_DEPTH_M, depth))
					* smoothstep(0.35, 0.75, absf(normal.dot(push)))
				)

				if scrape > scrape_of[w]:
					scrape_of[w] = scrape
					worn = worn or scrape > VISIBLE_GRIT

				var near: float = clampf(1.0 - depth / SCUFF_DEPTH_M, 0.0, 1.0)

				furthest = maxf(furthest, (now - rest).length())
				if piece.foot == Vector3.ZERO:
					now_of[w] = now

				dirt_of[w] = minf(1.0, dirt_of[w] + weight * near * scuff)

				moved.append(w)

	if moved.is_empty():
		return

	piece.reach = furthest
	piece.worn = piece.worn or worn

	_refresh(piece, moved)

	piece.deformed = true


func carve(
	center: Vector3,
	axis: Vector3,
	radius: float,
	half_width: float,
	max_push_m: float = CARVE_MAX_M,
) -> bool:
	if _jobs.size() >= MAX_JOBS:
		return false

	var job := Job.new()
	job.carve = true

	job.tire_radius = radius + CARVE_CLEARANCE_M
	job.tire_half = half_width + CARVE_CLEARANCE_M
	job.tire_push = max_push_m

	var span: float = sqrt(job.tire_radius * job.tire_radius + job.tire_half * job.tire_half)
	var now: Transform3D = _car.global_transform

	for piece in pieces:
		if piece.skip or not is_instance_valid(piece.node):
			continue

		var to_piece: Transform3D = piece.to_car * piece.node.global_transform.affine_inverse() * now
		var spot: Vector3 = to_piece * center

		if not piece.bounds.grow(piece.reach + span).has_point(spot):
			continue

		if not piece.ready:
			return false

		job.pieces.append(piece)
		job.tire_center.append(spot)
		job.tire_axis.append((to_piece.basis * axis).normalized())

	if job.pieces.is_empty():
		return true

	_jobs.append(job)

	return true


func _carve_piece(piece: Piece, job: Job, index: int) -> void:
	var center: Vector3 = job.tire_center[index]
	var axis: Vector3 = job.tire_axis[index]

	var radius: float = job.tire_radius
	var half: float = job.tire_half
	var most: float = job.tire_push

	var cells: Dictionary = piece.cells

	var rest_of: PackedVector3Array = piece.w_rest
	var now_of: PackedVector3Array = piece.w_pos
	var dirt_of: PackedFloat32Array = piece.w_dirt

	var furthest: float = piece.reach

	var room := Vector3.ZERO
	for i in range(3):
		room[i] = absf(axis[i]) * half + sqrt(maxf(1.0 - axis[i] * axis[i], 0.0)) * radius

	room += Vector3.ONE * (furthest + 0.02)

	var low := Vector3i(((center - room) / CELL_M).floor())
	var high := Vector3i(((center + room) / CELL_M).floor())

	var moved := PackedInt32Array()

	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var list: Variant = cells.get(Vector3i(x, y, z))
				if list == null:
					continue

				for w in list:
					var from_center: Vector3 = now_of[w] - center

					var along: float = from_center.dot(axis)
					if absf(along) >= half:
						continue

					var radial: Vector3 = from_center - axis * along
					var distance: float = radial.length()
					if distance >= radius:
						continue

					var out_round: float = radius + CARVE_OVERSHOOT_M - distance
					var out_side: float = half + CARVE_OVERSHOOT_M - absf(along)

					var target: Vector3
					var depth: float

					if out_round < out_side and distance > 0.001:
						target = center + axis * along + radial / distance * (
							radius + CARVE_OVERSHOOT_M
						)
						depth = out_round
					else:
						target = center + radial + axis * (
							(half + CARVE_OVERSHOOT_M) * (1.0 if along >= 0.0 else -1.0)
						)
						depth = out_side

					var rest: Vector3 = rest_of[w]
					var offset: Vector3 = target - rest
					var allowed: float = maxf(most, (now_of[w] - rest).length())

					if offset.length() > allowed:
						offset = offset.normalized() * allowed

					furthest = maxf(furthest, offset.length())
					now_of[w] = rest + offset
					dirt_of[w] = minf(1.0, dirt_of[w] + depth * 12.0)

					moved.append(w)

	if moved.is_empty():
		return

	piece.reach = furthest
	_refresh(piece, moved)

	piece.deformed = true
	piece.dirty = true


func _refresh(piece: Piece, moved: PackedInt32Array) -> void:
	piece.stamp += 1
	var stamp: int = piece.stamp

	var index: PackedInt32Array = piece.index
	var weld: PackedInt32Array = piece.weld

	var tri_start: PackedInt32Array = piece.w_tri_start
	var tris: PackedInt32Array = piece.w_tris

	var vert_start: PackedInt32Array = piece.w_vert_start
	var verts: PackedInt32Array = piece.w_verts

	var tri_seen: PackedInt32Array = piece.t_stamp
	var weld_seen: PackedInt32Array = piece.w_stamp

	var welded: PackedVector3Array = piece.w_pos
	var rest_normal: PackedVector3Array = piece.w_normal_rest

	var dirt: PackedFloat32Array = piece.w_dirt
	var grit: PackedFloat32Array = piece.w_grit
	var scrape: PackedFloat32Array = piece.w_scrape

	var painted: bool = piece.painted
	var faces: PackedVector3Array = piece.face

	var around := PackedInt32Array()

	for w in moved:
		for k in range(tri_start[w], tri_start[w + 1]):
			var t: int = tris[k]
			if tri_seen[t] == stamp:
				continue

			tri_seen[t] = stamp

			var wa: int = weld[index[t * 3]]
			var wb: int = weld[index[t * 3 + 1]]
			var wc: int = weld[index[t * 3 + 2]]

			var a: Vector3 = welded[wa]
			faces[t] = (welded[wb] - a).cross(welded[wc] - a)

			if weld_seen[wa] != stamp:
				weld_seen[wa] = stamp
				around.append(wa)

			if weld_seen[wb] != stamp:
				weld_seen[wb] = stamp
				around.append(wb)

			if weld_seen[wc] != stamp:
				weld_seen[wc] = stamp
				around.append(wc)

	var turn: Quaternion = piece.turn
	var rotation_back: Quaternion = turn.inverse()

	var pos: PackedVector3Array = piece.pos
	var normal: PackedVector3Array = piece.normal
	var tangents: PackedFloat32Array = piece.tangent
	var color: PackedColorArray = piece.color

	var auth_normal: PackedVector3Array = piece.auth_normal
	var auth_tangent: PackedFloat32Array = piece.auth_tangent
	var has_tangents: bool = not auth_tangent.is_empty()

	for w in around:
		var now: Vector3 = Vector3.ZERO

		for k in range(tri_start[w], tri_start[w + 1]):
			now += faces[tris[k]]

		var tilt: Quaternion = Quaternion.IDENTITY

		if now.length_squared() > 0.0000000001:
			now = now.normalized()

			if rest_normal[w].dot(now) > -0.95:
				tilt = rotation_back * Quaternion(rest_normal[w], now) * turn

		var shade: Color = Color.WHITE.lerp(SCUFF_COLOR, dirt[w] * 0.85)
		if painted:
			shade.a = 1.0 - grit[w]
			shade.a = 1.0 - scrape[w]

		if grit[w] > 0.0:
			tilt = Quaternion.IDENTITY.slerp(tilt, 1.0 + grit[w] * CREASE_SHARPEN)

		for k in range(vert_start[w], vert_start[w + 1]):
			var v: int = verts[k]

			pos[v] = welded[w]
			normal[v] = tilt * auth_normal[v]
			color[v] = shade

			if has_tangents:
				var tangent: Vector3 = tilt * Vector3(
					auth_tangent[v * 4],
					auth_tangent[v * 4 + 1],
					auth_tangent[v * 4 + 2],
				)

				tangents[v * 4] = tangent.x
				tangents[v * 4 + 1] = tangent.y
				tangents[v * 4 + 2] = tangent.z


func _hash(x: int, y: int, z: int) -> float:
	var h: int = x * 374761393 + y * 668265263 + z * 1274126177
	h = (h ^ (h >> 13)) * 1103515245
	h = h ^ (h >> 16)

	return float(h & 0xFFFF) / 32767.5 - 1.0


func _value_noise(point: Vector3, scale: float) -> float:
	var scaled: Vector3 = point * scale
	var corner: Vector3 = scaled.floor()

	var t: Vector3 = scaled - corner
	t = t * t * (Vector3.ONE * 3.0 - t * 2.0)

	var x: int = int(corner.x)
	var y: int = int(corner.y)
	var z: int = int(corner.z)

	var low_front: float = lerpf(_hash(x, y, z), _hash(x + 1, y, z), t.x)
	var high_front: float = lerpf(_hash(x, y + 1, z), _hash(x + 1, y + 1, z), t.x)

	var low_back: float = lerpf(_hash(x, y, z + 1), _hash(x + 1, y, z + 1), t.x)
	var high_back: float = lerpf(_hash(x, y + 1, z + 1), _hash(x + 1, y + 1, z + 1), t.x)

	return lerpf(lerpf(low_front, high_front, t.y), lerpf(low_back, high_back, t.y), t.z)


func _upload(piece: Piece) -> void:
	piece.dirty = false

	if not is_instance_valid(piece.node):
		return

	piece.anim_pos = piece.pos
	piece.anim_normal = piece.normal
	piece.anim_tangent = piece.tangent

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)

	arrays[Mesh.ARRAY_VERTEX] = piece.from_car * piece.shown_pos
	arrays[Mesh.ARRAY_NORMAL] = piece.shown_normal
	arrays[Mesh.ARRAY_COLOR] = piece.color
	arrays[Mesh.ARRAY_INDEX] = _kept(piece)

	var shape: Array = []
	shape.resize(Mesh.ARRAY_MAX)

	shape[Mesh.ARRAY_VERTEX] = piece.from_car * piece.anim_pos
	shape[Mesh.ARRAY_NORMAL] = piece.anim_normal

	if not piece.tangent.is_empty():
		arrays[Mesh.ARRAY_TANGENT] = piece.shown_tangent
		shape[Mesh.ARRAY_TANGENT] = piece.anim_tangent

	if not piece.uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = piece.uv

	if not piece.uv2.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = piece.uv2

	if piece.mesh == null:
		piece.mesh = ArrayMesh.new()

	piece.mesh.clear_surfaces()
	piece.mesh.clear_blend_shapes()

	piece.mesh.add_blend_shape(&"bend")
	piece.mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED

	var format: int = 0
	if piece.painted:
		arrays[Mesh.ARRAY_CUSTOM0] = piece.rest_floats
		format = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

	if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		piece.node.visible = false
		return

	piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape], { }, format)
	piece.mesh.surface_set_material(0, piece.material)

	if piece.painted:
		piece.node.material_overlay = _overlay(piece)

	if piece.node.mesh != piece.mesh:
		piece.node.mesh = piece.mesh

	piece.node.set_blend_shape_value(0, 0.0)

	piece.waiting = true


func hide_tag(tag: int) -> void:
	if _gone.is_empty():
		_gone.resize(TAGS)

	_gone[tag] = 1

	for piece in pieces:
		if piece.ready and _has_tag(piece, tag):
			piece.dirty = true


func extract(tag: int) -> ArrayMesh:
	var made := ArrayMesh.new()

	for piece in pieces:
		if not piece.ready or not _has_tag(piece, tag):
			continue

		var placed: Dictionary = { }

		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()

		var colors := PackedColorArray()
		var uvs := PackedVector2Array()
		var index := PackedInt32Array()

		for r in range(0, piece.runs.size(), 3):
			if piece.runs[r + 2] != tag:
				continue

			for corner in range(piece.runs[r] * 3, piece.runs[r + 1] * 3):
				var v: int = piece.index[corner]
				var to: int = placed.get(v, -1)

				if to < 0:
					to = points.size()
					placed[v] = to
					points.append(piece.pos[v])
					normals.append(piece.normal[v])
					colors.append(piece.color[v])

					if not piece.tangent.is_empty():
						tangents.append_array(piece.tangent.slice(v * 4, v * 4 + 4))

					if not piece.uv.is_empty():
						uvs.append(piece.uv[v])

				index.append(to)

		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = index

		if not tangents.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = tangents

		if not uvs.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = uvs

		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(made.get_surface_count() - 1, piece.material)

	return made


func _has_tag(piece: Piece, tag: int) -> bool:
	for r in range(2, piece.runs.size(), 3):
		if piece.runs[r] == tag:
			return true

	return false


func _kept(piece: Piece) -> PackedInt32Array:
	if _gone.is_empty() or piece.runs.is_empty():
		return piece.index

	var kept := PackedInt32Array()

	for r in range(0, piece.runs.size(), 3):
		if _gone[piece.runs[r + 2]] == 0:
			kept.append_array(piece.index.slice(piece.runs[r] * 3, piece.runs[r + 1] * 3))

	return kept


func _upload_pieces() -> void:
	if _group >= 0:
		return

	var stop: int = Time.get_ticks_usec() + UPLOAD_BUDGET_USEC

	for piece in pieces:
		if piece.dirty and not piece.animating:
			_upload(piece)

			if Time.get_ticks_usec() > stop:
				break

	if _uploading():
		return

	for piece in pieces:
		if piece.waiting:
			piece.waiting = false
			piece.animating = true
			piece.progress = 0.0


func _uploading() -> bool:
	for piece in pieces:
		if piece.dirty and not piece.animating:
			return true

	return false


func _slide() -> void:
	var phys_step: float = 1.0 / float(Engine.physics_ticks_per_second) / ANIMATION_S

	for piece in pieces:
		if not piece.animating:
			continue

		piece.progress = minf(piece.progress + phys_step, 1.0)

		if is_instance_valid(piece.node):
			piece.node.set_blend_shape_value(
				0,
				piece.progress * piece.progress * (3.0 - 2.0 * piece.progress),
			)

		if piece.progress >= 1.0:
			piece.animating = false

			piece.shown_pos = piece.anim_pos
			piece.shown_normal = piece.anim_normal
			piece.shown_tangent = piece.anim_tangent

			piece.anim_pos = PackedVector3Array()
			piece.anim_normal = PackedVector3Array()
			piece.anim_tangent = PackedFloat32Array()


func _prepare_pieces() -> void:
	if _ticks <= START_AFTER_TICKS:
		return

	if not _threaded:
		if not _queue.is_empty():
			var next: Piece = _queue[0]

			if next.ready or next.skip or _prepare_stage(next):
				_queue.pop_front()

		return

	for piece in pieces:
		if piece.task >= 0 and WorkerThreadPool.is_task_completed(piece.task):
			WorkerThreadPool.wait_for_task_completion(piece.task)

			piece.task = -1
			piece.busy = false

	while _next_prepare < pieces.size():
		var piece: Piece = pieces[_next_prepare]
		_next_prepare += 1

		if piece.ready or piece.skip or piece.busy:
			continue

		_attach(piece)

		piece.stage = 0
		piece.busy = true
		piece.task = WorkerThreadPool.add_task(_prepare_in_thread.bind(piece), false, "car piece")

		break


func _prepare_in_thread(piece: Piece) -> void:
	while not piece.ready and not piece.skip:
		_prepare_stage(piece)


func _run_jobs() -> void:
	if not _threaded:
		if not on_hold:
			_work()

		return

	if _group >= 0:
		if not WorkerThreadPool.is_group_task_completed(_group):
			return

		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1

		_finish_job(_group_job)
		_group_job = null

		return

	if _jobs.is_empty() or _uploading():
		return

	var job: Job = _jobs[0]
	for piece in job.pieces:
		if not piece.ready and not piece.skip:
			return

	_jobs.pop_front()
	if job.pieces.is_empty():
		return

	_group_job = job
	_group = WorkerThreadPool.add_group_task(
		_dent_in_thread.bind(job),
		job.pieces.size(),
		-1,
		true,
		"car dent",
	)


func _dent_in_thread(index: int, job: Job) -> void:
	var piece: Piece = job.pieces[index]

	if not piece.ready:
		return

	if job.carve:
		_carve_piece(piece, job, index)
		return

	var cells: Array[Vector3i] = _cells_in(piece, job)
	for x in range(cells[0].x, cells[1].x + 1):
		_crush_slab(piece, job, x, cells[0], cells[1])


func _finish_job(job: Job) -> void:
	if job.carve:
		return

	for piece in job.pieces:
		if piece.deformed:
			piece.dirty = true

	_applied.append(job)
	_carry_feet()

	_hull_due = true
	_hull_restore = false
	_last_change = _clock

	dented.emit(job.box)


func _carry_feet() -> void:
	for piece in pieces:
		if piece.foot == Vector3.ZERO or not piece.ready:
			continue

		var shift: Vector3 = crushed(piece.foot) - piece.foot
		if shift.is_equal_approx(piece.w_pos[0] - piece.w_rest[0]):
			continue

		var carry := Transform3D(Basis.IDENTITY, shift)

		piece.w_pos = carry * piece.w_rest
		piece.pos = carry * piece.rest_pos

		piece.deformed = true
		piece.dirty = true


func bounds() -> AABB:
	return _all_bounds


func coat(piece: Piece, plain: Material, worn: Material) -> void:
	piece.coat = plain
	piece.worn_coat = worn

	if piece.mesh != null:
		if is_instance_valid(piece.node):
			piece.node.material_overlay = _overlay(piece)
	elif plain != null:
		piece.dirty = true


func _overlay(piece: Piece) -> Material:
	if piece.coat != null:
		return piece.worn_coat if piece.worn else piece.coat

	return CrashGrit.overlay() if piece.worn else null


func uncrushed(point: Vector3) -> Vector3:
	var guess: Vector3 = point

	for i in range(3):
		guess += point - crushed(guess)

	return guess


func crushed(point: Vector3) -> Vector3:
	for job in _applied:
		var depth: float = point.dot(job.push) - job.plane
		if depth < -AHEAD_M:
			continue

		var shift: float = 0.0
		if depth < job.zone:
			shift = job.crush * minf(1.0 - depth / job.zone, 1.15) * _edge_weight(job, point)

		for block in job.blocks:
			if not block.area.has_point(point):
				continue

			var hold: float = _tire_hold(block, point)
			if hold > 0.0:
				shift = lerpf(shift, _against_tire(block, point, job.push, shift), hold)

		point += job.push * shift

	return point


func _follow_with_hull() -> void:
	if not _hull_due and not _hull_restore:
		return

	if _clock - _last_change < SETTLE_S or not _jobs.is_empty() or _group >= 0:
		return

	if _hull_queue.is_empty():
		for child in _car.get_children():
			var node := child as CollisionShape3D

			if node == null or not node.shape is ConvexPolygonShape3D:
				continue

			if _hull_restore and not _hull_shapes.has(node):
				continue

			_hull_queue.append(node)

		if _hull_queue.is_empty():
			_hull_due = false
			_hull_restore = false

			return

	var shape_node: CollisionShape3D = _hull_queue.pop_back()

	if not _hull_shapes.has(shape_node):
		var own: ConvexPolygonShape3D = (shape_node.shape as ConvexPolygonShape3D).duplicate()
		_hull_shapes[shape_node] = own.points

		shape_node.shape = own

	var rest: PackedVector3Array = _hull_shapes[shape_node]
	var points := PackedVector3Array()
	points.resize(rest.size())

	for i in range(rest.size()):
		points[i] = rest[i] if _hull_restore else crushed(rest[i])

	(shape_node.shape as ConvexPolygonShape3D).points = points

	if _hull_queue.is_empty():
		_hull_due = false
		_hull_restore = false


func _prepare(piece: Piece) -> void:
	while not piece.ready and not piece.skip:
		_prepare_stage(piece)


func _prepare_stage(piece: Piece) -> bool:
	match piece.stage:
		0:
			if piece.source == null:
				_attach(piece)

			_read(piece)
			piece.stage = 1
		1:
			if not _split_pass(piece):
				piece.stage = 2
		2:
			_weld_table(piece)
			piece.stage = 3
		3:
			_weld_links(piece)
			piece.stage = 4
		_:
			_grid(piece)
			_finish(piece)

	return piece.ready or piece.skip


func _attach(piece: Piece) -> void:
	piece.source = piece.node.mesh

	if piece.node.has_meta(&"tags"):
		piece.tags = piece.node.get_meta(&"tags")


func _read(piece: Piece) -> void:
	var arrays: Array = piece.source.surface_get_arrays(0)

	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

	if vertices.is_empty() or indices.is_empty() or arrays[Mesh.ARRAY_NORMAL] == null:
		piece.skip = true
		return

	piece.pos = piece.to_car * vertices
	piece.index = indices
	piece.auth_normal = arrays[Mesh.ARRAY_NORMAL]

	if arrays[Mesh.ARRAY_TANGENT] != null:
		piece.auth_tangent = arrays[Mesh.ARRAY_TANGENT]

	if arrays[Mesh.ARRAY_TEX_UV] != null:
		piece.uv = arrays[Mesh.ARRAY_TEX_UV]

	if arrays[Mesh.ARRAY_TEX_UV2] != null:
		piece.uv2 = arrays[Mesh.ARRAY_TEX_UV2]


func _finish(piece: Piece) -> void:
	piece.rest_pos = piece.pos.duplicate()
	piece.rest_floats = piece.rest_pos.to_byte_array().to_float32_array()

	piece.normal = piece.auth_normal.duplicate()
	piece.tangent = piece.auth_tangent.duplicate()

	piece.color = PackedColorArray()
	piece.color.resize(piece.pos.size())
	piece.color.fill(Color.WHITE)

	piece.w_stamp = PackedInt32Array()
	piece.w_stamp.resize(piece.w_rest.size())

	piece.t_stamp = PackedInt32Array()
	piece.t_stamp.resize(int(piece.index.size() / 3.0))

	piece.rest_face = _rest_faces(piece)
	piece.face = piece.rest_face.duplicate()

	piece.shown_pos = piece.pos
	piece.shown_normal = piece.normal
	piece.shown_tangent = piece.tangent

	var from: int = 0
	for t in range(1, piece.tags.size() + 1):
		if t == piece.tags.size() or piece.tags[t] != piece.tags[from]:
			piece.runs.append_array([from, t, piece.tags[from]])
			from = t

	piece.ready = true


func _rest_faces(piece: Piece) -> PackedVector3Array:
	var faces := PackedVector3Array()
	faces.resize(int(piece.index.size() / 3.0))

	for t in range(faces.size()):
		var a: Vector3 = piece.w_rest[piece.weld[piece.index[t * 3]]]
		faces[t] = (
			piece.w_rest[piece.weld[piece.index[t * 3 + 1]]] - a
		).cross(piece.w_rest[piece.weld[piece.index[t * 3 + 2]]] - a)

	return faces


func _split_pass(piece: Piece) -> bool:
	var limit: float = piece.max_edge_m * piece.max_edge_m

	piece.passes += 1

	if piece.passes > MAX_SPLIT_PASSES:
		return false

	var count: int = piece.pos.size()
	var indices: PackedInt32Array = piece.index

	var mids: Dictionary = { }

	for t in range(0, indices.size(), 3):
		for e in range(3):
			var a: int = indices[t + e]
			var b: int = indices[t + (e + 1) % 3]

			if piece.pos[a].distance_squared_to(piece.pos[b]) > limit:
				var key: int = mini(a, b) * count + maxi(a, b)
				if not mids.has(key):
					mids[key] = _add_middle(piece, a, b)

	if mids.is_empty():
		return false

	var out := PackedInt32Array()
	var tagged: bool = not piece.tags.is_empty()
	var tags := PackedByteArray()

	for t in range(0, indices.size(), 3):
		var a: int = indices[t]
		var b: int = indices[t + 1]
		var c: int = indices[t + 2]

		var m0: int = mids.get(mini(a, b) * count + maxi(a, b), -1)
		var m1: int = mids.get(mini(b, c) * count + maxi(b, c), -1)
		var m2: int = mids.get(mini(c, a) * count + maxi(c, a), -1)

		var mask: int = (1 if m0 >= 0 else 0) | (2 if m1 >= 0 else 0) | (4 if m2 >= 0 else 0)

		match mask:
			0:
				out.append_array([a, b, c])
			1:
				out.append_array([a, m0, c, m0, b, c])
			2:
				out.append_array([a, b, m1, a, m1, c])
			4:
				out.append_array([a, b, m2, m2, b, c])
			3:
				out.append_array([m0, b, m1, a, m0, m1, a, m1, c])
			6:
				out.append_array([m1, c, m2, a, b, m1, a, m1, m2])
			5:
				out.append_array([a, m0, m2, m0, b, c, m0, c, m2])
			_:
				out.append_array([a, m0, m2, m0, b, m1, m2, m1, c, m0, m1, m2])

		if tagged:
			var tag: int = piece.tags[int(t / 3.0)]
			while tags.size() * 3 < out.size():
				tags.append(tag)

	piece.index = out
	piece.tags = tags

	return true


func _add_middle(piece: Piece, a: int, b: int) -> int:
	var made: int = piece.pos.size()

	piece.pos.append(piece.pos[a].lerp(piece.pos[b], 0.5))
	piece.auth_normal.append((piece.auth_normal[a] + piece.auth_normal[b]).normalized())

	if not piece.uv.is_empty():
		piece.uv.append(piece.uv[a].lerp(piece.uv[b], 0.5))

	if not piece.uv2.is_empty():
		piece.uv2.append(piece.uv2[a].lerp(piece.uv2[b], 0.5))

	if not piece.auth_tangent.is_empty():
		var tangent: Vector3 = (
			Vector3(
				piece.auth_tangent[a * 4],
				piece.auth_tangent[a * 4 + 1],
				piece.auth_tangent[a * 4 + 2],
			)
			+ Vector3(
				piece.auth_tangent[b * 4],
				piece.auth_tangent[b * 4 + 1],
				piece.auth_tangent[b * 4 + 2],
			)
		).normalized()

		piece.auth_tangent.append_array(
			[tangent.x, tangent.y, tangent.z, piece.auth_tangent[a * 4 + 3]]
		)

	return made


func _weld_table(piece: Piece) -> void:
	var count: int = piece.pos.size()

	piece.weld.resize(count)

	var table: Dictionary = { }
	var rest := PackedVector3Array()

	for i in range(count):
		var q: Vector3 = (piece.pos[i] * 10000.0).round()
		var key: int = ((int(q.x) + WELD_BIAS) * WELD_SPAN + (int(q.y) + WELD_BIAS)) * WELD_SPAN + int(
			q.z
		) + WELD_BIAS

		var w: int = table.get(key, -1)
		if w < 0:
			w = rest.size()
			table[key] = w
			rest.append(piece.pos[i])

		piece.weld[i] = w

	piece.w_rest = rest
	piece.w_pos = rest.duplicate()

	piece.w_dirt = PackedFloat32Array()
	piece.w_dirt.resize(rest.size())

	piece.w_rough = PackedFloat32Array()
	piece.w_rough.resize(rest.size() * 2)

	piece.w_grit = PackedFloat32Array()
	piece.w_grit.resize(rest.size())

	piece.w_scrape = PackedFloat32Array()
	piece.w_scrape.resize(rest.size())

	piece.w_jag = PackedVector3Array()
	piece.w_jag.resize(rest.size())

	for i in range(rest.size()):
		var at: Vector3 = rest[i]

		var broad: float = _value_noise(at, BROAD_LUMPS_PER_M)
		var fine: float = _value_noise(at + Vector3(7.3, 1.9, 4.1), FINE_LUMPS_PER_M)
		var crease: float = 1.0 - 2.0 * absf(
			_value_noise(at + Vector3(2.1, 8.7, 3.3), CREASES_PER_M)
		)

		piece.w_rough[i * 2] = broad * BROAD_SHARE + fine * FINE_SHARE + crease * CREASE_SHARE
		piece.w_rough[i * 2 + 1] = broad
		piece.w_jag[i] = _grit.jag(at)


func _weld_links(piece: Piece) -> void:
	var count: int = piece.pos.size()
	var welds: int = piece.w_rest.size()
	var rest: PackedVector3Array = piece.w_rest

	piece.w_vert_start = PackedInt32Array()
	piece.w_vert_start.resize(welds + 1)

	for i in range(count):
		piece.w_vert_start[piece.weld[i] + 1] += 1

	for w in range(welds):
		piece.w_vert_start[w + 1] += piece.w_vert_start[w]

	piece.w_verts = PackedInt32Array()
	piece.w_verts.resize(count)

	var fill: PackedInt32Array = piece.w_vert_start.duplicate()

	for i in range(count):
		var w: int = piece.weld[i]
		piece.w_verts[fill[w]] = i
		fill[w] += 1

	var indices: PackedInt32Array = piece.index
	var tri_count: int = int(indices.size() / 3.0)

	piece.w_tri_start = PackedInt32Array()
	piece.w_tri_start.resize(welds + 1)

	for t in range(tri_count):
		var wa: int = piece.weld[indices[t * 3]]
		var wb: int = piece.weld[indices[t * 3 + 1]]
		var wc: int = piece.weld[indices[t * 3 + 2]]

		piece.w_tri_start[wa + 1] += 1

		if wb != wa:
			piece.w_tri_start[wb + 1] += 1

		if wc != wa and wc != wb:
			piece.w_tri_start[wc + 1] += 1

	for w in range(welds):
		piece.w_tri_start[w + 1] += piece.w_tri_start[w]

	piece.w_tris = PackedInt32Array()
	piece.w_tris.resize(piece.w_tri_start[welds])

	fill = piece.w_tri_start.duplicate()

	piece.w_normal_rest = PackedVector3Array()
	piece.w_normal_rest.resize(welds)

	for t in range(tri_count):
		var wa: int = piece.weld[indices[t * 3]]
		var wb: int = piece.weld[indices[t * 3 + 1]]
		var wc: int = piece.weld[indices[t * 3 + 2]]

		var face: Vector3 = (rest[wb] - rest[wa]).cross(rest[wc] - rest[wa])

		piece.w_tris[fill[wa]] = t
		fill[wa] += 1
		piece.w_normal_rest[wa] += face

		if wb != wa:
			piece.w_tris[fill[wb]] = t
			fill[wb] += 1
			piece.w_normal_rest[wb] += face

		if wc != wa and wc != wb:
			piece.w_tris[fill[wc]] = t
			fill[wc] += 1
			piece.w_normal_rest[wc] += face

	for w in range(welds):
		piece.w_normal_rest[w] = piece.w_normal_rest[w].normalized()


func _grid(piece: Piece) -> void:
	for w in range(piece.w_rest.size()):
		var cell := Vector3i((piece.w_rest[w] / CELL_M).floor())

		var list: Array = piece.cells.get(cell, [])
		if list.is_empty():
			piece.cells[cell] = list

		list.append(w)
