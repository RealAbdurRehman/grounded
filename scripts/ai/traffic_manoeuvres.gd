class_name TrafficManoeuvres
extends RefCounted

const FOLLOWING_M: float = 32.0
const RESTLESS_CHANCE: float = 0.05
const HOME_CHANCE: float = 0.25

const BOLD_FROM: float = 0.6
const HOP_GAIN_M: float = 14.0
const HOP_FROM_MPS: float = 5.0

const OVERTAKE_SIGHT_M: Vector2 = Vector2(40.0, 110.0)
const OVERTAKE_GAP_M: Vector2 = Vector2(3.0, 24.0)
const OVERTAKE_MOST_MPS: float = 28.0

const OVERTAKE_PAST_M: float = 13.0
const OVERTAKE_BEFORE_M: float = 10.0
const OVERTAKE_BEND_SHARE: float = 0.6

const SLOT_M: float = 16.0
const ONCOMING_MPS: float = 11.0

const PAST_M: float = 7.0

const ABORT_TIME_S: float = 2.6
const ABORT_JUNCTION_M: float = 18.0
const ABORT_BELOW_MPS: float = 4.0

const OVERTAKE_LEAD_MPS: float = 2.0
const LANE_CHANGE_S: float = 2.2

const DODGE_REACH_M: float = 32.0
const DODGE_TIME_S: float = 1.7
const DODGE_ONCOMING_MPS: float = 4.0

const PEEK_AFTER_S: float = 0.6
const PEEK_SIGHT_M: float = 40.0

const PUSH_AFTER_S: float = 1.4
const PUSH_REST_S: float = 5.0
const PUSH_FROM_MPS: float = 3.0

const ROUND_ASIDES_M: Array[float] = [-2.7, 2.7, -3.6, 3.6, -4.7, 4.7]

const ROUND_LOOK_M: float = 55.0
const ROUND_ONCOMING_M: float = 45.0
const ROUND_BEYOND_M: float = 10.0

const ROUND_ROOM_M: float = 2.4
const ROUND_ROOM_PER_M: float = 1.1

const ROUND_PAST_M: float = 7.0
const ROUND_STUCK_S: float = 4.0

const ROUND_BACK_M: float = 5.0
const ROUND_ITS_SIDE_M: float = 1.0

const MOVED_OFF_MPS: float = 2.0

var _road: TrafficRoad
var _junctions: TrafficJunctions


func _init(road: TrafficRoad, junctions: TrafficJunctions) -> void:
	_road = road
	_junctions = junctions


func choose_lane(driver: AIDriver, gap_m: float, lead_mps: float, slower: RigidBody3D) -> void:
	var car: AICar = driver.car
	var lane: RoadMap.Lane = driver.route[0]

	if (
		lane.junction != null or car.speed_mps < 1.5 or driver.passing_to != 0.0
		or absf(driver.passing) > 0.5 or driver.is_stunned() or driver.park != AIDriver.Park.NONE
	):
		return

	var who: AIPersonality = driver.persona
	var fleeing: bool = driver.mood == AIDriver.Mood.FLEEING
	var wish: float = driver.wish_mps()

	var below: float = 0.97 if fleeing else who.overtake_below
	var bold: float = 1.0 if fleeing else who.boldness

	var needed_m: float = maxf(TrafficRoad.LANE_CHANGE_ROOM_M, car.speed_mps * LANE_CHANGE_S + 8.0)
	var changing: bool = lane.length - driver.s >= needed_m

	if gap_m < FOLLOWING_M * (1.0 + bold * 0.5) and lead_mps < wish * below:
		var better: RoadMap.Lane = _best_side(driver, bold) if changing else null
		if better != null:
			_move_over(driver, better)
		elif (who.uses_oncoming_lane or fleeing) and lane.two_way and lane.left == null:
			_overtake(driver, slower, gap_m, lead_mps, wish)

		return

	if not changing:
		return

	if bold >= BOLD_FROM and gap_m < TrafficRoad.HOP_REACH_M and car.speed_mps > HOP_FROM_MPS:
		var open: RoadMap.Lane = _best_side(driver, bold)
		if open != null and _road.open_ahead(driver, open) > gap_m + HOP_GAIN_M:
			_move_over(driver, open)

			return

	var side: RoadMap.Lane = null

	if who.keeps_to != 0 and randf() < HOME_CHANCE and gap_m > FOLLOWING_M:
		side = lane.left if who.keeps_to < 0 else lane.right
	elif who.keeps_to < 0 and randf() < RESTLESS_CHANCE:
		side = lane.right

	if side != null and _road.lane_is_free(driver, side, bold):
		_move_over(driver, side)


func _best_side(driver: AIDriver, bold: float) -> RoadMap.Lane:
	var lane: RoadMap.Lane = driver.route[0]
	var best: RoadMap.Lane = null
	var most: float = 0.0

	for side: RoadMap.Lane in [lane.left, lane.right]:
		if side == null or not _road.lane_is_free(driver, side, bold):
			continue

		var open: float = _road.open_ahead(driver, side)
		if open > most:
			best = side
			most = open

	return best


func tailgate(
		driver: AIDriver,
		delta: float,
		gap_m: float,
		lead_mps: float,
		slower: RigidBody3D,
) -> void:
	if not driver.persona.pushes:
		return

	var speed: float = driver.car.speed_mps
	var stuck: bool = (
		slower != null and speed > PUSH_FROM_MPS and driver.passing_to == 0.0
		and driver.park == AIDriver.Park.NONE and gap_m < driver.persona.gap_m + speed * 1.1 + 4.0
		and lead_mps > 0.0 and lead_mps < driver.wish_mps() * 0.9
	)

	driver.behind_s = driver.behind_s + delta if stuck else 0.0
	driver.tailgating = driver.behind_s > PEEK_AFTER_S
	driver.peek_to = _peek_side(driver) if driver.tailgating else 0.0

	driver.tailing_s = driver.tailing_s + delta if stuck else minf(driver.tailing_s + delta, 0.0)
	if driver.tailing_s < PUSH_AFTER_S:
		return

	driver.tailing_s = -PUSH_REST_S

	for ahead in _road.drivers:
		if ahead.car == slower:
			var lane: RoadMap.Lane = ahead.route[0]
			if (
				ahead.persona.keeps_to > 0 and lane.right != null and lane.junction == null
				and lane.length - ahead.s >= TrafficRoad.LANE_CHANGE_ROOM_M
				and absf(ahead.passing) < 0.5
				and _road.lane_is_free(ahead, lane.right)
			):
				_move_over(ahead, lane.right)

			return


func _peek_side(driver: AIDriver) -> float:
	var lane: RoadMap.Lane = driver.route[0]
	var coming: Array = driver.next_junction()
	if lane.junction != null or (not coming.is_empty() and coming[1] < ABORT_JUNCTION_M):
		return 0.0

	if lane.left != null:
		return -AIDriver.PEEK_M

	if not lane.two_way:
		return AIDriver.PEEK_M if lane.right != null else 0.0

	var clear: Array = _road.look(driver, PEEK_SIGHT_M, -AIDriver.PASS_WIDTH_M)

	return -AIDriver.PEEK_M if clear[0] > PEEK_SIGHT_M - 4.0 else 0.0


func _move_over(driver: AIDriver, lane: RoadMap.Lane) -> void:
	_junctions.drop(driver)
	driver.change_lane(lane, lane.project(driver.car.global_position, driver.s - 6.0, 20.0))


func _overtake(
		driver: AIDriver,
		slower: RigidBody3D,
		gap_m: float,
		lead_mps: float,
		wish: float,
) -> void:
	if (
		slower == null or lead_mps < OVERTAKE_LEAD_MPS
		or gap_m < OVERTAKE_GAP_M.x or gap_m > OVERTAKE_GAP_M.y
	):
		return

	var push: float = 1.2 + 0.2 * driver.persona.boldness
	var speed: float = clampf(wish * push, lead_mps + 8.0, OVERTAKE_MOST_MPS)

	var gain: float = maxf(speed - lead_mps, 4.0)
	var pull: float = driver.persona.accel * AIDriver.OVERTAKE_PULL

	var need: float = gap_m + OVERTAKE_PAST_M

	var winding: float = gain / pull
	var wound: float = 0.5 * gain * winding

	var took: float = sqrt(2.0 * need / pull) if need < wound else winding + (need - wound) / gain

	var length: float = maxf(lead_mps, 0.0) * took + need

	for other in _road.drivers:
		if (
			other.car == slower
			and (other.room_ahead_m < SLOT_M or other.line_ahead_m < length + OVERTAKE_BEFORE_M)
		):
			return

	var coming: Array = driver.next_junction()
	if not coming.is_empty() and coming[1] < length + OVERTAKE_BEFORE_M:
		return

	for ahead in range(0, ceili(minf(length, 60.0)), 8):
		var found: Array = driver.where(ahead)
		var lane: RoadMap.Lane = found[0]
		if lane.safe_at(found[1]) < lane.limit * OVERTAKE_BEND_SHARE:
			return

	var sight: float = clampf(
		length * (1.0 + ONCOMING_MPS / speed) + 6.0,
		OVERTAKE_SIGHT_M.x,
		OVERTAKE_SIGHT_M.y,
	)
	var clear: Array = _road.look(driver, sight, -AIDriver.PASS_WIDTH_M)
	if clear[0] < sight - 4.0:
		return

	driver.overtake(slower, speed)


func watch_pass(driver: AIDriver, gap_m: float, lead_mps: float) -> void:
	var car: AICar = driver.car
	var clear: bool = _road.can_merge(driver)

	if not is_instance_valid(driver.passed):
		if clear:
			driver.end_pass()

		return

	var theirs: float = _road.speed_along(driver.passed, -car.global_basis.z)
	driver.abort_mps = maxf(theirs - ABORT_BELOW_MPS, 0.0)

	if driver.aborting:
		if clear and not car.reversing:
			driver.end_pass()

		return

	var past: float = (car.global_position - driver.passed.global_position).dot(-car.global_basis.z)
	if past > PAST_M and clear:
		driver.end_pass()

		return

	var closing: float = maxf(car.speed_mps - lead_mps, 0.0)
	var meeting: bool = lead_mps < -1.0 and gap_m < closing * ABORT_TIME_S + 6.0

	var coming: Array = driver.next_junction()
	var running_out: bool = not coming.is_empty() and coming[1] < ABORT_JUNCTION_M

	if not meeting and not running_out:
		return

	if clear:
		driver.end_pass()
	elif past < -1.0 and theirs > OVERTAKE_LEAD_MPS:
		driver.aborting = true


func dodge(driver: AIDriver) -> void:
	if not driver.persona.dodges or not is_instance_valid(_road.player) or driver.passing_to != 0.0:
		return

	var car: AICar = driver.car
	if car.speed_mps < 3.0 or driver.route[0].junction != null:
		return

	var local: Vector3 = car.global_transform.affine_inverse() * _road.player.global_position
	if local.z > -4.0 or local.z < -DODGE_REACH_M or absf(local.x) > 2.4:
		return

	var toward: float = _road.player.linear_velocity.dot(car.global_basis.z)
	if toward < DODGE_ONCOMING_MPS or -local.z / (toward + car.speed_mps) > DODGE_TIME_S:
		return

	driver.swerve(AIDriver.SWERVE_M if local.x <= 0.0 else -AIDriver.SWERVE_M)


func go_round(driver: AIDriver, obstacle: RigidBody3D, gap_m: float) -> void:
	if not is_instance_valid(obstacle) or obstacle.linear_velocity.length() > TrafficRoad.STILL_MPS:
		return

	var car: AICar = driver.car
	var other := obstacle as AICar
	if other != null and (not other.stopped_hard or absf(other.speed_mps) > TrafficRoad.STILL_MPS):
		return

	if _road.is_queued(driver, obstacle):
		return

	var length: float = other.model.size.z if other != null else car.model.size.z
	var reach: float = gap_m + length + ROUND_BEYOND_M
	var sits: float = (car.global_transform.affine_inverse() * obstacle.global_position).x

	for aside: float in ROUND_ASIDES_M:
		if absf(sits) > ROUND_ITS_SIDE_M and signf(sits) == signf(aside):
			continue

		driver.steady = true
		var clear: Array = _road.look(driver, ROUND_LOOK_M, aside)
		var open: bool = (
			clear[0] >= reach and (clear[1] >= -1.0 or clear[0] >= ROUND_ONCOMING_M)
			and _road.is_drivable(driver, aside, reach)
		)
		driver.steady = false
		if not open:
			continue

		var needed: float = ROUND_ROOM_M + absf(aside) * ROUND_ROOM_PER_M
		if gap_m < needed and not car.on_rails:
			if _road.is_free_behind(driver, needed - gap_m + 1.0):
				driver.back_off(needed - gap_m + 0.7)
		else:
			driver.go_round(obstacle, aside)

		return


func watch_round(driver: AIDriver) -> void:
	if not is_instance_valid(driver.skirting):
		if _road.can_merge(driver):
			driver.end_pass()

		return

	var car: AICar = driver.car
	var way: Vector3 = driver.direction_ahead(0.0)

	var past: float = (car.global_position - driver.skirting.global_position).dot(way)
	var left: bool = _road.speed_along(driver.skirting, way) > MOVED_OFF_MPS

	if (past > ROUND_PAST_M or left) and _road.can_merge(driver):
		driver.end_pass()
	elif driver.blocked_s > ROUND_STUCK_S:
		driver.blocked_s = 0.0

		if past < 0.0 and _road.is_free_behind(driver, ROUND_BACK_M):
			driver.end_pass()
			driver.back_off(ROUND_BACK_M)
		elif _road.can_merge(driver):
			driver.end_pass()
