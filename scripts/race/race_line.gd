class_name RaceLine
extends RefCounted

const KERB_M: float = 1.9
const PASS_EDGE_M: float = 1.4
const SWERVE_EDGE_M: float = 0.6

const SMOOTH_PASSES: int = 140
const RELAX: float = 1.6

const BEND_SPAN: int = 2

const LATERAL_MPS2: float = 9.0
const BRAKE_MPS2: float = 5.2
const TOP_MPS: float = 55.0

const CREST_SHARE: float = 0.6
const GRAVITY: float = 9.81

const BEHIND_M: float = 12.0
const AHEAD_M: float = 30.0
const LOST_M: float = 25.0

const BEND_RADIUS_M: float = 600.0

var lane: RoadMap.Lane

var length: float = 0.0
var half_width: float = 0.0

var first_bend_m: float = 0.0
var grips: PackedFloat32Array = PackedFloat32Array()

var _centre: PackedVector3Array = PackedVector3Array()
var _centre_run: PackedFloat32Array = PackedFloat32Array()
var _centre_length: float = 0.0

var _offsets: PackedFloat32Array = PackedFloat32Array()
var _count: int = 0
var _step_m: float = 4.0


func _init(track: TrackPath, grip_at: Callable) -> void:
	_centre = track.points
	half_width = track.half_width
	_count = _centre.size()

	_centre_run.resize(_count)
	for i in range(1, _count):
		_centre_run[i] = _centre_run[i - 1] + _centre[i - 1].distance_to(_centre[i])

	_centre_length = _centre_run[-1] + _centre[-1].distance_to(_centre[0])

	var normals: PackedVector3Array = _smooth()
	_build_lane(normals, grip_at)
	first_bend_m = _find_bend()


func release() -> void:
	lane.next.clear()


func along(at: Vector3, near_s: float) -> float:
	var first: int = floori((near_s - BEHIND_M) / _step_m)
	var last: int = ceili((near_s + AHEAD_M) / _step_m)
	var found: Array = _closest(at, first, last)

	if found[1] > LOST_M * LOST_M:
		return along_any(at)

	return found[0]


func along_any(at: Vector3) -> float:
	return _closest(at, 0, _count - 1)[0]


func gap(from_s: float, to_s: float) -> float:
	return fposmod(to_s - from_s + length * 0.5, length) - length * 0.5


func lateral(at: Vector3, s: float) -> float:
	var right: Vector3 = lane.direction_at(s).cross(Vector3.UP).normalized()

	return (at - lane.point_at(s)).dot(right)


func room(from_s: float, ahead_m: float, edge_m: float = PASS_EDGE_M) -> Vector2:
	var left: float = INF
	var right: float = INF

	var index: int = lane.segment_at(fposmod(from_s, length))

	for k in range(ceili(ahead_m / _step_m) + 1):
		var at: int = (index + k) % _count
		var offset: float = _offsets[at]
		left = minf(left, half_width - edge_m + offset)
		right = minf(right, half_width - edge_m - offset)

	return Vector2(maxf(left, 0.0), maxf(right, 0.0))


func offset_at(s: float) -> float:
	var at: float = fposmod(s, length)
	var index: int = lane.segment_at(at) % _count

	var span: float = lane.run[index + 1] - lane.run[index]
	var share: float = clampf((at - lane.run[index]) / maxf(span, 0.01), 0.0, 1.0)

	return lerpf(_offsets[index], _offsets[(index + 1) % _count], share)


func grip_on(s: float) -> float:
	return grips[lane.segment_at(fposmod(s, length)) % _count]


func slot(back_m: float, aside_m: float) -> Array:
	var at: float = fposmod(_centre_length - back_m, _centre_length)
	var index: int = clampi(_centre_run.bsearch(at) - 1, 0, _count - 1)
	var next: int = (index + 1) % _count

	var span: float = _centre_run[next] - _centre_run[index] if next > index else _step_m
	var share: float = clampf((at - _centre_run[index]) / maxf(span, 0.01), 0.0, 1.0)

	var forward: Vector3 = _centre[next] - _centre[index]
	forward = Vector3(forward.x, 0.0, forward.z).normalized()

	var point: Vector3 = _centre[index].lerp(_centre[next], share)

	return [point + forward.cross(Vector3.UP) * aside_m, forward]


func _smooth() -> PackedVector3Array:
	var normals := PackedVector3Array()

	var x := PackedFloat32Array()
	var z := PackedFloat32Array()

	var nx := PackedFloat32Array()
	var nz := PackedFloat32Array()

	normals.resize(_count)
	x.resize(_count)
	z.resize(_count)
	nx.resize(_count)
	nz.resize(_count)

	for i in _count:
		var heading: Vector3 = _centre[(i + 1) % _count] - _centre[posmod(i - 1, _count)]
		var right := Vector3(-heading.z, 0.0, heading.x).normalized()

		normals[i] = right
		x[i] = _centre[i].x
		z[i] = _centre[i].z
		nx[i] = right.x
		nz[i] = right.z

	_step_m = _centre_length / _count
	_offsets.resize(_count)

	var reach: float = maxf(half_width - KERB_M, 0.0)

	for pass_number in SMOOTH_PASSES:
		for i in _count:
			var before: int = posmod(i - 1, _count)
			var after: int = (i + 1) % _count

			var middle_x: float = (
				x[before] + nx[before] * _offsets[before] + x[after] + nx[after] * _offsets[after]
			) * 0.5
			var middle_z: float = (
				z[before] + nz[before] * _offsets[before] + z[after] + nz[after] * _offsets[after]
			) * 0.5

			var wanted: float = (middle_x - x[i]) * nx[i] + (middle_z - z[i]) * nz[i]
			_offsets[i] = clampf(lerpf(_offsets[i], wanted, RELAX), -reach, reach)

	return normals


func _build_lane(normals: PackedVector3Array, grip_at: Callable) -> void:
	lane = RoadMap.Lane.new()

	grips.clear()
	for i in _count:
		lane.points.append(_centre[i] + normals[i] * _offsets[i])
		grips.append(grip_at.call(_centre[i]))

	lane.points.append(lane.points[0])
	lane.finish()
	length = lane.length
	_step_m = length / _count

	var plan := PackedFloat32Array()
	plan.resize(_count)

	for i in _count:
		var before: Vector3 = lane.points[posmod(i - BEND_SPAN, _count)]
		var here: Vector3 = lane.points[i]
		var after: Vector3 = lane.points[(i + BEND_SPAN) % _count]

		var first := Vector2(here.x - before.x, here.z - before.z)
		var second := Vector2(after.x - here.x, after.z - here.z)

		var arc: float = first.length() + second.length()
		var speed: float = TOP_MPS

		if arc > 0.1:
			var bend: float = 2.0 * absf(first.angle_to(second)) / arc
			if bend > 0.0005:
				speed = minf(speed, sqrt(LATERAL_MPS2 * grips[i] / bend))

			var rise: float = before.y - 2.0 * here.y + after.y
			if rise < -0.001:
				speed = minf(speed, sqrt(CREST_SHARE * GRAVITY * arc * arc * 0.25 / -rise))

		plan[i] = speed

	for round_number in 2:
		for i in range(_count - 1, -1, -1):
			var next: int = (i + 1) % _count
			var span: float = lane.run[i + 1] - lane.run[i]

			var braking: float = BRAKE_MPS2 * grips[i]
			plan[i] = minf(plan[i], sqrt(plan[next] * plan[next] + 2.0 * braking * span))

	plan.append(plan[0])

	lane.curve = plan
	lane.safe = plan
	lane.limit = TOP_MPS
	lane.width = half_width * 2.0
	lane.next.append(lane)


func _find_bend() -> float:
	var reach: float = _step_m * 2.0
	var at: float = 0.0

	while at < length * 0.5:
		var before: Vector3 = lane.direction_at(fposmod(at - reach, length))
		var after: Vector3 = lane.direction_at(fposmod(at + reach, length))
		var turn: float = Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))

		if absf(turn) * BEND_RADIUS_M > reach * 2.0:
			break

		at += _step_m

	return at


func _closest(at: Vector3, first: int, last: int) -> Array:
	var best: float = INF
	var found: float = 0.0

	for k in range(first, last + 1):
		var i: int = posmod(k, _count)

		var from: Vector3 = lane.points[i]
		var step: Vector3 = lane.points[i + 1] - from
		var size: float = step.length_squared()

		var share: float = clampf((at - from).dot(step) / size, 0.0, 1.0) if size > 0.0001 else 0.0
		var apart: float = at.distance_squared_to(from + step * share)

		if apart < best:
			best = apart
			found = lane.run[i] + (lane.run[i + 1] - lane.run[i]) * share

	return [fposmod(found, length), best]
