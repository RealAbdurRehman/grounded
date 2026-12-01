class_name AICar
extends RoadCar

const PROBE_ABOVE_M: float = 0.25
const PROBE_BELOW_M: float = 0.05

const SLIP_FLOOR_MPS: float = 1.0
const CREEP_MPS: float = 2.5
const HOLD_SHARE: float = 0.5

const AIR_DENSITY: float = 1.225
const SHIFT_PAUSE_S: float = 0.5
const DOWNSHIFT_SHARE: float = 0.42
const LAUNCH_RPM: float = 2200.0

const CRASH_MPS: float = 1.6
const MOST_LOAD: float = 4.5
const PROBE_TRIES: int = 3
const WEAR_POWER_LOSS: float = 0.6

const LOCK_AT: float = 1.02
const SPIN_AT: float = 1.05
const ABS_SHARE: float = 0.96
const SPIN_GAIN_MPS: float = 14.0
const MOST_SPIN_MPS: float = 16.0
const LOCK_MPS2: float = 55.0
const SPIN_MPS2: float = 28.0
const ROLL_SLIP: float = 0.035
const SLIDE_FROM_MPS: float = 1.2
const SLIDE_GRIP: float = 0.9
const SIDE_LOSS: float = 0.65
const HANDBRAKE_N: float = 9000.0

const FLAT_DROP: float = 0.75
const BOTTOM_SHARE: float = 0.93

var model: AICarModel

var throttle: float = 0.0
var brake: float = 0.0
var handbrake: float = 0.0
var steer: float = 0.0
var reversing: bool = false
var abs_brakes: bool = true
var rear_grip: float = 1.0

var steer_angle: float = 0.0
var gear: int = 2
var speed_mps: float = 0.0

var on_rails: bool = false
var stopped_hard: bool = false
var bumped: float = 0.0

var wear: float = 0.0
var hull_node: CollisionShape3D
var dents: Node3D = null

var sliding_w: float = 0.0
var on_soft_ground: bool = false

var _ray: PhysicsRayQueryParameters3D
var _shift_wait: float = 0.0
var _last_velocity: Vector3 = Vector3.ZERO


func setup(car: AICarModel) -> void:
	model = car
	mass = car.mass
	inertia = car.inertia
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = car.centre

	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC

	var surface := PhysicsMaterial.new()
	surface.friction = 0.25
	surface.bounce = 0.0
	physics_material_override = surface

	hull_node = CollisionShape3D.new()
	hull_node.name = "Collision"
	hull_node.shape = car.hull
	add_child(hull_node)

	gear = car.first_gear
	_build_wheels()


func _build_wheels() -> void:
	var front: Array[Wheel] = []
	var rear: Array[Wheel] = []

	for i in range(model.corners.size()):
		var hub: AICarModel.Hub = model.corners[i]
		var wheel := AIWheel.new()
		wheel.setup(hub, i, hub.front)
		add_child(wheel)

		wheels.append(wheel)
		(front if hub.front else rear).append(wheel)

	for axle: Array[Wheel] in [front, rear]:
		axle.sort_custom(func(a: Wheel, b: Wheel) -> bool: return a.position.x < b.position.x)
		axles.append(axle)


func velocity_before() -> Vector3:
	return _last_velocity


func _ready() -> void:
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 1
	_ray.exclude = [get_rid()]


func place(frame: Transform3D, speed: float) -> void:
	global_transform = frame
	reset_physics_interpolation()

	var velocity: Vector3 = -frame.basis.z * speed
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	_last_velocity = velocity
	speed_mps = speed
	bumped = 0.0
	gear = model.first_gear
	handbrake = 0.0
	rear_grip = 1.0
	_rest_wheels(speed)


func set_rails(rails: bool) -> void:
	if rails == on_rails:
		return

	on_rails = rails
	freeze = rails

	if rails:
		_rest_wheels(speed_mps)
	else:
		var velocity: Vector3 = -global_basis.z * speed_mps
		linear_velocity = velocity
		angular_velocity = Vector3.ZERO
		_last_velocity = velocity


func glide(frame: Transform3D, speed: float, delta: float) -> void:
	global_transform = frame
	speed_mps = speed
	steer_angle = move_toward(steer_angle, steer, model.steer_rate_rad * delta)

	for i in range(wheels.size()):
		var wheel := wheels[i] as AIWheel
		wheel.steer_angle_rad = _wheel_angle(model.corners[i]) if wheel.can_steer else 0.0
		wheel.angular_velocity_rad_s = speed / wheel.suspension_config.wheel_radius
		wheel.roll(delta)


func _rest_wheels(speed: float) -> void:
	sliding_w = 0.0
	on_soft_ground = false

	for i in range(wheels.size()):
		var wheel := wheels[i] as AIWheel
		wheel.lift()
		wheel.spring_displacement = model.corners[i].static_travel
		wheel.angular_velocity_rad_s = speed / wheel.suspension_config.wheel_radius
		wheel.bottomed_mps = 0.0
		wheel.sink_m = 0.0
		wheel.sunk_m = 0.0


func drive(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var frame: Transform3D = global_transform
	var up: Vector3 = frame.basis.y
	var velocity: Vector3 = linear_velocity
	var turning: Vector3 = angular_velocity
	var middle: Vector3 = frame * model.centre

	speed_mps = velocity.dot(-frame.basis.z)

	var jolt: Vector3 = velocity - _last_velocity
	jolt.y = 0.0
	if jolt.length() > CRASH_MPS:
		bumped = maxf(bumped, jolt.length())
	_last_velocity = velocity

	steer_angle = move_toward(steer_angle, steer, model.steer_rate_rad * delta)

	var drive_nm: float = _drivetrain_torque(delta)
	var mass_share: float = mass / model.corners.size()

	sliding_w = 0.0
	on_soft_ground = false

	for i in range(wheels.size()):
		var wheel := wheels[i] as AIWheel
		var corner: AICarModel.Hub = model.corners[i]
		var suspension: SuspensionConfig = wheel.suspension_config

		if wheel.inflation.air_left < 1.0:
			wheel.inflation.update(wheel.tire_model, wheel.tire_model.inflation_temp_c, corner.static_load)

		var radius: float = suspension.wheel_radius
		radius -= wheel.inflation.flat * suspension.sidewall_m() * FLAT_DROP
		var loaded: float = radius - corner.static_load / wheel.tire_stiffness_n_m()

		var mount: Vector3 = frame * wheel.position
		var rest: float = suspension.suspension_rest_length
		var reach: float = rest + radius + PROBE_BELOW_M

		var hit: Dictionary = _ground_under(space, mount + up * PROBE_ABOVE_M, mount - up * reach)
		var pressed: float = 0.0

		if not hit.is_empty():
			var squeezed: float = wheel.spring_displacement / rest
			wheel.sunk_m = wheel.sink_m * (
				1.0 - smoothstep(Wheel.SINK_EASE_FROM, Wheel.SINK_EASE_TO, squeezed)
			)
			var distance: float = (mount - (hit["position"] as Vector3)).dot(up) + wheel.sunk_m
			pressed = rest - (distance - loaded)

		var driven: float = 0.0 if wheel.detached else drive_nm * corner.drive_share / radius

		if pressed <= 0.0:
			wheel.lift()
			wheel.spring_displacement = 0.0
			var free: float = speed_mps + signf(driven) * minf(absf(driven) / 1000.0, MOST_SPIN_MPS)
			wheel.angular_velocity_rad_s = move_toward(
				wheel.angular_velocity_rad_s,
				free / radius,
				SPIN_MPS2 / radius * delta,
			)
			wheel.roll(delta)

			continue

		pressed = minf(pressed, rest * 0.98)
		var closing: float = clampf((pressed - wheel.spring_displacement) / delta, -3.0, 3.0)
		if pressed > rest * BOTTOM_SHARE and closing > 0.0:
			wheel.bottomed_mps = maxf(wheel.bottomed_mps, -linear_velocity.dot(up))
		wheel.spring_displacement = pressed

		var partner: Wheel = wheels[corner.partner]
		var load_n: float = (
			suspension.wheel_rate() * pressed + suspension.bump_stop_force(pressed)
			+ suspension.damper_force(closing)
			+ (pressed - partner.spring_displacement) * corner.arb
		)
		load_n = clampf(load_n, 0.0, corner.static_load * MOST_LOAD)

		var point: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]

		wheel.is_grounded = true
		wheel.contact_point = point
		wheel.contact_normal = normal
		wheel.normal_load_n = load_n
		wheel.touch(hit["collider_id"])

		wheel.steer_angle_rad = _wheel_angle(corner) if corner.steers else 0.0

		var ahead: Vector3 = -frame.basis.z
		if wheel.is_bent():
			ahead = -(frame.basis * wheel.alignment()).z
		elif wheel.steer_angle_rad != 0.0:
			ahead = ahead.rotated(up, wheel.steer_angle_rad)
		ahead = (ahead - normal * ahead.dot(normal)).normalized()
		var right: Vector3 = ahead.cross(normal)

		var moving: Vector3 = velocity + turning.cross(point - middle)
		var along: float = moving.dot(ahead)
		var aside: float = moving.dot(right)

		var surface: SurfaceType = wheel.surface
		if surface.spray != null or surface.rut != null:
			on_soft_ground = true

		var tire: Tire = wheel.tire_model
		var grip: float = surface.grip * wheel.friction_coef * wheel.inflation.grip_factor
		var peak_long: float = tire.peak_longitudinal_force_n(load_n, grip)
		var peak_side: float = tire.peak_lateral_force_n(load_n, grip)

		var brake_n: float = brake * corner.brake_nm / radius
		var held: bool = handbrake > 0.0 and wheel.has_handbrake
		if held:
			brake_n += handbrake * HANDBRAKE_N
		elif abs_brakes:
			brake_n = minf(brake_n, peak_long * ABS_SHARE)
		if wheel.detached:
			brake_n = 0.0

		var rim: float = wheel.angular_velocity_rad_s * radius
		var target: float = along * (
			1.0 + clampf((driven - brake_n * signf(along)) / peak_long, -1.0, 1.0) * ROLL_SLIP
		)
		var rate: float = SPIN_MPS2

		if wheel.detached or (brake_n > peak_long * LOCK_AT and driven == 0.0) or held:
			target = 0.0
			rate = LOCK_MPS2
		elif absf(driven) > peak_long * SPIN_AT and brake_n < absf(driven):
			var excess: float = absf(driven) / peak_long - 1.0
			target = along + signf(driven) * minf(excess * SPIN_GAIN_MPS, MOST_SPIN_MPS)

		rim = move_toward(rim, target, rate * delta)
		wheel.angular_velocity_rad_s = rim / radius

		var slipping: float = rim - along

		var push_n: float = driven
		if brake_n > 0.0:
			push_n += clampf(-along * mass_share * HOLD_SHARE / delta, -brake_n, brake_n)

		if not corner.front:
			peak_side *= rear_grip

		if absf(slipping) > SLIDE_FROM_MPS:
			push_n = signf(slipping) * peak_long * SLIDE_GRIP
			peak_side *= 1.0 - SIDE_LOSS * smoothstep(SLIDE_FROM_MPS, 8.0, absf(slipping))

		var slip: float = atan2(-aside, maxf(absf(along), SLIP_FLOOR_MPS))
		var side_n: float = Tire._pacejka(slip, tire.lat_B, tire.lat_C, 1.0, tire.lat_E) * peak_side

		var crawl: float = absf(along)
		if crawl < CREEP_MPS:
			var hold: float = clampf(
				-aside * mass_share * HOLD_SHARE / delta,
				-peak_side,
				peak_side,
			)
			side_n = lerpf(hold, side_n, smoothstep(0.3, CREEP_MPS, crawl))

		var most: float = mass_share * absf(aside) / delta
		side_n = clampf(side_n, -most, most)

		push_n -= (
			model.rolling * surface.rolling_resistance_scale * load_n
			* clampf(along / 0.5, -1.0, 1.0)
		)

		var both: Vector2 = tire.project_to_friction_ellipse(
			Vector2(push_n, side_n),
			peak_long,
			peak_side,
		)

		apply_force(up * load_n + ahead * both.x + right * both.y, point - frame.origin)

		var heat: float = absf(both.x) * absf(slipping) + absf(both.y) * absf(aside)

		wheel.longitudinal_force_n = both.x
		wheel.lateral_force_n = both.y
		wheel.slip_ratio = slipping / maxf(absf(along), SLIP_FLOOR_MPS)
		wheel.slip_angle_rad = slip
		wheel.sliding_power_w = heat
		wheel.ground_speed_mps = Vector2(along, aside).length()
		wheel.roll(delta)

		sliding_w = maxf(sliding_w, heat)

	apply_central_force(
		-velocity * velocity.length() * 0.5 * AIR_DENSITY * model.drag * model.frontal_m2
	)


func _ground_under(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to

	var hit: Dictionary = space.intersect_ray(_ray)
	if hit.is_empty() or not hit["collider"] is RigidBody3D:
		return hit

	var skipped: Array[RID] = [get_rid()]

	for i in range(PROBE_TRIES):
		skipped.append(hit["rid"])
		_ray.exclude = skipped
		hit = space.intersect_ray(_ray)

		if hit.is_empty() or not hit["collider"] is RigidBody3D:
			break

	_ray.exclude = [get_rid()]

	return { } if not hit.is_empty() and hit["collider"] is RigidBody3D else hit


func full_force_n() -> float:
	var ratio: float = model.gears[gear] * model.final_drive
	var radius: float = model.corners[0].radius
	var rpm: float = maxf(absf(speed_mps / radius * ratio) * 60.0 / TAU, LAUNCH_RPM)

	return _engine_nm(rpm) * ratio * model.efficiency / radius


func full_brake_n() -> float:
	var total: float = 0.0
	for corner in model.corners:
		total += corner.brake_nm / corner.radius

	return total


func resistance_n() -> float:
	return (
		0.5 * AIR_DENSITY * model.drag * model.frontal_m2 * speed_mps * speed_mps
		+ model.rolling * mass * 9.81
	)


func wheel_frame(i: int, rolling: bool) -> Transform3D:
	var wheel := wheels[i] as AIWheel
	var hub: Vector3 = wheel.position + Vector3.DOWN * (
		wheel.suspension_config.suspension_rest_length - wheel.spring_displacement
	)

	var turned: Basis = (
		wheel.alignment() if wheel.is_bent() else Basis(Vector3.UP, wheel.steer_angle_rad)
	)
	var rolled: float = -wheel.spin_angle() if rolling else 0.0
	if model.corners[i].mount.x > 0.0:
		turned = turned * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -rolled)
	else:
		turned = turned * Basis(Vector3.RIGHT, rolled)

	return Transform3D(turned, hub)


func _wheel_angle(corner: AICarModel.Hub) -> float:
	if absf(steer_angle) < 0.001:
		return 0.0

	var radius: float = model.wheelbase_m / tan(steer_angle)
	var true_angle: float = atan(model.wheelbase_m / (radius + corner.mount.x))

	return lerpf(steer_angle, true_angle, model.ackermann)


func _drivetrain_torque(delta: float) -> float:
	var radius: float = model.corners[0].radius
	var ratio: float = model.gears[0 if reversing else gear] * model.final_drive
	var rpm: float = absf(speed_mps / radius * ratio) * 60.0 / TAU

	_shift_wait -= delta
	if not reversing and _shift_wait <= 0.0:
		if rpm > model.upshift_rpm and gear < model.gears.size() - 1:
			gear += 1
			_shift_wait = SHIFT_PAUSE_S
		elif rpm < model.upshift_rpm * DOWNSHIFT_SHARE and gear > model.first_gear:
			gear -= 1
			_shift_wait = SHIFT_PAUSE_S

	if throttle <= 0.0:
		return 0.0

	var turning: float = maxf(rpm, lerpf(model.engine.idle_rpm, LAUNCH_RPM, throttle))

	return _engine_nm(turning) * throttle * ratio * model.efficiency * (1.0 - WEAR_POWER_LOSS * wear)


func _engine_nm(rpm: float) -> float:
	var engine: EngineConfig = model.engine
	if rpm >= engine.rev_limiter_rpm:
		return 0.0

	var spread: float = engine.falloff * (rpm - engine.cam_peak_rpm)

	return engine.displacement + (engine.boost - engine.displacement) * exp(
		-spread * spread / maxf(engine.bandwidth * engine.bandwidth, 1.0)
	)
