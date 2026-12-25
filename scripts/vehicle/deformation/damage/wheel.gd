class_name WheelDamage
extends RefCounted

signal loaded(state: WheelState, spot: Vector3, push: Vector3)

const REACH_M: float = 1.0

const LOAD_SHARE: float = 0.5

const CRASH_S: float = 0.08
const PEAK_FACTOR: float = 1.8

const LOAD_JITTER: float = 0.15
const STRENGTH_SPREAD: float = 0.25

const STRIKE_FLOOR_N: float = 8000.0
const STRIKE_SMOOTHING_S: float = 0.02

const INNER_MOUNT_M: float = 0.25

const SWING_YIELD_N: float = 18000.0
const LEAN_YIELD_N: float = 20000.0
const SIDEWAYS_YIELD_N: float = 24000.0

const STIFFNESS_N_M: float = 180000.0

const MAX_SWING_RAD: float = 0.35
const MAX_LEAN_RAD: float = 0.35

const MAX_SIDEWAYS_M: float = 0.1
const MAX_SETBACK_M: float = 0.05

const STRUT_YIELD_N: float = 45000.0
const STRUT_STIFFNESS_N_M: float = 400000.0
const MAX_SAG_M: float = 0.08

const RIM_YIELD_N: float = 28000.0
const RIM_STIFFNESS_N_RAD: float = 900000.0

const MAX_TILT_RAD: float = 0.07

const RADIAL_PER_TILT_M: float = 0.12

const LEAK_N: float = 40000.0
const BURST_N: float = 70000.0

const LEAK_MIN_PER_S: float = 0.03
const LEAK_MAX_PER_S: float = 0.12

const BURST_PER_S: float = 6.0

const CARVE_EVERY_S: float = 0.25
const CARVE_MOVED_M: float = 0.004

const CARVE_TURNED_COS: float = 0.99998
const CARVE_NEAR_M: float = 0.3

const TEAR_RATIO: float = 2.2
const TEAR_WEAKENING: float = 1.0
const TEAR_MIN_SPEED_MPS: float = 27.8

const LAND_STIFFNESS_N_M: float = 150000.0

const LAND_SAFE_MPS: float = 7.0
const LAND_HOLD_S: float = 1.0
const FLOOR_PUSH_Y: float = 0.75

const WELL_GIVE_PER_MPS: float = 0.006
const WELL_GIVE_MAX_M: float = 0.02

const HUB_WORDS: Array[String] = ["ROTOR", "DISC", "HUB", "CALIPER"]

const KEEP_SPEED_SHARE: float = 0.8

const OUT_MPS: float = 2.0
const UP_MPS: float = 1.5
const KICK_SPREAD_MPS: float = 1.0

const WOBBLE_RAD_S: float = 3.0

const HISTORY_TICKS: int = 12

const SLOWED_RATIO: float = 1.2
const SLOWED_SLACK_MPS: float = 1.0

const CRUMPLE_NO_CARVE_M: float = 0.03


class WheelState extends RefCounted:
	var wheel: Wheel

	var side: float = 1.0
	var rest_position: Vector3

	var inner_x: float = 0.0
	var lever_m: float = 0.5

	var strength: float = 1.0
	var tire_strength: float = 1.0

	var swing_rad: float = 0.0
	var lean_rad: float = 0.0
	var sideways_m: float = 0.0

	var sag_m: float = 0.0
	var setback_m: float = 0.0
	var crumple: Vector3 = Vector3.ZERO

	var tilt_rad: float = 0.0
	var tilt_phase: float = 0.0

	var air: float = 1.0
	var leak_per_s: float = 0.0
	var burst: bool = false

	var worst_n: float = 0.0

	var strike_n: Vector3 = Vector3.ZERO
	var strike_spot: Vector3 = Vector3.ZERO

	var carve_due: bool = false
	var carve_clock: float = 0.0

	var carved_center: Vector3 = Vector3.INF
	var carved_axis: Vector3 = Vector3.ZERO

	var pull: float = 0.0
	var bottom_mps: float = 0.0

	var well_give_m: float = 0.0
	var well_due: bool = false
	var landed_clock: float = -INF

	var torn: bool = false
	var lost: LostWheel = null

	var hidden: Array[Node3D] = []


var states: Array[WheelState] = []

var _car: RigidBody3D
var _deformer: CarDeformer
var _random := RandomNumberGenerator.new()

var _suspension_strength: float = 1.0

var _clock: float = 0.0

var _history: PackedVector3Array = PackedVector3Array()
var _head: int = 0


func _init(car: RigidBody3D, wheels: Array[Wheel], deformer: CarDeformer) -> void:
	_car = car
	_deformer = deformer

	var body := _car.get_node_or_null(^"Body") as CarBody
	if body != null and body.definition != null:
		_suspension_strength = body.definition.suspension_strength

	_random.randomize()
	_history.resize(HISTORY_TICKS)

	for wheel in wheels:
		var hub: Vector3 = _car.to_local(wheel.hub_world_position())
		if absf(hub.x) < Wheel.CENTER_WHEEL_M:
			continue

		var state := WheelState.new()
		state.wheel = wheel

		state.side = signf(hub.x)
		state.rest_position = wheel.position

		state.inner_x = state.side * INNER_MOUNT_M
		state.lever_m = clampf(absf(hub.x) - INNER_MOUNT_M, 0.3, 0.9)

		state.strength = _roll_strength()
		state.tire_strength = _roll_strength()

		states.append(state)

	if _deformer != null:
		for state in states:
			_deformer.add_wheel(state.wheel)

		_deformer.dented.connect(_on_dented)


func use_definition(definition: CarDefinition) -> void:
	_suspension_strength = definition.suspension_strength


func remember(velocity: Vector3) -> void:
	_history.fill(velocity)


func needs_watching() -> bool:
	for state in states:
		if state.torn or (state.air < 1.0 and state.air > 0.0) or state.leak_per_s > 0.0:
			return true

	return false


func on_crash(points: PackedVector3Array, push: Vector3, delta_v: float) -> void:
	if push.normalized().y > FLOOR_PUSH_Y:
		return

	delta_v = minf(delta_v, _slowed_by().length() * SLOWED_RATIO + SLOWED_SLACK_MPS)

	var peak_force: float = _car.mass * delta_v / CRASH_S * PEAK_FACTOR
	for state in states:
		if state.torn:
			continue

		var hub: Vector3 = _car.to_local(state.wheel.hub_world_position())

		var nearest: float = INF
		var spot: Vector3 = hub

		for point in points:
			var distance: float = _distance_to_tire(state.wheel, hub, point)
			if distance < nearest:
				nearest = distance
				spot = point

		if nearest >= REACH_M:
			continue

		var closeness: float = 1.0 - nearest / REACH_M
		var force: float = peak_force * LOAD_SHARE * closeness * closeness
		force *= _random.randf_range(1.0 - LOAD_JITTER, 1.0 + LOAD_JITTER)

		_load(state, _nearest_on_tire(state.wheel, hub, spot), push, force)


func step(delta: float) -> void:
	_history[_head] = _car.linear_velocity
	_head = (_head + 1) % HISTORY_TICKS

	_clock += delta

	for state in states:
		var landed: float = state.wheel.bottomed_mps
		state.wheel.bottomed_mps = 0.0

		if state.torn:
			continue

		state.bottom_mps = maxf(state.bottom_mps, landed)
		if landed > LAND_SAFE_MPS:
			state.landed_clock = _clock
			_land(state, landed)

		_strike(state, delta)

		if (
			_clock - state.carve_clock >= CARVE_EVERY_S
			and (state.carve_due or state.well_due or _is_bent(state))
		):
			_carve(state)

		var rate: float = BURST_PER_S if state.burst else state.leak_per_s
		if rate > 0.0 and state.air > 0.0:
			state.air *= exp(-rate * delta)

			if state.air < 0.001:
				state.air = 0.0

		state.wheel.inflation.air_left = state.air


func _strike(state: WheelState, delta: float) -> void:
	var wheel: Wheel = state.wheel
	var impulse: Vector3 = wheel.obstacle_impulse_n_s

	if impulse.is_zero_approx() and state.strike_n.length_squared() < 1.0:
		return

	var up: Vector3 = wheel.global_transform.basis.orthonormalized().y
	impulse -= up * impulse.dot(up)

	var push: Vector3 = _car.global_basis.orthonormalized().inverse() * impulse / delta
	state.strike_n = state.strike_n.lerp(push, 1.0 - exp(-delta / STRIKE_SMOOTHING_S))

	var force: float = state.strike_n.length()
	if force < STRIKE_FLOOR_N:
		return

	var deepest: float = INF
	for i in range(wheel.collider.count):
		if wheel.collider.gaps[i] < deepest:
			deepest = wheel.collider.gaps[i]
			state.strike_spot = _car.to_local(wheel.collider.points[i])

	if deepest == INF and state.strike_spot == Vector3.ZERO:
		state.strike_spot = _car.to_local(wheel.hub_world_position())

	_load(state, state.strike_spot, state.strike_n / force, force)


func _is_bent(state: WheelState) -> bool:
	return (
		absf(state.swing_rad) > 0.002 or absf(state.lean_rad) > 0.002
		or absf(state.sideways_m) > 0.002 or state.sag_m > 0.002 or state.tilt_rad > 0.0
	)


func _is_twisted(state: WheelState) -> bool:
	return (
		absf(state.swing_rad) > 0.002 or absf(state.lean_rad) > 0.002
		or absf(state.sideways_m) > 0.002
	)


func _on_dented(box: AABB) -> void:
	for state in states:
		_follow_body(state)

		var hub: Vector3 = _car.to_local(state.wheel.hub_world_position())
		var reach: float = state.wheel.suspension_config.wheel_radius + CARVE_NEAR_M

		if box.grow(CARVE_NEAR_M).intersects(
			AABB(hub - Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
		):
			state.carve_due = true


func _carve(state: WheelState) -> void:
	if _deformer.wheel_moved(state.wheel).length() > CRUMPLE_NO_CARVE_M:
		state.carve_due = false
		state.well_due = false

		return

	var wheel: Wheel = state.wheel
	var config: SuspensionConfig = wheel.suspension_config

	var hub: Vector3 = _car.to_local(wheel.hub_world_position())
	var axis: Vector3 = (_car.global_basis.orthonormalized().inverse() * wheel.hub_basis()) \
			.x \
			.normalized()

	var still: bool = (
		hub.distance_to(state.carved_center) < CARVE_MOVED_M
		and absf(axis.dot(state.carved_axis)) > CARVE_TURNED_COS
	)

	if still and not state.carve_due and not state.well_due:
		return

	var landing: bool = _clock - state.landed_clock < LAND_HOLD_S
	var push: float = CarDeformer.CARVE_MAX_M
	if (landing or not state.carve_due) and not _is_twisted(state):
		push = state.well_give_m

	if push <= 0.0:
		state.carve_due = false
		return

	var radius: float = config.wheel_radius + wheel.damage_radial_m
	var half: float = config.width_m() * 0.5 + config.wheel_radius * sin(state.tilt_rad)

	if _deformer.carve(hub, axis, radius, half, push):
		state.carved_center = hub
		state.carved_axis = axis

		state.carve_due = false
		state.well_due = false
		state.carve_clock = _clock


func burst(state: WheelState) -> void:
	state.burst = true


func tear_off(state: WheelState) -> void:
	if state.torn:
		return

	var wheel: Wheel = state.wheel
	var carrier: MeshInstance3D = wheel.visual_mesh
	var world: Node = _car.get_parent()

	if carrier == null or world == null:
		return

	var velocity: Vector3 = RoadCar.velocity_at(_car, wheel.hub_world_position())
	velocity += _slowed_by() * KEEP_SPEED_SHARE

	var outward: Vector3 = _car.global_basis.orthonormalized() * Vector3(state.side, 0.0, 0.0)
	velocity += outward * OUT_MPS + Vector3.UP * UP_MPS
	velocity += Vector3(
		_random.randf_range(-1.0, 1.0),
		_random.randf_range(0.0, 1.0),
		_random.randf_range(-1.0, 1.0),
	) * KICK_SPREAD_MPS

	var spin: Vector3 = wheel.spin_axis(_car) * wheel.angular_velocity_rad_s
	spin += _car.angular_velocity
	spin += Vector3(
		_random.randf_range(-1.0, 1.0),
		_random.randf_range(-1.0, 1.0),
		_random.randf_range(-1.0, 1.0),
	) * WOBBLE_RAD_S

	var lost := LostWheel.new()
	world.add_child(lost)

	lost.setup(_car, carrier, wheel.suspension_config, HUB_WORDS, velocity, spin, state.air)

	state.lost = lost
	state.torn = true

	state.hidden.clear()
	for child in carrier.get_children():
		var part := child as Node3D
		if part == null or _stays_on_hub(part):
			continue

		part.visible = false
		state.hidden.append(part)

	carrier.layers = 0

	wheel.detach()

	state.tilt_rad = 0.0
	state.leak_per_s = 0.0
	state.burst = false

	_apply(state)
	wheel.inflation.air_left = 1.0


func _stays_on_hub(part: Node3D) -> bool:
	for word in HUB_WORDS:
		if String(part.name).contains(word):
			return true

	return false


func _put_wheel_back(state: WheelState) -> void:
	if not state.torn:
		return

	state.torn = false

	if is_instance_valid(state.lost):
		state.lost.queue_free()

	state.lost = null

	for part in state.hidden:
		if is_instance_valid(part):
			part.visible = true

	state.hidden.clear()

	if state.wheel.visual_mesh != null:
		state.wheel.visual_mesh.layers = 1

	state.wheel.reattach()


func repair() -> void:
	for state in states:
		_repair_state(state)


func repair_wheel(wheel: Wheel) -> void:
	for state in states:
		if state.wheel == wheel:
			_repair_state(state)


func _repair_state(state: WheelState) -> void:
	_put_wheel_back(state)

	state.swing_rad = 0.0
	state.lean_rad = 0.0
	state.sideways_m = 0.0

	state.sag_m = 0.0
	state.setback_m = 0.0
	state.crumple = Vector3.ZERO

	state.tilt_rad = 0.0

	state.air = 1.0
	state.leak_per_s = 0.0
	state.burst = false

	state.worst_n = 0.0
	state.pull = 0.0
	state.bottom_mps = 0.0

	state.well_give_m = 0.0
	state.well_due = false
	state.landed_clock = -INF

	state.strike_n = Vector3.ZERO
	state.strike_spot = Vector3.ZERO

	state.carve_due = false
	state.carved_center = Vector3.INF

	state.strength = _roll_strength()
	state.tire_strength = _roll_strength()

	_apply(state)
	state.wheel.inflation.air_left = 1.0


func _land(state: WheelState, speed_mps: float) -> void:
	var wheel: Wheel = state.wheel

	var share: float = _car.mass * wheel.mass_fraction
	var force: float = sqrt(
		LAND_STIFFNESS_N_M * share * (speed_mps * speed_mps - LAND_SAFE_MPS * LAND_SAFE_MPS)
	)

	var hub: Vector3 = _car.to_local(wheel.hub_world_position())
	var spot := Vector3(state.inner_x, hub.y - wheel.suspension_config.wheel_radius, hub.z)

	_load(state, spot, Vector3.UP, force, false)

	var give: float = minf((speed_mps - LAND_SAFE_MPS) * WELL_GIVE_PER_MPS, WELL_GIVE_MAX_M)
	if give > state.well_give_m and GameSettings.body_damage():
		state.well_give_m = give
		state.well_due = true


func _load(
	state: WheelState,
	spot: Vector3,
	direction: Vector3,
	force_n: float,
	can_tear: bool = true,
) -> void:
	if not GameSettings.part_damage():
		return

	force_n /= _suspension_strength
	state.worst_n = maxf(state.worst_n, force_n)

	var hub: Vector3 = _car.to_local(state.wheel.hub_world_position())
	var inner := Vector3(state.inner_x, hub.y, hub.z)

	var push: Vector3 = direction * force_n
	loaded.emit(state, spot, push)

	var torque: Vector3 = (spot - inner).cross(push)

	var lever: float = state.lever_m
	var strength: float = state.strength

	var pull: float = maxf(
		maxf(
			absf(torque.y) / lever / (SWING_YIELD_N * strength),
			absf(torque.z) / lever / (LEAN_YIELD_N * strength),
		),
		maxf(absf(push.x) / (SIDEWAYS_YIELD_N * strength), force_n / (STRUT_YIELD_N * strength)),
	)

	var worn: float = maxf(
		maxf(absf(state.swing_rad) / MAX_SWING_RAD, absf(state.lean_rad) / MAX_LEAN_RAD),
		maxf(absf(state.sideways_m) / MAX_SIDEWAYS_M, state.sag_m / MAX_SAG_M),
	)

	if can_tear:
		state.pull = maxf(state.pull, pull)

		var impact_mps: float = _history[_head].length()
		if impact_mps >= TEAR_MIN_SPEED_MPS and pull > TEAR_RATIO - TEAR_WEAKENING * worn:
			tear_off(state)
			return

	state.swing_rad = _bent_by(
		torque.y / lever,
		SWING_YIELD_N * strength,
		state.swing_rad,
		STIFFNESS_N_M * lever,
		MAX_SWING_RAD,
	)

	state.lean_rad = _bent_by(
		torque.z / lever,
		LEAN_YIELD_N * strength,
		state.lean_rad,
		STIFFNESS_N_M * lever,
		MAX_LEAN_RAD,
	)

	state.sideways_m = _bent_by(
		push.x,
		SIDEWAYS_YIELD_N * strength,
		state.sideways_m,
		STIFFNESS_N_M,
		MAX_SIDEWAYS_M,
	)

	state.sag_m = _bent_by(
		force_n,
		STRUT_YIELD_N * strength,
		state.sag_m,
		STRUT_STIFFNESS_N_M,
		MAX_SAG_M,
	)

	var tilt: float = clampf(
		(force_n - RIM_YIELD_N * strength) / RIM_STIFFNESS_N_RAD,
		0.0,
		MAX_TILT_RAD,
	)

	if tilt > state.tilt_rad:
		state.tilt_rad = tilt
		state.tilt_phase = _random.randf_range(0.0, TAU)

	var tire_strength: float = state.tire_strength

	if force_n > BURST_N * tire_strength:
		state.burst = true
	elif force_n > LEAK_N * tire_strength:
		var share: float = (force_n - LEAK_N * tire_strength) / ((BURST_N - LEAK_N) * tire_strength)
		state.leak_per_s = maxf(state.leak_per_s, lerpf(LEAK_MIN_PER_S, LEAK_MAX_PER_S, share))

	_apply(state)


func _bent_by(
	wheel_load: float,
	yield_n: float,
	bent: float,
	stiffness: float,
	limit: float,
) -> float:
	var over: float = absf(wheel_load) - yield_n
	if over <= 0.0:
		return bent

	var target: float = signf(wheel_load) * over / stiffness
	var further: float = target

	if signf(bent) == signf(target):
		further = target - bent if absf(target) > absf(bent) else 0.0

	return clampf(bent + further, -limit, limit)


func _apply(state: WheelState) -> void:
	var wheel: Wheel = state.wheel

	wheel.damage_toe_rad = state.side * state.swing_rad
	wheel.damage_camber_rad = -state.side * state.lean_rad

	wheel.damage_tilt_rad = state.tilt_rad
	wheel.damage_tilt_phase = state.tilt_phase
	wheel.damage_radial_m = state.tilt_rad * RADIAL_PER_TILT_M

	var lever_x: float = state.side * state.lever_m
	state.setback_m = clampf(-state.swing_rad * lever_x, -MAX_SETBACK_M, MAX_SETBACK_M)

	var shift := Vector3(state.sideways_m, state.sag_m, state.setback_m) + state.crumple

	var parent: Node3D = wheel.get_parent_node_3d()
	if parent != null:
		shift = parent.global_basis.orthonormalized().inverse() * (
			_car.global_basis.orthonormalized() * shift
		)

	wheel.position = state.rest_position + shift


func _follow_body(state: WheelState) -> void:
	if state.torn:
		return

	var crumple: Vector3 = _deformer.wheel_moved(state.wheel)
	if crumple.is_equal_approx(state.crumple):
		return

	state.crumple = crumple
	_apply(state)


func _nearest_on_tire(wheel: Wheel, hub: Vector3, point: Vector3) -> Vector3:
	var config: SuspensionConfig = wheel.suspension_config

	var around := Vector2(point.y - hub.y, point.z - hub.z)
	if around.length() > config.wheel_radius:
		around = around.normalized() * config.wheel_radius

	var half: float = config.width_m() * 0.5
	return Vector3(hub.x + clampf(point.x - hub.x, -half, half), hub.y + around.x, hub.z + around.y)


func _distance_to_tire(wheel: Wheel, hub: Vector3, point: Vector3) -> float:
	var config: SuspensionConfig = wheel.suspension_config
	var around: float = Vector2(point.y - hub.y, point.z - hub.z).length() - config.wheel_radius
	var across: float = absf(point.x - hub.x) - config.width_m() * 0.5

	return Vector2(maxf(around, 0.0), maxf(across, 0.0)).length()


func _slowed_by() -> Vector3:
	return _history[_head] - _car.linear_velocity


func _roll_strength() -> float:
	return _random.randf_range(1.0 - STRENGTH_SPREAD, 1.0 + STRENGTH_SPREAD)
