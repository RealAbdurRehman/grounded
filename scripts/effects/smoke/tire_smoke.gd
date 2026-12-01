class_name TireSmoke
extends PuffCloud

const SHADER: Shader = preload("res://shaders/effects/smoke/tire_smoke.gdshader")

const MAX_PUFFS: int = 400

const MIN_RATE: float = 0.03

const CROWD_FROM: int = 2
const CROWD_THINNING: float = 0.125
const LEAST_SHARE: float = 0.75

const TRAIL_PUFFS_PER_S: float = 16.0
const TRAIL_SPACING_M: float = 0.7
const MAX_TRAIL_PUFFS_PER_S: float = 34.0

const BOIL_PUFFS_PER_S: float = 18.0
const FULL_BOIL_SLIP_MPS: float = 8.0

const WIND_SHARE: float = 0.5
const CARRY_SHARE: float = 0.2
const THROW_SHARE: float = 0.22

const MAX_THROW_MPS: float = 4.0
const SPREAD_MPS: float = 0.45
const SIDE_SPREAD_MPS: float = 0.7

const WAKE_SIZE_M_PER_MPS: float = 0.006
const MAX_WAKE_MPS: float = 30.0


class Contact extends RefCounted:
	var wheel: Wheel
	var rate: float = 0.0

	var forward: Vector3 = Vector3.FORWARD
	var outboard: Vector3 = Vector3.RIGHT

	var moving: Vector3 = Vector3.ZERO
	var wind: Vector3 = Vector3.ZERO

	var slip_mps: float = 0.0


var sources: Array[TireSmokeSource] = []
var buffer: TireSmoke

var _vehicle: RoadCar

var _contact: Contact = Contact.new()

var _owed_trail: PackedFloat32Array = PackedFloat32Array()
var _owed_boil: PackedFloat32Array = PackedFloat32Array()

var _smoking: int = 0
var _share: float = 1.0


func _init(vehicle: RoadCar, into: TireSmoke = null) -> void:
	super(vehicle, MAX_PUFFS, SHADER, &"smoke_time")

	_vehicle = vehicle
	buffer = into if into != null else self

	name = "TireSmoke"

	for i in range(vehicle.wheels.size()):
		sources.append(TireSmokeSource.new())

	_owed_trail.resize(vehicle.wheels.size())
	_owed_boil.resize(vehicle.wheels.size())


func step(delta: float) -> void:
	if buffer == self:
		open(delta)

	for i in range(sources.size()):
		var wheel: Wheel = _vehicle.wheels[i]
		var source: TireSmokeSource = sources[i]

		source.step(wheel, delta)

		if source.rate < MIN_RATE or not wheel.is_grounded or wheel.detached:
			_owed_trail[i] = 0.0
			_owed_boil[i] = 0.0
			continue

		buffer._smoking += 1

		_read_contact(wheel, source.rate)
		_emit(i, delta)

	if buffer == self:
		close(delta)


func open(delta: float) -> void:
	_clock_s += delta

	_share = clampf(1.0 - CROWD_THINNING * float(_smoking - CROWD_FROM), LEAST_SHARE, 1.0)
	_smoking = 0


func close(delta: float) -> void:
	if _tidy(delta):
		obstacles.update(delta, _bounds)
		flow.step(_clock_s, obstacles, multimesh)


func _read_contact(wheel: Wheel, rate: float) -> void:
	_contact.wheel = wheel
	_contact.rate = rate

	var axle: Vector3 = wheel.spin_axis(_vehicle).normalized()
	_contact.forward = axle.cross(wheel.contact_normal).normalized()

	var local_x: float = _vehicle.to_local(wheel.global_position).x
	_contact.outboard = _vehicle.global_basis.x.normalized() * signf(local_x)

	var com: Vector3 = _vehicle.to_global(_vehicle.center_of_mass)
	_contact.moving = (_vehicle.linear_velocity + _vehicle.angular_velocity.cross(
			wheel.contact_point - com
		))

	var surface_mps: float = wheel.angular_velocity_rad_s * wheel.suspension_config.wheel_radius
	_contact.slip_mps = surface_mps - _contact.moving.dot(_contact.forward)

	_contact.wind = Atmosphere.wind_at(wheel.contact_point) * WIND_SHARE


func _emit(index: int, delta: float) -> void:
	var rate: float = _contact.rate

	var trail_per_s: float = minf(
		TRAIL_PUFFS_PER_S + _contact.wheel.ground_speed_mps / TRAIL_SPACING_M,
		MAX_TRAIL_PUFFS_PER_S,
	)

	_owed_trail[index] += trail_per_s * lerpf(0.5, 1.0, rate) * buffer._share * delta

	while _owed_trail[index] >= 1.0:
		_owed_trail[index] -= 1.0
		_spawn_trail(randf() * delta)

	var spinning: float = minf(absf(_contact.slip_mps) / FULL_BOIL_SLIP_MPS, 1.0)
	_owed_boil[index] += BOIL_PUFFS_PER_S * rate * spinning * buffer._share * delta

	while _owed_boil[index] >= 1.0:
		_owed_boil[index] -= 1.0
		_spawn_boil(randf() * delta)


func _spawn_trail(back_s: float) -> void:
	var wheel: Wheel = _contact.wheel
	var rate: float = _contact.rate
	var outboard: Vector3 = _contact.outboard

	var width: float = wheel.suspension_config.width_m()
	var up: Vector3 = wheel.contact_normal

	var side: float = randf_range(-0.5, 1.0)
	var wake_m: float = minf(wheel.ground_speed_mps, MAX_WAKE_MPS) * WAKE_SIZE_M_PER_MPS
	var size_m: float = width * lerpf(0.55, 0.8, rate) + wake_m

	var at: Vector3 = wheel.contact_point + outboard * (side * width * 0.6) + up * (size_m * 0.5)
	var throw_mps: float = clampf(_contact.slip_mps * THROW_SHARE, -MAX_THROW_MPS, MAX_THROW_MPS)

	var velocity: Vector3 = _contact.moving * CARRY_SHARE - _contact.forward * throw_mps
	velocity += up * randf_range(0.1, 0.9) + outboard * (side * SIDE_SPREAD_MPS)
	velocity += Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * SPREAD_MPS

	_add_puff(
		at,
		velocity,
		size_m,
		lerpf(0.35, 0.95, rate) * randf_range(0.7, 1.3),
		lerpf(0.8, 2.2, rate) * randf_range(0.75, 1.25),
		lerpf(0.2, 1.0, rate) * randf_range(0.8, 1.0),
		back_s,
	)


func _spawn_boil(back_s: float) -> void:
	var wheel: Wheel = _contact.wheel
	var outboard: Vector3 = _contact.outboard

	var width: float = wheel.suspension_config.width_m()
	var radius: float = wheel.suspension_config.wheel_radius
	var up: Vector3 = wheel.contact_normal

	var angle: float = randf_range(-1.3, 2.1)
	var behind: Vector3 = -_contact.forward * signf(_contact.slip_mps)
	var from_hub: Vector3 = behind * sin(angle) - up * cos(angle)
	var along: Vector3 = behind * cos(angle) + up * sin(angle)

	var side: float = randf_range(0.55, 1.2) * (1.0 if randf() < 0.75 else -1.0)
	var throw_mps: float = minf(absf(_contact.slip_mps) * THROW_SHARE, MAX_THROW_MPS)
	var ahead: float = maxf(-sin(angle), 0.0)

	var at: Vector3 = wheel.hub_world_position() + from_hub * (radius * randf_range(0.65, 1.05))
	at += outboard * (side * width * 0.75)

	var velocity: Vector3 = _contact.moving * CARRY_SHARE + along * (throw_mps * 0.3)
	velocity += outboard * (side * SIDE_SPREAD_MPS * 0.5) - behind * (ahead * throw_mps * 0.35)

	_add_puff(
		at,
		velocity,
		width * randf_range(0.65, 0.95),
		randf_range(0.2, 0.45),
		randf_range(0.5, 1.1),
		lerpf(0.2, 0.65, _contact.rate),
		back_s,
	)


func _add_puff(
	at: Vector3,
	velocity: Vector3,
	size_m: float,
	growth_m: float,
	life_s: float,
	opacity: float,
	back_s: float,
) -> void:
	var born_s: float = buffer._clock_s - back_s
	var start: Vector3 = at - _contact.moving * back_s

	var data := Basis(
		velocity,
		Vector3(born_s, _contact.wheel.contact_point.y, life_s),
		Vector3(_contact.wind.x, _contact.wind.z, size_m),
	)

	var thicker: float = 1.0 - pow(1.0 - clampf(opacity, 0.0, 1.0), 1.0 / buffer._share)
	var custom := Color(thicker, growth_m, randf(), 0.0)

	buffer._put(
		Transform3D(data, start),
		custom,
		velocity,
		_contact.wind,
		born_s,
		life_s,
		_contact.wheel.contact_point.y,
		size_m,
	)


func _put(
	frame: Transform3D,
	custom: Color,
	velocity: Vector3,
	wind: Vector3,
	born_s: float,
	life_s: float,
	floor_y: float,
	size_m: float,
) -> void:
	var start: Vector3 = frame.origin

	_place(frame, custom)
	flow.add(_next, start, velocity, wind, born_s, life_s, floor_y, size_m, custom)
	_remember(start, born_s, life_s)
