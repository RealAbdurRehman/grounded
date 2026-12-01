class_name AIDriver
extends RefCounted

enum Mood { NORMAL, FLEEING, CHASING }

enum Park { NONE, PULLING_IN, PARKED, LEAVING }

const PARK_ASIDE_M: float = 2.4
const PARK_ROOM_M: float = 22.0
const PARK_EVERY_S: Vector2 = Vector2(45.0, 160.0)
const PARK_FOR_S: Vector2 = Vector2(7.0, 20.0)

const ROOM_MARGIN_M: float = 0.25
const MOST_ROOM_M: float = 0.8
const ONCOMING_ROOM_M: float = 0.25
const TIGHT_ROOM_M: float = 0.2
const ROOM_PER_M: float = 0.12
const SITS_ASIDE: float = 0.8
const WAVE_M: Vector2 = Vector2(22.0, 40.0)
const RIPPLE_M: Vector2 = Vector2(8.0, 13.0)
const RIPPLE_SHARE: float = 0.55

const PEEK_M: float = 0.75
const PEEK_RATE_MPS: float = 0.9
const TAILGATE_SHARE: float = 0.65
const OVERTAKE_PULL: float = 1.4
const OVERTAKE_SHIFT_MPS: float = 3.2
const SHIFT_PER_MPS: float = 0.22
const ABORT_STUCK_S: float = 1.2
const ABORT_GAIN: float = 3.0

const LAUNCH_S: float = 1.3
const LAUNCH_BELOW_MPS: float = 1.0
const LAUNCH_ROOM_M: float = 22.0

const SLIDE_S: float = 0.9
const SLIDE_GRIP: float = 0.68
const SLIDE_FROM_MPS: float = 6.0
const SLIDE_ROOM_M: float = 22.0
const PASS_ENDS_M: float = 9.0

const CHECK_S: float = 0.6
const STARTLE_BRAKE: float = 0.55
const GAWK_PACE: float = 0.5
const RAISED_M: float = 0.9

const ROUTE_AHEAD_M: float = 140.0
const REACH_M: float = 14.0

const HARDEST_BRAKE: float = 8.5
const LINE_GAP_M: float = 0.8

const LOOK_BASE_M: float = 3.4
const LOOK_PER_MPS: float = 0.5
const LOOK_MAX_M: float = 20.0
const UNDERSTEER_MPS: float = 33.0

const BUMP_PAUSE_S: float = 1.2
const REAL_CRASH_MPS: float = 2.5
const CULPRIT_M: float = 8.0

const STUCK_S: float = 4.0
const CREEP_THROTTLE: float = 0.3
const REVERSE_S: float = 1.6
const GIVE_UP_S: float = 30.0

const OFF_ROUTE_M: float = 4.5
const LOST_M: float = 14.0
const TIPPED: float = 0.45

const PULL_OUT_M: float = 3.5
const PASS_WIDTH_M: float = 3.1
const PASS_RATE_MPS: float = 1.6
const PASS_SPEED_MPS: float = 5.0
const ROUND_BOLD_MPS: float = 3.0
const ROUND_SHIFT_MPS: float = 4.0
const BACK_THROTTLE: float = 0.35
const BACK_MPS: float = 1.8
const BACK_STOPS_MPS2: float = 6.0
const ROLLING_BACK_MPS: float = 0.5
const BACK_MOST_S: float = 3.0
const SWERVE_M: float = 1.8
const SWERVE_RATE_MPS: float = 4.5

const LAPSE_EVERY_S: Vector2 = Vector2(10.0, 28.0)
const LAPSE_S: float = 2.5
const LAPSE_PACE: float = 0.65

const FLEE_S: float = 25.0
const FLEE_PACE: float = 1.35

const CHASE_S: float = 22.0
const STORM_OFF_S: float = 9.0
const CHASE_GIVE_UP_M: float = 70.0
const CHASE_MOST_MPS: float = 24.0
const CHASE_STUCK_S: float = 1.5
const BROKEN_WEAR: float = 1.0
const LIMP_PACE_LOSS: float = 0.35

var car: AICar
var persona: AIPersonality

var threat: RigidBody3D = null

var route: Array[RoadMap.Lane] = []
var s: float = 0.0

var mood: Mood = Mood.NORMAL

var wanted_accel: float = 0.0
var allowed_mps: float = 10.0

var held_s: float = 0.0
var blocked_s: float = 0.0
var lost: bool = false
var needs_road: bool = false

var blocker: AICar = null
var passing: float = 0.0
var passing_to: float = 0.0
var pass_left_m: float = 0.0
var pass_mps: float = PASS_SPEED_MPS
var shift_mps: float = PASS_RATE_MPS
var lane_wait_s: float = 0.0

var passed: RigidBody3D = null
var aborting: bool = false
var abort_mps: float = 0.0
var skirting: RigidBody3D = null
var steady: bool = false
var backing_m: float = 0.0
var tailgating: bool = false
var behind_s: float = 0.0
var peek: float = 0.0
var peek_to: float = 0.0

var park: Park = Park.NONE

var brake_check_s: float = 0.0
var startle_s: float = 0.0
var gawk_s: float = 0.0
var tailing_s: float = 0.0

var player: RigidBody3D = null
var blame: RigidBody3D = null
var room_ahead_m: float = INF
var line_ahead_m: float = INF

var _travelled_m: float = 0.0
var _sits: float = 0.0
var _waves: Vector2 = Vector2.ZERO
var _phases: Vector2 = Vector2.ZERO
var _room: Vector2 = Vector2.ZERO

var _park_s: float = 0.0
var _launch_s: float = 0.0
var _slide_s: float = 0.0
var _slid: RoadMap.Lane = null

var _mood_s: float = 0.0
var _next_mood: Mood = Mood.NORMAL
var _stunned_s: float = 0.0
var _stuck_s: float = 0.0
var _reverse_s: float = 0.0
var _backing_s: float = 0.0
var _waiting_s: float = 0.0

var _lapse_in_s: float = 0.0
var _lapse_s: float = 0.0

var _wall_ray: PhysicsRayQueryParameters3D


func _init(driven: AICar, who: AIPersonality) -> void:
	car = driven
	persona = who
	lane_wait_s = randf_range(1.0, 4.0)
	_lapse_in_s = randf_range(LAPSE_EVERY_S.x, LAPSE_EVERY_S.y)
	_park_s = randf_range(PARK_EVERY_S.x, PARK_EVERY_S.y)
	_sits = randf_range(-SITS_ASIDE, SITS_ASIDE)
	_waves = Vector2(
		TAU / randf_range(WAVE_M.x, WAVE_M.y),
		TAU / randf_range(RIPPLE_M.x, RIPPLE_M.y),
	)
	_phases = Vector2(randf() * TAU, randf() * TAU)
	car.abs_brakes = who.has_abs


func start(lane: RoadMap.Lane, at: float) -> void:
	route = [lane]
	s = at
	lost = false
	needs_road = false
	held_s = 0.0
	blocked_s = 0.0
	passing = 0.0
	passing_to = 0.0
	blocker = null
	_forget_pass()
	park = Park.NONE
	_stuck_s = 0.0
	wanted_accel = 0.0
	car.reversing = false
	extend()
	_room = _room_wanted()


func calm_down() -> void:
	mood = Mood.NORMAL
	_next_mood = Mood.NORMAL
	_mood_s = 0.0
	_stunned_s = 0.0
	_reverse_s = 0.0
	_forget_pass()
	brake_check_s = 0.0
	startle_s = 0.0
	gawk_s = 0.0
	_launch_s = 0.0
	_slide_s = 0.0
	car.rear_grip = 1.0
	car.stopped_hard = false


func extend() -> void:
	var ahead: float = -s
	for lane in route:
		ahead += lane.length

	while ahead < ROUTE_AHEAD_M:
		var choices: Array[RoadMap.Lane] = route[-1].next
		if choices.is_empty():
			return

		var lane: RoadMap.Lane = choices[_pick(choices)]
		route.append(lane)
		ahead += lane.length


func _pick(choices: Array[RoadMap.Lane]) -> int:
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0

	for lane in choices:
		var weight: float = 1.0 if lane.turn == RoadMap.Turn.STRAIGHT else 0.55
		weights.append(weight)
		total += weight

	var roll: float = randf() * total
	for i in range(weights.size()):
		roll -= weights[i]
		if roll <= 0.0:
			return i

	return choices.size() - 1


func where(ahead: float) -> Array:
	var at: float = s + ahead

	for i in range(route.size()):
		var lane: RoadMap.Lane = route[i]
		if at <= lane.length or i == route.size() - 1:
			return [lane, minf(at, lane.length)]
		at -= lane.length

	return [route[-1], route[-1].length]


func point_ahead(ahead: float) -> Vector3:
	var found: Array = where(ahead)
	var lane: RoadMap.Lane = found[0]
	var point: Vector3 = lane.point_at(found[1])
	if found[1] < 0.0:
		point += lane.direction_at(0.0) * (found[1] as float)

	var aside: float = passing
	if passing_to != passing:
		aside = lerpf(passing, passing_to, clampf(ahead / 12.0, 0.0, 1.0))

	var own: float = _lane_offset(ahead)
	if peek != 0.0:
		own = lerpf(own, signf(peek) * PEEK_M, absf(peek) / PEEK_M)
	aside += own

	if aside != 0.0:
		point += lane.direction_at(found[1]).cross(Vector3.UP) * aside

	return point


func _lane_offset(ahead: float) -> float:
	return 0.0 if steady or skirting != null else _own_offset(ahead)


func _own_offset(ahead: float) -> float:
	var at: float = _travelled_m + ahead
	var swing: float = (
		sin(at * _waves.x + _phases.x) + sin(at * _waves.y + _phases.y) * RIPPLE_SHARE
	)
	var dozing: float = clampf(minf(_lapse_s, LAPSE_S - _lapse_s), 0.0, 1.0)
	var share: float = clampf(_sits + swing * persona.weave * (1.0 + dozing), -1.0, 1.0)

	return share * (_room.x if share < 0.0 else _room.y)


func _room_wanted() -> Vector2:
	var lane: RoadMap.Lane = route[0]
	var room: float = clampf(
		(lane.width - car.model.size.x) * 0.5 - ROOM_MARGIN_M,
		0.0,
		MOST_ROOM_M,
	)

	if passing_to != 0.0 or park != Park.NONE or lane.junction != null:
		room = minf(room, TIGHT_ROOM_M)

	var inward: bool = lane.two_way and lane.left == null

	return Vector2(minf(room, ONCOMING_ROOM_M) if inward else room, room)


func direction_ahead(ahead: float) -> Vector3:
	var found: Array = where(ahead)

	return (found[0] as RoadMap.Lane).direction_at(found[1])


func next_junction() -> Array:
	var distance: float = -s

	for lane in route:
		if lane.junction != null and distance + lane.length > 0.0:
			return [lane, distance]
		distance += lane.length

	return []


func follow(delta: float) -> void:
	if car.on_rails:
		s += car.speed_mps * delta
	else:
		s = route[0].project(car.global_position, s, REACH_M)

	extend()

	while route.size() > 1 and s >= route[0].length - 0.25:
		var left: RoadMap.Lane = route.pop_front()
		s = maxf(s - left.length, 0.0) if car.on_rails else route[0].project(
			car.global_position,
			0.0,
			REACH_M,
		)
		extend()

	var moved: float = car.speed_mps * delta
	_travelled_m += moved
	_room = _room.move_toward(_room_wanted(), absf(moved) * ROOM_PER_M)


func wish_mps() -> float:
	return _speed_on(route[0], s)


func yield_s() -> float:
	return 1.0 if mood == Mood.FLEEING else persona.yield_s


func _speed_on(lane: RoadMap.Lane, at: float) -> float:
	var on_straight: float = persona.pace
	var in_bends: float = persona.bend_pace

	if mood == Mood.FLEEING:
		on_straight = maxf(on_straight, 1.0) * FLEE_PACE
		in_bends = maxf(in_bends, 1.0) * 1.15

	if lane.junction != null:
		on_straight = in_bends

	var share: float = LAPSE_PACE if _lapse_s > 0.0 else 1.0
	if gawk_s > 0.0:
		share *= GAWK_PACE

	return lane.speed_at(at, on_straight, in_bends) * share * (1.0 - LIMP_PACE_LOSS * car.wear)


func think(delta: float, gap_m: float, lead_mps: float, stop_m: float) -> void:
	var speed: float = maxf(car.speed_mps, 0.0)
	var accel: float = persona.accel
	var braking: float = persona.brake
	var headway: float = persona.headway_s

	if mood == Mood.FLEEING:
		accel = maxf(accel, 3.6)
		braking = maxf(braking, 4.2)
		headway *= 0.6

	if persona.zones_out:
		_lapse_s -= delta
		_lapse_in_s -= delta
		if _lapse_in_s <= 0.0:
			_lapse_s = LAPSE_S
			_lapse_in_s = randf_range(LAPSE_EVERY_S.x, LAPSE_EVERY_S.y)

	var overtaking: bool = passed != null
	if overtaking:
		accel *= OVERTAKE_PULL
	if tailgating:
		headway *= TAILGATE_SHARE

	var allowed: float = INF
	var bends: float = INF
	var reach: float = speed * speed / (2.0 * braking) + 18.0

	var ahead: float = 0.0
	while ahead <= reach:
		var found: Array = where(ahead)
		var lane: RoadMap.Lane = found[0]
		var safe: float = _speed_on(lane, found[1])
		var bend: float = lane.curve[lane.segment_at(found[1])] * persona.bend_pace
		allowed = minf(allowed, sqrt(safe * safe + 2.0 * braking * ahead))
		bends = minf(bends, sqrt(bend * bend + 2.0 * braking * ahead))
		ahead += 4.0

	if overtaking:
		allowed = maxf(allowed, minf(pass_mps, bends))
	elif passing_to != 0.0:
		allowed = minf(allowed, maxf(pass_mps, PASS_SPEED_MPS))

	allowed_mps = allowed

	var share: float = speed / maxf(allowed, 0.5)
	var free: float = maxf(
		accel * (1.0 - share * share * share * share),
		-braking * 1.6,
	)
	var wanted: float = free

	if gap_m < INF:
		wanted = minf(
			wanted,
			free + _hold_back(speed, gap_m, lead_mps, persona.gap_m, headway, accel, braking),
		)
	if stop_m < INF:
		wanted = minf(
			wanted,
			free + _hold_back(speed, stop_m, 0.0, LINE_GAP_M, headway, accel, braking),
		)

	if park == Park.PULLING_IN:
		var stop: float = _hold_back(speed, maxf(pass_left_m, 0.4), 0.0, 0.2, headway, accel, braking)
		wanted = minf(wanted, free + stop)
	elif park == Park.PARKED:
		wanted = minf(wanted, -1.0)

	if aborting:
		wanted = minf(wanted, maxf((abort_mps - speed) * ABORT_GAIN, -braking * 1.4))

	line_ahead_m = stop_m
	var standing: bool = speed < 0.4

	if aborting and standing and car.on_rails:
		end_pass()
	elif aborting and standing and _reverse_s <= 0.0:
		_stuck_s += delta
		if _stuck_s > ABORT_STUCK_S:
			_reverse_s = REVERSE_S
			_stuck_s = 0.0

	_waiting_s = _waiting_s + delta if standing and wanted > 0.3 else 0.0
	if standing and _waiting_s < persona.reaction_s:
		wanted = minf(wanted, 0.0)

	wanted_accel = clampf(wanted, -HARDEST_BRAKE, accel)

	blocked_s = blocked_s + delta if standing and gap_m < 8.0 and lead_mps < 0.4 else 0.0

	var free_to_go: bool = (
		standing and stop_m == INF and gap_m > 6.0 and _stunned_s <= 0.0
		and car.wear < BROKEN_WEAR and mood != Mood.CHASING and park == Park.NONE
	)
	if not aborting:
		_stuck_s = _stuck_s + delta if free_to_go else 0.0

	if _stuck_s > STUCK_S and _reverse_s <= 0.0:
		_reverse_s = REVERSE_S
		_stuck_s = 0.0

	held_s = held_s + delta if standing and park != Park.PARKED else 0.0
	if held_s > GIVE_UP_S:
		lost = true


func _hold_back(
		speed: float,
		gap: float,
		lead: float,
		stand: float,
		headway: float,
		accel: float,
		braking: float,
) -> float:
	var wanted: float = stand + maxf(
		speed * headway + speed * (speed - lead) / (2.0 * sqrt(accel * braking)),
		0.0,
	)
	var ratio: float = wanted / maxf(gap, 0.4)

	return -accel * ratio * ratio


func drive(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if passing != passing_to:
		var rate: float = shift_mps
		if rate == OVERTAKE_SHIFT_MPS:
			rate = minf(rate, PASS_RATE_MPS * 0.4 + absf(car.speed_mps) * SHIFT_PER_MPS)
		passing = move_toward(passing, passing_to, rate * delta)

	peek = move_toward(peek, peek_to, PEEK_RATE_MPS * delta)

	if passing_to != 0.0 and park == Park.NONE and passed == null and skirting == null:
		pass_left_m -= maxf(car.speed_mps, 0.0) * delta
		if pass_left_m <= 0.0:
			end_pass()

	_tick_habits(delta)

	if car.bumped > 0.0:
		_on_bump(car.bumped)
		car.bumped = 0.0

	if mood != Mood.NORMAL:
		_mood_s -= delta
		if car.wear >= BROKEN_WEAR:
			needs_road = mood == Mood.CHASING
			mood = Mood.NORMAL
		elif _mood_s <= 0.0:
			if mood == Mood.CHASING:
				_give_up_chase()
			else:
				mood = Mood.NORMAL

	_reverse_s = maxf(_reverse_s - delta, 0.0)
	if backing_m > 0.0:
		_backing_s += delta
		backing_m -= maxf(-car.speed_mps, 0.0) * delta
		_reverse_s = delta
		var rolling: float = maxf(-car.speed_mps, 0.0)
		if _backing_s > BACK_MOST_S or backing_m < rolling * rolling / (2.0 * BACK_STOPS_MPS2):
			backing_m = 0.0

	car.reversing = _reverse_s > 0.0

	var look: float = clampf(LOOK_BASE_M + car.speed_mps * LOOK_PER_MPS, LOOK_BASE_M, LOOK_MAX_M)
	var target: Vector3 = car.global_transform.affine_inverse() * point_ahead(look)
	var reach: float = maxf(target.x * target.x + target.z * target.z, 1.0)
	var lock: float = car.model.max_steer_rad
	var slip: float = car.speed_mps / UNDERSTEER_MPS
	var angle: float = clampf(
		atan(car.model.wheelbase_m * 2.0 * -target.x / reach) * (1.0 + slip * slip),
		-lock,
		lock,
	)
	car.steer = angle
	car.handbrake = 0.0
	car.stopped_hard = park == Park.PARKED or _stunned_s > 0.0 or car.wear >= BROKEN_WEAR

	if car.wear >= BROKEN_WEAR:
		car.reversing = false
		car.throttle = 0.0
		car.brake = 0.6
		wanted_accel = minf(wanted_accel, 0.0)

		return

	if _stunned_s > 0.0:
		_stunned_s -= delta
		car.reversing = false
		car.throttle = 0.0
		car.brake = 0.7

		if _stunned_s <= 0.0:
			_recover()

		return

	if mood == Mood.CHASING:
		_chase(delta, space, lock)

		return

	if car.reversing:
		car.steer = 0.0 if aborting or backing_m > 0.0 else -angle
		car.throttle = 0.5
		car.brake = 0.0
		if backing_m > 0.0:
			car.throttle = BACK_THROTTLE if car.speed_mps > -BACK_MPS else 0.0

		return

	_pedals()

	if brake_check_s > 0.0:
		car.throttle = 0.0
		car.brake = 0.95
	elif startle_s > 0.0:
		car.throttle = 0.0
		car.brake = maxf(car.brake, STARTLE_BRAKE)

	if _launch_s > 0.0 and wanted_accel > 0.0 and line_ahead_m == INF:
		car.throttle = 1.0
		car.brake = 0.0

	if park == Park.PARKED:
		car.throttle = 0.0
		car.brake = 0.5


func is_stunned() -> bool:
	return _stunned_s > 0.0 or car.wear >= BROKEN_WEAR


func is_broken() -> bool:
	return car.wear >= BROKEN_WEAR


func wants_to_park() -> bool:
	return (
		persona.parks and park == Park.NONE and _park_s <= 0.0 and mood == Mood.NORMAL
		and route[0].junction == null and route[0].right == null and passing_to == 0.0
		and route[0].length - s > PARK_ROOM_M + 6.0 and car.speed_mps > 3.0 and not is_stunned()
		and not is_raised() and not route[0].loose
	)


func is_raised() -> bool:
	return route[0].point_at(s).y > RAISED_M


func pull_over() -> void:
	park = Park.PULLING_IN
	passing_to = PARK_ASIDE_M
	pass_left_m = PARK_ROOM_M
	shift_mps = PASS_RATE_MPS
	peek_to = 0.0


func _tick_habits(delta: float) -> void:
	brake_check_s -= delta
	startle_s -= delta
	gawk_s -= delta
	_launch_s -= delta
	_slide_s -= delta
	_park_s -= delta

	_tick_parking(delta)

	if passing_to < 0.0 and park == Park.NONE and passed == null and skirting == null:
		var near: Array = next_junction()
		if not near.is_empty() and near[1] < PASS_ENDS_M:
			end_pass()

	if persona.slides and mood != Mood.CHASING:
		var lane: RoadMap.Lane = route[0]
		if (
			lane.junction != null and lane.turn != RoadMap.Turn.STRAIGHT and lane != _slid
			and car.speed_mps > SLIDE_FROM_MPS and room_ahead_m > SLIDE_ROOM_M
		):
			_slid = lane
			_slide_s = SLIDE_S

	car.rear_grip = SLIDE_GRIP if _slide_s > 0.0 else 1.0


func _tick_parking(delta: float) -> void:
	if park == Park.PULLING_IN:
		pass_left_m -= maxf(car.speed_mps, 0.0) * delta

		if car.speed_mps < 0.3 and (pass_left_m < 8.0 or absf(passing - passing_to) < 0.3):
			park = Park.PARKED
			_park_s = randf_range(PARK_FOR_S.x, PARK_FOR_S.y)
		elif mood != Mood.NORMAL:
			park = Park.LEAVING
			passing_to = 0.0
	elif park == Park.PARKED and (_park_s <= 0.0 or mood != Mood.NORMAL):
		park = Park.LEAVING
		passing_to = 0.0
	elif park == Park.LEAVING and absf(passing) < 0.2:
		park = Park.NONE
		_park_s = randf_range(PARK_EVERY_S.x, PARK_EVERY_S.y)




func _on_bump(jolt: float) -> void:
	if mood == Mood.CHASING:
		_stunned_s = 0.35 if jolt > REAL_CRASH_MPS else 0.0

		return

	if jolt <= REAL_CRASH_MPS:
		if mood == Mood.NORMAL:
			_stunned_s = maxf(_stunned_s, BUMP_PAUSE_S * 0.5)

		return

	if is_instance_valid(blame):
		threat = blame

	var by_threat: bool = (
		is_instance_valid(threat)
		and threat.global_position.distance_to(car.global_position) < CULPRIT_M
	)

	match persona.temper:
		AIPersonality.Temper.STOPS:
			_stunned_s = randf_range(5.0, 11.0)
		AIPersonality.Temper.CARRIES_ON:
			_stunned_s = BUMP_PAUSE_S
		AIPersonality.Temper.FLEES:
			_stunned_s = 0.7
			_next_mood = Mood.FLEEING
		AIPersonality.Temper.CHASES:
			_stunned_s = 0.9
			if by_threat:
				_next_mood = Mood.CHASING


func _recover() -> void:
	if mood == Mood.CHASING:
		return

	_check_position()

	if _next_mood == Mood.NORMAL:
		return

	mood = _next_mood
	_next_mood = Mood.NORMAL
	_mood_s = CHASE_S if mood == Mood.CHASING else FLEE_S
	end_pass()


func _chase(delta: float, space: PhysicsDirectSpaceState3D, lock: float) -> void:
	var from: Vector3 = car.global_position

	if car.global_basis.y.y < TIPPED:
		mood = Mood.NORMAL
		lost = true

		return

	if (
		not is_instance_valid(threat)
		or from.distance_to(threat.global_position) > CHASE_GIVE_UP_M
	):
		_give_up_chase()

		return

	var away: float = from.distance_to(threat.global_position)
	var aim: Vector3 = threat.global_position + threat.linear_velocity * clampf(away / 25.0, 0.0, 1.0)
	var local: Vector3 = car.global_transform.affine_inverse() * aim
	var angle: float = clampf(atan2(-local.x, -local.z), -lock, lock)
	var speed: float = car.speed_mps

	wanted_accel = 0.0
	held_s = 0.0

	if car.reversing:
		car.steer = -angle
		car.throttle = 0.5
		car.brake = 0.0

		return

	car.steer = angle

	var wanted: float = minf(7.0 + away * 0.5, CHASE_MOST_MPS)
	if absf(angle) > lock * 0.7:
		wanted = minf(wanted, 8.0)

	var short: float = wanted - speed
	car.throttle = clampf(short * 0.35, 0.0, 1.0)
	car.brake = clampf(-short * 0.12, 0.0, 0.8)

	var walled: bool = _wall_ahead(space, speed)
	if walled:
		car.throttle = 0.0
		car.brake = 0.9

	_stuck_s = _stuck_s + delta if absf(speed) < 1.0 else 0.0

	if _stuck_s > CHASE_STUCK_S or (walled and absf(speed) < 1.5):
		_reverse_s = REVERSE_S
		_stuck_s = 0.0


func _give_up_chase() -> void:
	threat = player
	mood = Mood.FLEEING
	_mood_s = STORM_OFF_S
	_reverse_s = REVERSE_S
	_stuck_s = 0.0
	needs_road = true


func _wall_ahead(space: PhysicsDirectSpaceState3D, speed: float) -> bool:
	if _wall_ray == null:
		_wall_ray = PhysicsRayQueryParameters3D.new()
		_wall_ray.collision_mask = 1
		_wall_ray.exclude = [car.get_rid()]

	var from: Vector3 = car.global_position + car.global_basis.y * 0.55
	_wall_ray.from = from
	_wall_ray.to = from - car.global_basis.z * (3.5 + maxf(speed, 0.0) * 0.5)

	var hit: Dictionary = space.intersect_ray(_wall_ray)

	return (
		not hit.is_empty() and not hit["collider"] is RigidBody3D
		and absf((hit["normal"] as Vector3).y) < 0.5
	)


func _pedals() -> void:
	var speed: float = car.speed_mps

	if speed < -ROLLING_BACK_MPS:
		car.throttle = 0.0
		car.brake = 0.8

		return

	var open_road: bool = line_ahead_m == INF and room_ahead_m > LAUNCH_ROOM_M
	if (
		persona.launches and open_road and speed < LAUNCH_BELOW_MPS and wanted_accel > 1.5
		and _launch_s < -3.0
	):
		_launch_s = LAUNCH_S

	if speed < 0.35 and wanted_accel < 0.15:
		car.throttle = 0.0
		car.brake = 0.4

		return

	if wanted_accel > -0.35:
		var force: float = car.mass * (wanted_accel + 0.15) + car.resistance_n()
		car.throttle = clampf(force / maxf(car.full_force_n(), 1.0), 0.0, 1.0)
		car.brake = 0.0

		if speed < 1.0 and wanted_accel > 0.3:
			car.throttle = maxf(car.throttle, CREEP_THROTTLE)
	else:
		car.throttle = 0.0
		car.brake = clampf(
			(-wanted_accel * car.mass - car.resistance_n()) / car.full_brake_n(),
			0.0,
			1.0,
		)


func _check_position() -> void:
	if car.global_basis.y.y < TIPPED:
		lost = true

		return

	var gap: float = car.global_position.distance_to(route[0].point_at(s))
	if gap > LOST_M:
		needs_road = true


func is_off_route() -> bool:
	return car.global_position.distance_to(route[0].point_at(s)) > OFF_ROUTE_M + absf(passing)


func wants_round(after_share: float) -> bool:
	return (
		blocked_s > persona.patience_s * after_share and passing_to == 0.0 and park == Park.NONE
		and mood != Mood.CHASING and backing_m <= 0.0 and not is_stunned()
	)


func go_round(obstacle: RigidBody3D, aside: float) -> void:
	var from: float = passing + _lane_offset(0.0)
	start_pass(0.0, PASS_SPEED_MPS + ROUND_BOLD_MPS * persona.boldness, aside)
	passing = from
	skirting = obstacle
	shift_mps = ROUND_SHIFT_MPS


func back_off(length_m: float) -> void:
	backing_m = length_m
	_backing_s = 0.0


func start_pass(length_m: float, speed_mps: float, aside: float = -PASS_WIDTH_M) -> void:
	passed = null
	skirting = null
	aborting = false
	passing_to = aside
	pass_left_m = length_m
	pass_mps = speed_mps
	shift_mps = PASS_RATE_MPS if speed_mps <= PASS_SPEED_MPS else SWERVE_RATE_MPS * 0.6
	blocked_s = 0.0


func overtake(slower: RigidBody3D, speed_mps: float) -> void:
	start_pass(0.0, speed_mps)
	passed = slower
	shift_mps = OVERTAKE_SHIFT_MPS
	tailgating = false
	peek_to = 0.0


func swerve(aside: float) -> void:
	passing_to = aside
	pass_left_m = 14.0
	pass_mps = maxf(car.speed_mps, PASS_SPEED_MPS)
	shift_mps = SWERVE_RATE_MPS


func end_pass() -> void:
	if skirting != null:
		passing -= _own_offset(0.0)
		shift_mps = PASS_RATE_MPS
	elif passed != null:
		shift_mps = OVERTAKE_SHIFT_MPS
	passed = null
	skirting = null
	aborting = false
	passing_to = 0.0


func _forget_pass() -> void:
	passed = null
	skirting = null
	backing_m = 0.0
	aborting = false
	tailgating = false
	behind_s = 0.0
	peek = 0.0
	peek_to = 0.0


func change_lane(lane: RoadMap.Lane, at: float) -> void:
	var side: Vector3 = lane.direction_at(at).cross(Vector3.UP)
	var offset: float = (car.global_position - lane.point_at(at)).dot(side)

	route = [lane]
	s = at
	_forget_pass()
	passing = offset - _lane_offset(0.0)
	passing_to = 0.0
	shift_mps = PASS_RATE_MPS
	blocked_s = 0.0
	extend()
