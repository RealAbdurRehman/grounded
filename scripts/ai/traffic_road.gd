class_name TrafficRoad
extends RefCounted

const LOOK_BEHIND_M: float = 8.0
const CORRIDOR_REACH_SQ: float = 60.0

const SIGHT_STEP_M: float = 3.0
const LANE_SPARE_M: float = 0.25
const DECK_M: float = 3.0

const LANE_CHANGE_ROOM_M: float = 28.0
const LANE_HALF_M: float = 2.3
const CLEAR_AHEAD_M: float = 10.0
const CLEAR_BEHIND_M: float = 9.0

const BOLD_CLEARANCE: float = 0.65
const HOP_REACH_M: float = 60.0

const MERGE_BEHIND_M: float = 6.5
const MERGE_AHEAD_M: float = 7.0
const MERGE_HALF_M: float = 1.8
const MERGE_CLOSING_S: float = 0.8

const STILL_MPS: float = 0.5
const QUEUE_AHEAD_M: float = 11.0

const PROBE_STEP_M: float = 2.5
const PROBE_SWING_M: float = 7.0
const PROBE_UP_M: float = 1.2
const PROBE_DOWN_M: float = 1.2
const PROBE_LEVEL_M: float = 0.8
const PROBE_FLAT: float = 0.8
const PROBE_WALL_M: float = 0.5
const PROBE_SPARE_M: float = 0.35

var drivers: Array[AIDriver] = []
var player: Vehicle

var _host: Node3D
var _probe: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(host: Node3D, driving: Array[AIDriver]) -> void:
	_host = host
	drivers = driving


func others(driver: AIDriver) -> Array[RigidBody3D]:
	var near: Array[RigidBody3D] = []
	for other in drivers:
		if other != driver:
			near.append(other.car)

	if is_instance_valid(player):
		near.append(player)

	return near


func look(driver: AIDriver, sight: float, aside: float) -> Array:
	var car: AICar = driver.car
	var origin: Vector3 = car.global_position
	var near: Array = []

	var forward_way: Vector3 = -car.global_basis.z
	var far_sq: float = (sight + 8.0) * (sight + 8.0)

	for other_driver in drivers:
		var other: AICar = other_driver.car
		var to: Vector3 = other.global_position - origin
		if other != car and to.length_squared() < far_sq and to.dot(forward_way) > -LOOK_BEHIND_M:
			near.append(other)

	if is_instance_valid(player) and origin.distance_squared_to(player.global_position) < far_sq:
		near.append(player)

	if near.is_empty():
		return [INF, 0.0, null, null]

	var points: PackedVector3Array = PackedVector3Array()
	var headings: PackedVector3Array = PackedVector3Array()
	var kept: float = driver.passing_to
	var now: float = driver.passing
	driver.passing_to = aside
	if aside != kept:
		driver.passing = aside

	var ahead: float = 0.0
	while ahead <= sight:
		points.append(driver.point_ahead(ahead))
		headings.append(driver.direction_ahead(ahead))
		ahead += SIGHT_STEP_M

	driver.passing_to = kept
	driver.passing = now

	var best: float = INF
	var best_speed: float = 0.0
	var found: AICar = null
	var body: RigidBody3D = null
	var half: float = car.model.size.x * 0.5

	for node: RigidBody3D in near:
		var other := node as AICar
		var size: Vector3 = other.model.size if other != null else Vector3(1.8, 1.4, 4.4)
		var at: Vector3 = node.global_position
		var long: Vector3 = node.global_basis.z * size.z * 0.38

		for end: Vector3 in [at, at - long, at + long]:
			var closest: float = INF
			var index: int = -1

			for i in range(1, points.size(), 2):
				var x: float = points[i].x - end.x
				var z: float = points[i].z - end.z
				var off: float = x * x + z * z
				if off < closest and absf(points[i].y - end.y) < DECK_M:
					closest = off
					index = i

			if index < 0 or closest > CORRIDOR_REACH_SQ:
				continue

			for i: int in [index - 1, index + 1]:
				if i < 1 or i >= points.size():
					continue

				var x: float = points[i].x - end.x
				var z: float = points[i].z - end.z
				var off: float = x * x + z * z
				if off < closest:
					closest = off
					index = i

			var from: Vector3 = points[index - 1]
			var along: Vector3 = (points[index] - from).normalized()
			var offset: Vector3 = end - from
			var forward: float = offset.dot(along)
			var sideways: float = Vector2(
				offset.x - along.x * forward,
				offset.z - along.z * forward,
			).length()

			if sideways > half + size.x * 0.5 + LANE_SPARE_M:
				continue

			var distance: float = (index - 1) * SIGHT_STEP_M + forward
			if distance < car.model.size.z * 0.35:
				continue

			var gap: float = maxf(distance - car.model.size.z * 0.5 - size.z * 0.12, 0.05)
			if gap < best:
				best = gap
				best_speed = speed_along(node, headings[index])
				found = other
				body = node

	return [best, best_speed, found, body]


func speed_along(node: RigidBody3D, ahead: Vector3) -> float:
	var other := node as AICar
	if other != null and other.on_rails:
		return -other.global_basis.z.dot(ahead) * other.speed_mps

	return node.linear_velocity.dot(ahead)


func lane_is_free(
		driver: AIDriver,
		lane: RoadMap.Lane,
		bold: float = 0.0,
		least_m: float = LANE_CHANGE_ROOM_M,
) -> bool:
	var car: AICar = driver.car
	var at: float = lane.project(car.global_position, driver.s - 6.0, 20.0)
	if lane.length - at < least_m:
		return false

	var here: Vector3 = lane.point_at(at)
	var ahead: Vector3 = lane.direction_at(at)
	var speed: float = car.speed_mps

	var room: float = lerpf(1.0, BOLD_CLEARANCE, bold)
	for other in drivers:
		if (
			other != driver and other.route[0] == lane
			and absf(other.s - at) < (CLEAR_AHEAD_M + CLEAR_BEHIND_M * 0.5) * room
		):
			return false

	for node in others(driver):
		var offset: Vector3 = node.global_position - here
		if offset.length_squared() > 3600.0 or absf(offset.y) > DECK_M:
			continue

		var along: float = offset.dot(ahead)
		if (offset - ahead * along).length() > LANE_HALF_M:
			continue

		var theirs: float = speed_along(node, ahead)
		if (
			along > -(CLEAR_BEHIND_M * room + maxf(theirs - speed, 0.0) * 2.5)
			and along < CLEAR_AHEAD_M * room + maxf(speed - theirs, 0.0) * 1.5
		):
			return false

	return true


func open_ahead(driver: AIDriver, lane: RoadMap.Lane) -> float:
	var at: float = lane.project(driver.car.global_position, driver.s - 6.0, 20.0)
	var open: float = HOP_REACH_M * 2.0

	for other in drivers:
		if other != driver and other.route[0] == lane and other.s > at:
			open = minf(open, other.s - at)

	return open


func can_merge(driver: AIDriver) -> bool:
	var lane: RoadMap.Lane = driver.route[0]
	var here: Vector3 = lane.point_at(driver.s)
	var ahead: Vector3 = lane.direction_at(driver.s)

	for node in others(driver):
		var offset: Vector3 = node.global_position - here
		if absf(offset.y) > DECK_M:
			continue

		var along: float = offset.dot(ahead)
		var closing: float = driver.car.speed_mps - speed_along(node, ahead)
		if (
			along < -MERGE_BEHIND_M - maxf(-closing, 0.0) * MERGE_CLOSING_S
			or along > MERGE_AHEAD_M + maxf(closing, 0.0) * MERGE_CLOSING_S
		):
			continue

		if (offset - ahead * along).length() < MERGE_HALF_M:
			return false

	return true


func is_queued(driver: AIDriver, obstacle: RigidBody3D) -> bool:
	var way: Vector3 = -driver.car.global_basis.z

	for other in drivers:
		var car: AICar = other.car
		if car == obstacle or car == driver.car or car.stopped_hard or car.speed_mps > STILL_MPS:
			continue

		var to: Vector3 = car.global_position - obstacle.global_position
		var along: float = to.dot(way)
		if (
			along > 0.0 and along < QUEUE_AHEAD_M and (to - way * along).length() < MERGE_HALF_M
			and (-car.global_basis.z).dot(way) > 0.7
		):
			return true

	return false


func is_free_behind(driver: AIDriver, length_m: float) -> bool:
	var car: AICar = driver.car
	var into: Transform3D = car.global_transform.affine_inverse()
	var reach: float = car.model.size.z + length_m

	for node in others(driver):
		var at: Vector3 = into * node.global_position
		if at.z > 1.0 and at.z < reach and absf(at.x) < LANE_HALF_M:
			return false

	return true


func is_drivable(driver: AIDriver, aside: float, reach_m: float) -> bool:
	var half: float = driver.car.model.size.x * 0.5
	var last: Vector3 = Vector3.INF
	var ahead: float = PROBE_STEP_M

	while ahead <= reach_m:
		var found: Array = driver.where(ahead)
		var lane: RoadMap.Lane = found[0]
		var side: Vector3 = lane.direction_at(found[1]).cross(Vector3.UP)
		var road: Vector3 = lane.point_at(found[1])
		var middle: Vector3 = road + side * aside * minf(ahead / PROBE_SWING_M, 1.0)

		for edge: float in [-half, half]:
			var at: Vector3 = middle + side * edge
			var ground: Dictionary = _probed(
				at + Vector3.UP * PROBE_UP_M,
				at + Vector3.DOWN * PROBE_DOWN_M,
			)
			if ground.is_empty():
				return false

			if not ground["collider"] is RigidBody3D and (
				(ground["normal"] as Vector3).y < PROBE_FLAT
				or absf((ground["position"] as Vector3).y - road.y) > PROBE_LEVEL_M
			):
				return false

		var outer: Vector3 = (
			middle + side * signf(aside) * (half + PROBE_SPARE_M) + Vector3.UP * PROBE_WALL_M
		)
		if _is_walled(road + Vector3.UP * PROBE_WALL_M, outer):
			return false

		if last != Vector3.INF and _is_walled(last, outer):
			return false

		last = outer
		ahead += PROBE_STEP_M

	return true


func _is_walled(from: Vector3, to: Vector3) -> bool:
	var hit: Dictionary = _probed(from, to)

	return not hit.is_empty() and not hit["collider"] is RigidBody3D


func _probed(from: Vector3, to: Vector3) -> Dictionary:
	_probe.collision_mask = 1
	_probe.from = from
	_probe.to = to

	return _host.get_world_3d().direct_space_state.intersect_ray(_probe)
