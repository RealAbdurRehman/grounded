class_name TireRut
extends RefCounted

const SLIP_FROM_MPS: float = 0.6
const SLIP_FULL_MPS: float = 6.0

const CHURN_RISE_M: float = 0.45
const CHURN_FALL_M: float = 0.7

const PASS_GAIN: float = 0.2
const AHEAD_M: float = 0.06

const LOAD_SMOOTHING_S: float = 0.25

const SETTLE_MPS: float = 0.04
const SINK_PER_M: float = 0.1

const MAX_SETTLE_MPS: float = 0.2
const AIR_RECOVER_MPS: float = 0.8

const SPIN_FROM_MPS: float = 1.0
const MAX_SPIN_MPS: float = 15.0

const DIG_LEAVE_M: float = 0.35
const DEEPEST_RADII: float = 0.5

const SAME_SPOT_M: float = 0.15

const MIN_PATCH_M: float = 0.1
const MAX_PATCH_M: float = 0.35

const TREAD_SHARE: float = 0.92

const STILL_MPS: float = 0.5

const STAMP_M: float = 0.1
const SHORT_STAMP_M: float = 0.04
const STILL_STAMP_S: float = 0.05
const DEPTH_STEP_M: float = 0.004
const STILL_LENGTH_M: float = 0.01
const JUMP_M: float = 1.5

const HEAP_FROM_MPS: float = 3.0
const HEAP_BELOW_MPS: float = 2.0

const HEAP_BACK_M: float = 0.12
const HEAP_RADIUS_M: float = 0.26

const HEAP_SHARE: float = 0.55
const MAX_HEAP_M: float = 0.08

const SHOVE_GAIN: float = 1.2
const MIN_UPRIGHT: float = 0.25

const PATTERN_START_M: float = 10.0


class Trail extends RefCounted:
	var load_n: float = 0.0
	var dig_m: float = 0.0
	var anchor: Vector3

	var ground: RutLayers.Ground
	var style: RutStyle

	var point: Vector3
	var depth: float = 0.0
	var churn: float = 0.0
	var pattern_m: float = 0.0
	var since_s: float = 0.0

	var heading: Vector3
	var half_m: float = 0.1
	var footprint_m: float = 0.1


class Contact extends RefCounted:
	var wheel: Wheel
	var style: RutStyle
	var ground: RutLayers.Ground

	var forward: Vector3
	var normal: Vector3
	var moving: Vector3
	var heading: Vector3

	var speed_mps: float = 0.0
	var rim_mps: float = 0.0
	var spin_mps: float = 0.0
	var slip_mps: float = 0.0
	var slip: float = 0.0


var layers: RutLayers

var _vehicle: RoadCar
var _trails: Array[Trail] = []
var _contact: Contact = Contact.new()


func _init(vehicle: RoadCar) -> void:
	_vehicle = vehicle
	layers = RutLayers.shared(vehicle)

	for i in range(vehicle.wheels.size()):
		_trails.append(Trail.new())


func step(delta: float) -> void:
	for i in range(_trails.size()):
		_follow(_trails[i], _vehicle.wheels[i], delta)


func _follow(trail: Trail, wheel: Wheel, delta: float) -> void:
	if not wheel.is_grounded or wheel.detached:
		wheel.sink_m = move_toward(wheel.sink_m, 0.0, AIR_RECOVER_MPS * delta)
		trail.load_n = wheel.normal_load_n
		trail.dig_m = 0.0
		_close(trail)

		return

	if not _read_contact(wheel):
		_close(trail)

		return

	var style: RutStyle = wheel.surface.rut
	var ground: RutLayers.Ground = null
	if style != null and not wheel.ground_body() is RigidBody3D:
		ground = layers.ground_for(wheel.ground_body(), style)

	if ground == null:
		_sink_toward(wheel, 0.0, 0.0, delta)
		trail.load_n = wheel.normal_load_n
		trail.dig_m = 0.0
		_close(trail)

		return

	_contact.style = style
	_contact.ground = ground

	_press(trail, delta)
	_mark(trail, delta)


func _read_contact(wheel: Wheel) -> bool:
	var normal: Vector3 = wheel.contact_normal
	var rolling: Vector3 = wheel.spin_axis(_vehicle).cross(normal)
	if rolling.length_squared() < MIN_UPRIGHT:
		return false

	_contact.wheel = wheel
	_contact.normal = normal
	_contact.forward = rolling.normalized()

	var com: Vector3 = _vehicle.to_global(_vehicle.center_of_mass)
	var moving: Vector3 = (_vehicle.linear_velocity + _vehicle.angular_velocity.cross(
			wheel.contact_point - com
		))
	_contact.moving = moving - normal * moving.dot(normal)
	_contact.speed_mps = _contact.moving.length()

	_contact.rim_mps = wheel.angular_velocity_rad_s * wheel.rolling_radius_m()
	_contact.spin_mps = absf(_contact.rim_mps - _contact.moving.dot(_contact.forward))
	_contact.slip_mps = (_contact.moving - _contact.forward * _contact.rim_mps).length()
	_contact.slip = smoothstep(SLIP_FROM_MPS, SLIP_FULL_MPS, _contact.slip_mps)

	if _contact.speed_mps > STILL_MPS:
		_contact.heading = _contact.moving / _contact.speed_mps
	else:
		_contact.heading = _contact.forward * _facing()

	return true


func _facing() -> float:
	return -1.0 if _contact.rim_mps < -STILL_MPS else 1.0


func _patch_m(wheel: Wheel, load_n: float) -> float:
	var pressure_pa: float = maxf(wheel.inflation.gauge_kpa, 50.0) * 1000.0
	var width: float = wheel.suspension_config.width_m()

	return clampf(load_n / pressure_pa / width, MIN_PATCH_M, MAX_PATCH_M)


func _footprint_m(wheel: Wheel) -> float:
	var radius: float = wheel.suspension_config.wheel_radius
	var chord: float = 2.0 * sqrt(maxf(wheel.sink_m * (2.0 * radius - wheel.sink_m), 0.0))

	return maxf(_patch_m(wheel, wheel.normal_load_n), chord)


func _press(trail: Trail, delta: float) -> void:
	var wheel: Wheel = _contact.wheel
	var style: RutStyle = _contact.style
	var radius: float = wheel.suspension_config.wheel_radius

	trail.load_n = lerpf(trail.load_n, wheel.normal_load_n, 1.0 - exp(-delta / LOAD_SMOOTHING_S))

	var depth: float = style.sinkage_m(
		trail.load_n,
		wheel.suspension_config.width_m(),
		radius,
		_patch_m(wheel, trail.load_n),
	)

	var ahead: Vector3 = _contact.heading * (_footprint_m(wheel) * 0.5 + AHEAD_M)
	var before: float = layers.depth_at(_contact.ground, wheel.contact_point + ahead)
	if before > depth * 0.5:
		depth = maxf(before, depth) + depth * PASS_GAIN

	depth = minf(depth, style.layer_m)

	var limit: float = minf(style.dig_limit_m, radius * DEEPEST_RADII)
	var spin: float = clampf(_contact.spin_mps - SPIN_FROM_MPS, 0.0, MAX_SPIN_MPS)

	trail.dig_m *= exp(-_contact.speed_mps * delta / DIG_LEAVE_M)
	trail.dig_m = minf(trail.dig_m + spin * style.dig_per_slip_m * delta, limit)

	depth = minf(depth + trail.dig_m, limit)

	if wheel.contact_point.distance_to(trail.anchor) < SAME_SPOT_M:
		depth = maxf(depth, minf(wheel.sink_m, limit))
	else:
		trail.anchor = wheel.contact_point

	_sink_toward(wheel, depth, spin * style.dig_per_slip_m, delta)


func _sink_toward(wheel: Wheel, depth: float, digging_mps: float, delta: float) -> void:
	var rate: float = SETTLE_MPS + _contact.speed_mps * SINK_PER_M
	if depth > wheel.sink_m:
		rate = minf(rate, MAX_SETTLE_MPS) + digging_mps

	wheel.sink_m = move_toward(wheel.sink_m, depth, rate * delta)


func _mark(trail: Trail, delta: float) -> void:
	var wheel: Wheel = _contact.wheel
	var style: RutStyle = _contact.style
	var at: Vector3 = wheel.contact_point

	if style.slide_only > 0.0 and _contact.slip <= 0.1:
		_close(trail)

		return

	var right: Vector3 = _contact.forward.cross(_contact.normal).normalized()
	var ahead: float = absf(_contact.heading.dot(_contact.forward))
	var sideways: float = absf(_contact.heading.dot(right))

	var tread: float = wheel.suspension_config.width_m() * TREAD_SHARE
	var footprint: float = _footprint_m(wheel)

	var fresh: bool = trail.ground != _contact.ground or at.distance_to(trail.point) > JUMP_M
	if fresh:
		_close(trail)

		trail.ground = _contact.ground
		trail.pattern_m = randf() * PATTERN_START_M
		trail.churn = _contact.slip if _contact.speed_mps < STILL_MPS else 0.0
		trail.point = at

	trail.style = style
	trail.heading = _contact.heading
	trail.half_m = (tread * ahead + footprint * sideways) * 0.5
	trail.footprint_m = footprint
	trail.since_s += delta

	if fresh:
		_stamp_still(trail)

		return

	var moved: float = Vector2(at.x - trail.point.x, at.z - trail.point.z).length()
	var deeper: float = absf(wheel.sink_m - trail.depth)

	if moved >= STAMP_M or (moved >= SHORT_STAMP_M and deeper >= DEPTH_STEP_M):
		_stamp_to(trail, at, moved)
	elif trail.since_s >= STILL_STAMP_S and _is_working(deeper):
		_stamp_still(trail)


func _is_working(deeper: float) -> bool:
	if deeper >= DEPTH_STEP_M:
		return true

	return _contact.spin_mps > HEAP_FROM_MPS and _contact.speed_mps < HEAP_BELOW_MPS


func _new_stamp(trail: Trail) -> RutStamp:
	var stamp := RutStamp.new()
	var wheel: Wheel = _contact.wheel

	var right: Vector3 = _contact.forward.cross(_contact.normal).normalized()
	var across: Vector3 = trail.heading.cross(_contact.normal).normalized()
	var load_n: float = maxf(wheel.normal_load_n, 1.0)

	stamp.style = trail.style
	stamp.half_m = trail.half_m
	stamp.churn_from = trail.churn
	stamp.churn_to = trail.churn
	stamp.shove = clampf(
		-wheel.lateral_force_n / load_n * right.dot(across) * SHOVE_GAIN,
		-1.0,
		1.0,
	)

	return stamp


func _stamp_to(trail: Trail, at: Vector3, moved: float) -> void:
	var stamp: RutStamp = _new_stamp(trail)
	var from := Vector2(trail.point.x, trail.point.z)

	stamp.from = from
	stamp.along = (Vector2(at.x, at.z) - from) / moved
	stamp.length = moved

	stamp.depth_from = trail.depth
	stamp.depth_to = _contact.wheel.sink_m
	stamp.pattern_m = trail.pattern_m

	var reach_m: float = CHURN_RISE_M if _contact.slip > trail.churn else CHURN_FALL_M
	stamp.churn_to = move_toward(trail.churn, _contact.slip, moved / reach_m)
	trail.churn = stamp.churn_to

	layers.press(trail.ground, stamp)

	trail.point = at
	trail.depth = _contact.wheel.sink_m
	trail.pattern_m += moved
	trail.since_s = 0.0


func _stamp_still(trail: Trail) -> void:
	var wheel: Wheel = _contact.wheel
	if _contact.speed_mps < STILL_MPS:
		trail.churn = move_toward(trail.churn, _contact.slip, trail.since_s * 3.0)

	var stamp: RutStamp = _new_stamp(trail)

	_shape_footprint(stamp, trail, wheel.contact_point, wheel.sink_m)
	layers.press(trail.ground, stamp)

	trail.depth = wheel.sink_m
	trail.since_s = 0.0

	if _contact.spin_mps > HEAP_FROM_MPS and _contact.speed_mps < HEAP_BELOW_MPS:
		_heap(trail)


func _heap(trail: Trail) -> void:
	var wheel: Wheel = _contact.wheel
	var thrown: Vector3 = -_contact.forward * _facing()
	var back: float = trail.footprint_m * 0.5 + HEAP_BACK_M + HEAP_RADIUS_M * 0.5
	var at: Vector3 = wheel.contact_point + thrown * back

	var stamp := RutStamp.new()
	stamp.style = trail.style
	stamp.from = Vector2(at.x, at.z)
	stamp.mound_m = minf(wheel.sink_m * HEAP_SHARE, MAX_HEAP_M)
	stamp.mound_radius_m = HEAP_RADIUS_M

	layers.press(trail.ground, stamp)


func _shape_footprint(stamp: RutStamp, trail: Trail, at: Vector3, depth: float) -> void:
	var along := Vector2(trail.heading.x, trail.heading.z).normalized()

	stamp.along = along
	stamp.length = STILL_LENGTH_M
	stamp.from = Vector2(at.x, at.z) - along * (STILL_LENGTH_M * 0.5)
	stamp.cap_m = trail.footprint_m * 0.5

	var past: float = Vector2(at.x - trail.point.x, at.z - trail.point.z).dot(along)

	stamp.depth_from = depth
	stamp.depth_to = depth
	stamp.pattern_m = trail.pattern_m + past - STILL_LENGTH_M * 0.5


func _close(trail: Trail) -> void:
	if trail.ground == null:
		return

	var stamp := RutStamp.new()
	stamp.style = trail.style
	stamp.half_m = trail.half_m
	stamp.churn_from = trail.churn
	stamp.churn_to = trail.churn

	_shape_footprint(stamp, trail, trail.point, trail.depth)
	layers.press(trail.ground, stamp)

	trail.ground = null
