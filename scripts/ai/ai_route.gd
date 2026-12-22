class_name AIRoute
extends RefCounted

enum Park { NONE, PULLING_IN, PARKED, LEAVING }

const PEEK_M: float = 0.75

const ROOM_MARGIN_M: float = 0.25
const MOST_ROOM_M: float = 0.8

const ONCOMING_ROOM_M: float = 0.25
const TIGHT_ROOM_M: float = 0.2
const ROOM_PER_M: float = 0.12

const SITS_ASIDE: float = 0.8

const WAVE_M: Vector2 = Vector2(22.0, 40.0)
const RIPPLE_M: Vector2 = Vector2(8.0, 13.0)
const RIPPLE_SHARE: float = 0.55

const ROUTE_AHEAD_M: float = 140.0
const REACH_M: float = 14.0
const LAPSE_S: float = 2.5

var car: AICar
var persona: AIPersonality

var route: Array[RoadMap.Lane] = []
var s: float = 0.0

var passing: float = 0.0
var passing_to: float = 0.0
var skirting: RigidBody3D = null

var steady: bool = false
var route_ahead_m: float = ROUTE_AHEAD_M

var peek: float = 0.0
var park: Park = Park.NONE

var _travelled_m: float = 0.0
var _sits: float = 0.0

var _waves: Vector2 = Vector2.ZERO
var _phases: Vector2 = Vector2.ZERO
var _room: Vector2 = Vector2.ZERO

var _lapse_s: float = 0.0


func _shape_path() -> void:
	_sits = randf_range(-SITS_ASIDE, SITS_ASIDE)
	_waves = Vector2(
		TAU / randf_range(WAVE_M.x, WAVE_M.y),
		TAU / randf_range(RIPPLE_M.x, RIPPLE_M.y),
	)
	_phases = Vector2(randf() * TAU, randf() * TAU)


func extend() -> void:
	var ahead: float = -s
	for lane in route:
		ahead += lane.length

	while ahead < route_ahead_m:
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
