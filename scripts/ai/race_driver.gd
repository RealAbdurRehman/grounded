class_name RaceDriver
extends AIDriver

const GAIN: float = 8.0
const GRIP_USE: float = 0.75

const GRAVITY: float = 9.81
const AHEAD_M: float = 320.0

const PUSH_SHARE: float = 0.10

const START_DELAY_S: Vector2 = Vector2(0.05, 0.4)
const PASS_WAIT_S: float = 4.0
const SHIFT_MPS: float = 2.2

const GRID_HOLD_M: float = 30.0

const MERGE_M: float = 150.0
const MERGE_SOONEST_M: float = 110.0
const MERGE_SPREAD_M: float = 60.0

var line: RaceLine

var progress: float = 0.0
var finished: bool = false
var finish_s: float = 0.0

var holding: bool = true

var pass_s: float = 0.0
var aside_to: float = 0.0

var skip_ahead_m: float = 0.0
var pass_wait_s: float = 0.0

var _along: float = 0.0
var _going: bool = false
var _go_in_s: float = 0.0

var _gridded: bool = false
var _grid_m: float = 0.0

var _merge_from_m: float = 0.0
var _merge_to_m: float = 0.0


func _init(driven: AICar, who: AIPersonality, track: RaceLine) -> void:
	super(driven, who)

	line = track
	steady = true
	route_ahead_m = AHEAD_M


static func grip_scale(model: AICarModel) -> float:
	var total: float = 0.0
	for corner in model.corners:
		total += corner.tire.peak_lateral_force_n(corner.static_load) / corner.static_load

	var mu: float = total / model.corners.size()

	return sqrt(mu * GRAVITY * GRIP_USE / RaceLine.LATERAL_MPS2)


func line_up(at: Vector3) -> void:
	var on: float = line.along_any(at)

	start(line.lane, on)
	_along = on
	progress = line.gap(0.0, on)

	passing = line.lateral(at, on)
	passing_to = passing
	aside_to = passing
	pass_left_m = INF
	pass_mps = RaceLine.TOP_MPS * 2.0

	_gridded = true
	_grid_m = passing + line.offset_at(on)
	_merge_to_m = maxf(line.first_bend_m, MERGE_SOONEST_M) + randf_range(0.0, MERGE_SPREAD_M)
	_merge_from_m = maxf(_merge_to_m - MERGE_M, GRID_HOLD_M)


func resting_aside() -> float:
	if not _gridded:
		return 0.0

	var share: float = 1.0 - smoothstep(_merge_from_m, _merge_to_m, progress)
	_gridded = share > 0.0

	return (_grid_m - line.offset_at(s)) * share


func respawn(at: float) -> void:
	progress += line.gap(s, at)
	_along = at
	pass_s = 0.0
	aside_to = 0.0
	_gridded = false

	calm_down()
	start(line.lane, at)


func go() -> void:
	_going = true
	_go_in_s = randf_range(START_DELAY_S.x, START_DELAY_S.y)
	pass_wait_s = PASS_WAIT_S


func follow(delta: float) -> void:
	super(delta)

	progress += line.gap(_along, s)
	_along = s


func drive(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if holding and _going:
		_go_in_s -= delta
		holding = _go_in_s > 0.0

	if not holding:
		pass_wait_s -= delta

	shift_mps = minf(
		minf(OVERTAKE_SHIFT_MPS, PASS_RATE_MPS * 0.4 + absf(car.speed_mps) * SHIFT_PER_MPS),
		SHIFT_MPS * line.grip_on(s),
	)

	super(delta, space)

	if holding:
		car.throttle = 0.0
		car.brake = 1.0


func _speed_on(lane: RoadMap.Lane, at: float) -> float:
	return super(lane, at) * (1.0 + PUSH_SHARE if passed != null else 1.0)


func _free_accel(speed: float, allowed: float, accel: float, braking: float) -> float:
	return clampf((allowed - speed) * GAIN, -braking * 1.6, accel)


func _on_bump(_jolt: float) -> void:
	pass
