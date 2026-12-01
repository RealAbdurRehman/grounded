class_name TerrainSpray
extends Node3D

const LOAD_REFERENCE_N: float = 3500.0
const MAX_LOAD: float = 2.0

const ROLL_FROM_MPS: float = 2.0
const ROLL_FULL_MPS: float = 22.0

const SLIP_FROM_MPS: float = 0.7
const SLIP_FULL_MPS: float = 8.0

const MAX_SLIDING: float = 1.5

const PULL_FROM: float = 0.15
const PULL_FULL: float = 0.7

const PULL_FULL_RIM_MPS: float = 4.0
const PULL_STIR: float = 0.7

const TRAIL_PUFFS_PER_S: float = 14.0
const TRAIL_SPACING_M: float = 0.75
const MAX_TRAIL_PUFFS_PER_S: float = 30.0

const SWIRL_PUFFS_PER_S: float = 16.0

const FAINTEST_DUST: float = 0.05

const DUST_CARRY: float = 0.2
const DUST_FLING: float = 0.22

const MAX_DUST_FLING_MPS: float = 4.0

const DUST_SPREAD_MPS: float = 0.45
const DUST_SIDE_MPS: float = 0.7

const WAKE_SIZE_M_PER_MPS: float = 0.005
const MAX_WAKE_MPS: float = 30.0

const DEBRIS_PER_S: float = 85.0
const MAX_DEBRIS_PER_S: float = 170.0

const PIECE_SIZE_SCALE: float = 1.0

const MAX_LAYERS: int = 4

const THROW_FROM_RAD: float = 0.1
const THROW_TO_RAD: float = 1.35
const FRONT_THROW_TO_RAD: float = 0.7

const LEAST_CARRY: float = 0.3
const MOST_CARRY: float = 0.8

const MAX_THROW_MPS: float = 14.0
const CLUMP_SPREAD_MPS: float = 0.45
const LEAST_RISE_CAP_MPS: float = 0.9
const MOST_RISE_CAP_MPS: float = 3.0

const SPAWN_SETTLE_S: float = 1.5

const LANDING_MPS: float = 2.5
const FREE_LANDING_MPS: float = 1.5
const PUFFS_PER_LANDING_MPS: float = 4.0
const MAX_LANDING_PUFFS: int = 14

const CROWD_FROM: int = 2
const CROWD_THINNING: float = 0.125
const LEAST_SHARE: float = 0.75

const WIND_SHARE: float = 0.7


class Contact extends RefCounted:
	var wheel: Wheel
	var style: SprayStyle

	var forward: Vector3
	var outboard: Vector3
	var normal: Vector3
	var travel: Vector3

	var moving: Vector3
	var slip: Vector3
	var wind: Vector3

	var rim_mps: float = 0.0
	var speed_mps: float = 0.0

	var is_rear: bool = false


var dust: DustClouds
var debris: TireDebris

var _vehicle: RoadCar
var _shared: bool = false
var _contact: Contact = Contact.new()

var _owed_trail: PackedFloat32Array = PackedFloat32Array()
var _owed_swirl: PackedFloat32Array = PackedFloat32Array()
var _owed_debris: PackedFloat32Array = PackedFloat32Array()

var _falling_mps: PackedFloat32Array = PackedFloat32Array()

var _stirring: int = 0
var _share: float = 1.0

var _age_s: float = 0.0


func _init(
	vehicle: RoadCar,
	shared_dust: DustClouds = null,
	shared_debris: TireDebris = null,
) -> void:
	_vehicle = vehicle
	name = "TerrainSpray"

	_shared = shared_dust != null
	dust = shared_dust if _shared else DustClouds.new(vehicle)
	debris = shared_debris if _shared else TireDebris.new()

	if not _shared:
		add_child(debris)
		add_child(dust)

	_owed_trail.resize(vehicle.wheels.size())
	_owed_swirl.resize(vehicle.wheels.size())
	_owed_debris.resize(vehicle.wheels.size() * MAX_LAYERS)
	_falling_mps.resize(vehicle.wheels.size())


func _process(_delta: float) -> void:
	debris.hide_inside(dust.obstacles)


func step(delta: float) -> void:
	_age_s += delta

	if not _shared:
		dust.advance(delta)
		debris.advance(delta)

	_share = clampf(1.0 - CROWD_THINNING * float(_stirring - CROWD_FROM), LEAST_SHARE, 1.0)
	_stirring = 0

	for i in range(_vehicle.wheels.size()):
		_follow(i, delta)

	if not _shared:
		dust.settle(delta)
		debris.settle(delta)


func _follow(index: int, delta: float) -> void:
	var wheel: Wheel = _vehicle.wheels[index]

	if not wheel.is_grounded:
		_falling_mps[index] = maxf(-_velocity_at(wheel.global_position).y, 0.0)

		return

	var landing_mps: float = _falling_mps[index]
	_falling_mps[index] = 0.0

	var style: SprayStyle = wheel.surface.spray
	if style == null or wheel.detached or not _read_contact(wheel, style):
		return

	if landing_mps > LANDING_MPS and _age_s > SPAWN_SETTLE_S:
		_burst(landing_mps)

	var weight: float = clampf(wheel.normal_load_n / LOAD_REFERENCE_N, 0.0, MAX_LOAD)
	var rolling: float = smoothstep(ROLL_FROM_MPS, ROLL_FULL_MPS, _contact.speed_mps)
	var sliding: float = clampf(
		(_contact.slip.length() - SLIP_FROM_MPS) / (SLIP_FULL_MPS - SLIP_FROM_MPS),
		0.0,
		MAX_SLIDING,
	)

	sliding += _pull(wheel)

	var stirred: float = sqrt(weight) * (rolling * style.dust_from_rolling + sliding)
	if style.dust > 0.0 and stirred > FAINTEST_DUST:
		_stirring += 1

		_raise_dust(index, minf(stirred, 1.0), minf(sliding, 1.0), delta)

	for k in range(mini(style.layers.size(), MAX_LAYERS)):
		var layer: SprayStyle.Layer = style.layers[k]
		var dug: float = weight * (rolling * layer.from_rolling + sliding)
		var slot: int = index * MAX_LAYERS + k

		_owed_debris[slot] += minf(DEBRIS_PER_S * layer.amount * dug, MAX_DEBRIS_PER_S) * delta

		while _owed_debris[slot] >= 1.0:
			_owed_debris[slot] -= 1.0
			_throw(layer, randf() * delta)


func _pull(wheel: Wheel) -> float:
	var traction: float = absf(wheel.longitudinal_force_n) / maxf(wheel.normal_load_n, 1.0)
	var turning: float = clampf(absf(_contact.rim_mps) / PULL_FULL_RIM_MPS, 0.0, 1.0)

	return smoothstep(PULL_FROM, PULL_FULL, traction) * turning * PULL_STIR


func _velocity_at(point: Vector3) -> Vector3:
	var com: Vector3 = _vehicle.to_global(_vehicle.center_of_mass)

	return _vehicle.linear_velocity + _vehicle.angular_velocity.cross(point - com)


func _read_contact(wheel: Wheel, style: SprayStyle) -> bool:
	var normal: Vector3 = wheel.contact_normal
	var rolling: Vector3 = wheel.spin_axis(_vehicle).cross(normal)
	if rolling.length_squared() < 0.25:
		return false

	_contact.wheel = wheel
	_contact.style = style

	_contact.normal = normal
	_contact.forward = rolling.normalized()

	var moving: Vector3 = _velocity_at(wheel.contact_point)
	_contact.moving = moving - normal * moving.dot(normal)
	_contact.speed_mps = _contact.moving.length()

	_contact.rim_mps = wheel.angular_velocity_rad_s * wheel.rolling_radius_m()
	_contact.slip = _contact.moving - _contact.forward * _contact.rim_mps

	_contact.travel = _contact.forward
	if _contact.speed_mps > 1.0:
		_contact.travel = _contact.moving / _contact.speed_mps

	var local: Vector3 = _vehicle.to_local(wheel.global_position)
	_contact.outboard = _vehicle.global_basis.x.normalized() * signf(local.x)
	_contact.is_rear = wheel.axle_index == _vehicle.axles.size() - 1

	_contact.wind = Atmosphere.wind_at(wheel.contact_point) * WIND_SHARE

	return true


func _raise_dust(index: int, strength: float, sliding: float, delta: float) -> void:
	var per_s: float = minf(
		TRAIL_PUFFS_PER_S + _contact.speed_mps / TRAIL_SPACING_M,
		MAX_TRAIL_PUFFS_PER_S,
	)
	_owed_trail[index] += per_s * lerpf(0.35, 1.0, strength) * _share * delta

	while _owed_trail[index] >= 1.0:
		_owed_trail[index] -= 1.0
		_trail_puff(strength, randf() * delta)

	_owed_swirl[index] += SWIRL_PUFFS_PER_S * sliding * _share * delta

	while _owed_swirl[index] >= 1.0:
		_owed_swirl[index] -= 1.0
		_swirl_puff(strength, randf() * delta)


func _trail_puff(strength: float, back_s: float) -> void:
	var wheel: Wheel = _contact.wheel
	var style: SprayStyle = _contact.style

	var width: float = wheel.suspension_config.width_m()
	var up: Vector3 = _contact.normal
	var side: float = randf_range(-0.2, 1.0)

	var wake_m: float = minf(_contact.speed_mps, MAX_WAKE_MPS) * WAKE_SIZE_M_PER_MPS
	var size_m: float = style.dust_size_m * randf_range(0.8, 1.2) * lerpf(0.7, 1.0, strength)
	size_m += wake_m

	var at: Vector3 = wheel.contact_point - _contact.travel * randf_range(0.1, 0.5)
	at += _contact.outboard * (side * width * 0.8) + up * (size_m * 0.5)

	var velocity: Vector3 = _contact.moving * DUST_CARRY
	velocity += (_contact.slip * DUST_FLING).limit_length(MAX_DUST_FLING_MPS)
	velocity += up * randf_range(0.1, 0.7) + _contact.outboard * (side * DUST_SIDE_MPS)
	velocity += Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * DUST_SPREAD_MPS

	_add_puff(
		at,
		velocity,
		size_m,
		style.dust_growth_m * randf_range(0.75, 1.25) * lerpf(0.55, 1.0, strength),
		style.dust_life_s * randf_range(0.75, 1.25) * lerpf(0.65, 1.0, strength),
		style.dust_opacity * lerpf(0.45, 1.0, strength) * randf_range(0.8, 1.15),
		back_s,
	)


func _swirl_puff(strength: float, back_s: float) -> void:
	var wheel: Wheel = _contact.wheel
	var style: SprayStyle = _contact.style

	var width: float = wheel.suspension_config.width_m()
	var radius: float = wheel.suspension_config.wheel_radius
	var up: Vector3 = _contact.normal

	var angle: float = randf_range(-0.3, 1.0)
	var behind: Vector3 = -_contact.forward * _facing()
	var from_hub: Vector3 = behind * sin(angle) - up * cos(angle)
	var along: Vector3 = behind * cos(angle) + up * sin(angle)

	var side: float = randf_range(0.55, 1.15)
	var throw_mps: float = minf(_contact.slip.length() * DUST_FLING, MAX_DUST_FLING_MPS)

	var at: Vector3 = wheel.hub_world_position() + from_hub * (radius * randf_range(0.75, 1.1))
	at += _contact.outboard * (side * width * 0.8)

	var velocity: Vector3 = _contact.moving * DUST_CARRY + along * (throw_mps * 0.35)
	velocity += _contact.outboard * (side * DUST_SIDE_MPS * 0.6)

	_add_puff(
		at,
		velocity,
		style.dust_size_m * randf_range(0.65, 0.95),
		style.dust_growth_m * randf_range(0.35, 0.65),
		style.dust_life_s * randf_range(0.35, 0.65),
		style.dust_opacity * lerpf(0.3, 0.6, strength),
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
	var style: SprayStyle = _contact.style

	dust.add(
		style,
		at - _contact.moving * back_s,
		velocity,
		_contact.wind,
		_contact.wheel.contact_point.y,
		size_m,
		growth_m,
		life_s,
		clampf(opacity * style.dust, 0.0, 1.0),
		back_s,
	)


func _throw(layer: SprayStyle.Layer, back_s: float) -> void:
	var wheel: Wheel = _contact.wheel
	var up: Vector3 = _contact.normal

	var radius: float = wheel.suspension_config.wheel_radius
	var width: float = wheel.suspension_config.width_m()

	var rim: float = _contact.rim_mps
	var ahead: Vector3 = _contact.forward * _facing()

	var furthest: float = THROW_TO_RAD if _contact.is_rear else FRONT_THROW_TO_RAD
	var angle: float = lerpf(THROW_FROM_RAD, furthest, randf() * randf())

	var at: Vector3 = wheel.contact_point - ahead * (sin(angle) * radius)
	at += up * ((1.0 - cos(angle)) * radius + 0.02)
	at += _contact.outboard * (randf_range(-0.35, 0.65) * width)

	var along_tread: Vector3 = up * sin(angle) - ahead * cos(angle)
	var velocity: Vector3 = _contact.moving
	velocity += along_tread * (absf(rim) * randf_range(LEAST_CARRY, MOST_CARRY))

	var sideways: Vector3 = _contact.slip - _contact.forward * _contact.slip.dot(_contact.forward)
	var shoved: float = sideways.length()
	velocity += sideways * randf_range(0.15, 0.7) + up * (shoved * randf_range(0.08, 0.45))

	velocity += up * randf_range(0.2, 1.1)
	velocity += Vector3(randf_range(-0.7, 0.7), 0.0, randf_range(-0.7, 0.7))
	velocity += _contact.outboard * randf_range(-0.2, 0.9 if _contact.is_rear else 1.8)

	var rise: float = velocity.dot(up)
	var highest: float = randf_range(LEAST_RISE_CAP_MPS, MOST_RISE_CAP_MPS)
	velocity -= up * maxf(rise - highest, 0.0)
	velocity = velocity.limit_length(MAX_THROW_MPS)

	var broken: int = 1 + int(randf() * randf() * float(layer.clump))

	for i in range(broken):
		var piece: float = randf()
		var size_m: float = layer.size_m * PIECE_SIZE_SCALE * (0.6 + 0.9 * piece * piece * piece)
		var spread := Vector3(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0),
		)

		if i > 0:
			size_m *= randf_range(0.35, 0.7)

		debris.add(
			layer,
			at - _contact.moving * back_s + spread * (size_m * 1.5 if i > 0 else 0.0),
			velocity * randf_range(0.9, 1.08) + spread * (CLUMP_SPREAD_MPS if i > 0 else 0.0),
			Plane(up, wheel.contact_point),
			size_m,
			layer.color.lerp(layer.other_color, randf()),
			back_s,
		)


func _facing() -> float:
	if absf(_contact.rim_mps) > 0.5:
		return signf(_contact.rim_mps)

	return signf(_contact.forward.dot(_contact.travel))


func _burst(impact_mps: float) -> void:
	var count: int = mini(
		int((impact_mps - FREE_LANDING_MPS) * PUFFS_PER_LANDING_MPS),
		MAX_LANDING_PUFFS,
	)
	var style: SprayStyle = _contact.style

	for i in range(count):
		var around: float = TAU * (float(i) + randf()) / float(count)
		var outward: Vector3 = Vector3(cos(around), 0.0, sin(around))

		if style.dust > 0.0:
			var size_m: float = style.dust_size_m * randf_range(0.7, 1.1)

			dust.add(
				style,
				_contact.wheel.contact_point + outward * 0.25 + _contact.normal * size_m * 0.4,
				_contact.moving * DUST_CARRY + outward * impact_mps * randf_range(0.35, 0.8),
				_contact.wind,
				_contact.wheel.contact_point.y,
				size_m,
				style.dust_growth_m * randf_range(0.7, 1.2),
				style.dust_life_s * randf_range(0.6, 1.0),
				style.dust_opacity * style.dust,
				0.0,
			)

		for layer in style.layers:
			debris.add(
				layer,
				_contact.wheel.contact_point + outward * 0.2 + _contact.normal * 0.05,
				_contact.moving * 0.6 + outward * impact_mps * randf_range(0.3, 0.9)
				+ _contact.normal * impact_mps * randf_range(0.2, 0.7),
				Plane(_contact.normal, _contact.wheel.contact_point),
				layer.size_m * PIECE_SIZE_SCALE * randf_range(0.7, 1.2),
				layer.color.lerp(layer.other_color, randf()),
				0.0,
			)
