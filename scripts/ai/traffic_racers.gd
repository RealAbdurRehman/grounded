class_name TrafficRacers
extends RefCounted

const SIGHT_MIN_M: float = 25.0
const SIGHT_MAX_M: float = 140.0
const SIGHT_PER_MPS: float = 2.6

const HELD_UP_MPS: float = 1.5
const ATTACK_GAP_M: float = 24.0
const ATTACK_AFTER_S: float = 1.5

const PASS_FROM_S: float = 2.2
const PASS_SPARE_M: float = 0.45

const SWERVE_SPARE_M: float = 0.15
const SWERVE_WITHIN_S: float = 2.5

const SWERVE_MIN_MPS: float = 3.0
const SWERVE_GRIP: float = 0.9

const PASS_SLACK_M: float = 0.2
const PLAYER_WIDTH_M: float = 1.8

const PASS_CLEAR_M: float = 10.0
const PASS_ROOM_M: float = 45.0

const PASS_PAST_M: float = 12.0
const PASS_KEEP_M: float = 25.0

const PASS_BEHIND_M: float = 5.9
const PASS_GIVE_UP_S: float = 16.0
const SHIFTING_M: float = 1.2

const FOLLOW_GAP_M: float = 15.0
const FOLLOW_MPS: float = 3.0

const SIDE_ALONG_M: float = 4.4
const SIDE_ASIDE_M: float = 3.3
const SIDE_UP_M: float = 3.0

const FLIPPED_UPRIGHT: float = 0.45
const FLIPPED_S: float = 1.5
const WRECKED_S: float = 2.5

const STALLED_S: float = 7.0
const QUEUE_PATIENCE: float = 3.0
const QUEUED_M: float = 12.0

const SKIP_PAST_M: float = 14.0
const STALLED_PROGRESS_M: float = 3.0

const LOST_M: float = 14.0
const LOST_S: float = 2.0

var _road: TrafficRoad

var _marks: Dictionary = { }
var _timers: Dictionary = { }


func _init(road: TrafficRoad) -> void:
	_road = road


func forget(driver: RaceDriver) -> void:
	_marks.erase(driver)
	_timers.erase(driver)


func think(driver: RaceDriver, delta: float) -> void:
	if driver.holding:
		return

	var car: AICar = driver.car
	var speed: float = maxf(car.speed_mps, 0.0)
	var sight: float = clampf(speed * SIGHT_PER_MPS + SIGHT_MIN_M, SIGHT_MIN_M, SIGHT_MAX_M)

	var lead: Array = _road.look(driver, sight, driver.passing_to)
	if absf(driver.passing - driver.passing_to) > SHIFTING_M:
		var now: Array = _road.look(driver, sight, driver.passing)
		if now[0] < lead[0]:
			lead = now

	driver.blocker = lead[2]
	driver.behind_s = driver.behind_s + delta if lead[3] != null and lead[0] < ATTACK_GAP_M else 0.0

	_overtake(driver, lead, sight, delta)
	_keep_clear(driver)

	_watch(driver, delta)

	driver.room_ahead_m = lead[0]
	driver.think(delta, lead[0], lead[1], INF)


func _overtake(driver: RaceDriver, lead: Array, sight: float, delta: float) -> void:
	var car: AICar = driver.car
	var closing: float = maxf(car.speed_mps - lead[1], 1.0)

	var swerve: bool = (
		closing > SWERVE_MIN_MPS and lead[0] < closing * SWERVE_WITHIN_S
		and not _slides(driver, lead[3])
	)
	var edge: float = RaceLine.SWERVE_EDGE_M if swerve else RaceLine.PASS_EDGE_M

	if driver.passed == null:
		driver.aside_to = driver.resting_aside()
	else:
		driver.pass_s += delta

		var done: bool = driver.pass_s > PASS_GIVE_UP_S or not is_instance_valid(driver.passed)
		if done or _is_behind(car, driver.passed):
			driver.end_pass()
			driver.aside_to = driver.resting_aside()
			return

		var space: Vector2 = driver.line.room(driver.s, PASS_KEEP_M, edge)
		var away: Vector3 = driver.passed.global_position
		var beside: float = driver.line.lateral(away, driver.line.along(away, driver.s))

		var apart: float = _need(car, driver.passed, swerve) - PASS_SLACK_M
		var side: float = signf(driver.aside_to - beside)
		if (
			side != 0.0 and absf(driver.aside_to - beside) < apart
			and not _slides(driver, driver.passed)
		):
			driver.aside_to = beside + side * apart

		driver.aside_to = clampf(driver.aside_to, -space.x, space.y)

		if lead[3] == null or lead[3] == driver.passed:
			return

	var body: RigidBody3D = lead[3]
	if body == null:
		return

	var gap: float = lead[0]
	var slow: bool = lead[1] < driver.wish_mps() - HELD_UP_MPS
	var held_up: bool = slow or driver.behind_s > ATTACK_AFTER_S
	if (
		driver.pass_wait_s > 0.0 or not held_up
		or gap > maxf(closing * PASS_FROM_S + 12.0, ATTACK_GAP_M)
	):
		return

	var where: Vector3 = body.global_position
	var theirs: float = driver.line.lateral(where, driver.line.along(where, driver.s))

	var room: Vector2 = driver.line.room(driver.s, minf(gap + PASS_PAST_M, PASS_ROOM_M), edge)
	var need: float = _need(car, body, false)

	var targets: Array[float] = [
		clampf(theirs - need, -room.x, room.y),
		clampf(theirs + need, -room.x, room.y),
	]
	if absf(targets[1] - driver.passing) < absf(targets[0] - driver.passing):
		targets.reverse()

	for target in targets:
		if absf(target - theirs) < need - PASS_SLACK_M:
			continue

		var probe: Array = _road.look(driver, sight, target)
		if probe[0] < gap + PASS_CLEAR_M and not _follows(probe, body):
			continue

		driver.overtake(body, RaceLine.TOP_MPS * 2.0)
		driver.aside_to = target
		driver.pass_s = 0.0

		return


func _follows(probe: Array, body: RigidBody3D) -> bool:
	if probe[0] < FOLLOW_GAP_M or probe[1] < FOLLOW_MPS or probe[3] == null:
		return false

	for other in _road.drivers:
		if other.car == probe[3]:
			return other is RaceDriver and other.passed == body

	return false


func _slides(driver: RaceDriver, body: RigidBody3D) -> bool:
	if driver.line.grip_on(driver.s) >= SWERVE_GRIP:
		return false

	for other in _road.drivers:
		if other.car == body:
			return other is RaceDriver

	return false


func _need(car: AICar, other: RigidBody3D, swerve: bool) -> float:
	var rival := other as AICar
	var width: float = rival.model.size.x if rival != null else PLAYER_WIDTH_M

	return (car.model.size.x + width) * 0.5 + (SWERVE_SPARE_M if swerve else PASS_SPARE_M)


func _keep_clear(driver: RaceDriver) -> void:
	var car: AICar = driver.car
	var step: float = driver.aside_to - driver.passing

	driver.passing_to = driver.aside_to
	driver.pass_left_m = INF
	if absf(step) < 0.05:
		return

	var inverse: Transform3D = car.global_transform.affine_inverse()
	var nearest: float = INF

	for node in _road.others(driver):
		if node == driver.passed:
			continue

		var local: Vector3 = inverse * node.global_position
		if absf(local.z) > SIDE_ALONG_M or absf(local.y) > SIDE_UP_M:
			continue

		if (local.x > 0.0) == (step > 0.0):
			nearest = minf(nearest, absf(local.x))

	if nearest < SIDE_ASIDE_M:
		driver.passing_to = driver.passing


func _watch(driver: RaceDriver, delta: float) -> void:
	var car: AICar = driver.car

	var timers: Vector4 = _timers.get(driver, Vector4.ZERO)
	var mark: float = _marks.get(driver, driver.progress)

	var flipped: bool = car.global_basis.y.y < FLIPPED_UPRIGHT
	var lost: bool = car.global_position.distance_to(driver.line.lane.point_at(driver.s)) > LOST_M

	timers.x = timers.x + delta if flipped else 0.0
	timers.y = timers.y + delta if driver.is_broken() else 0.0
	timers.w = timers.w + delta if lost else 0.0

	if driver.progress - mark > STALLED_PROGRESS_M:
		mark = driver.progress
		timers.z = 0.0
	else:
		timers.z += delta

	var patience: float = STALLED_S * QUEUE_PATIENCE if driver.blocker != null else STALLED_S
	var stalled: bool = timers.z > patience
	var upside_down: bool = timers.x > FLIPPED_S or timers.y > WRECKED_S
	if upside_down or stalled or timers.w > LOST_S:
		driver.needs_road = true
		if stalled and not upside_down and driver.room_ahead_m < QUEUED_M:
			driver.skip_ahead_m = driver.room_ahead_m + SKIP_PAST_M
		timers = Vector4.ZERO
		mark = driver.progress

	_timers[driver] = timers
	_marks[driver] = mark


func _is_behind(car: AICar, other: RigidBody3D) -> bool:
	var to: Vector3 = other.global_position - car.global_position

	return to.dot(-car.global_basis.z) < -PASS_BEHIND_M
