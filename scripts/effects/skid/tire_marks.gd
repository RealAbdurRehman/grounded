class_name TireMarks
extends RefCounted

const SLIDE_START: float = 0.9
const SLIDE_FULL: float = 2.4

const CREEP_MPS: float = 0.3
const SLIDING_MPS: float = 1.5

const COLD_SHARE: float = 0.35
const SOFT_START_C: float = 60.0
const SOFT_FULL_C: float = 200.0

const FULL_DENSITY_J_M2: float = 11000.0
const MAX_DENSITY_J_M2: float = 36000.0

const START_DARK: float = 0.04
const END_DARK: float = 0.02
const FADE_IN_SHARE: float = 0.4

const TREAD_SHARE: float = 0.88
const MIN_PATCH_M: float = 0.14
const MAX_PATCH_M: float = 0.35

const TRAIL_OFF_M: float = 0.22

const STEER_OVER_M: float = 0.3
const MOVING_MPS: float = 0.25

const MIN_PIECE_M: float = 0.12
const MAX_PIECE_M: float = 0.6

const TURN_RAD: float = 0.05
const BEND_RAD: float = 0.04

const DARK_STEP: float = 0.08
const WIDTH_STEP_M: float = 0.02

const QUIET_POWER_W: float = 200.0
const MIN_UPRIGHT: float = 0.25

const BACKWARDS_M: float = 0.1
const JUMP_M: float = 1.5

const STREAK_REPEAT_M: float = 3.0

const FIRST_PIECE: float = 5.0


class Trail extends RefCounted:
	var active: bool = false
	var piece: int = -1
	var density: float = 0.0

	var heading: Vector3
	var span: float = 0.0
	var ridge: Vector3
	var aligned: float = 0.0
	var lean: float = 0.0

	var from: Vector3
	var half: Vector3
	var travel: Vector3
	var normal: Vector3

	var streak: float = 0.0
	var left: float = 0.0
	var right: float = 0.0

	var dark: float = 0.0
	var look: float = 0.0
	var bias: float = 0.0

	var run_m: float = 0.0
	var first: bool = false

	var written: int = -1
	var written_frame: Transform3D
	var written_streaks: Color
	var written_look: Color


var marks: SkidMarks

var _vehicle: Vehicle
var _trails: Array[Trail] = []


func _init(vehicle: Vehicle) -> void:
	_vehicle = vehicle
	marks = SkidMarks.shared(vehicle)

	for i in range(vehicle.wheels.size()):
		_trails.append(Trail.new())


func step(delta: float, sources: Array[TireSmokeSource]) -> void:
	for i in range(_trails.size()):
		_follow(_trails[i], _vehicle.wheels[i], sources[i].contact_c, delta)


func _follow(trail: Trail, wheel: Wheel, contact_c: float, delta: float) -> void:
	if not wheel.is_grounded or wheel.detached or wheel.surface.mark_scale <= 0.0:
		_lift(trail)

		return

	if not trail.active and trail.density <= 0.0 and wheel.sliding_power_w < QUIET_POWER_W:
		return

	var normal: Vector3 = wheel.contact_normal
	var rolling: Vector3 = wheel.spin_axis(_vehicle).cross(normal)

	if rolling.length_squared() < MIN_UPRIGHT or wheel.ground_body() is RigidBody3D:
		_lift(trail)

		return

	var forward: Vector3 = rolling.normalized()
	var side: Vector3 = forward.cross(normal)

	var com: Vector3 = _vehicle.to_global(_vehicle.center_of_mass)
	var moving: Vector3 = (_vehicle.linear_velocity + _vehicle.angular_velocity.cross(
			wheel.contact_point - com
		))
	moving -= normal * moving.dot(normal)

	var speed: float = moving.length()
	var slip: Vector3 = moving - forward * (wheel.angular_velocity_rad_s * wheel.rolling_radius_m())
	var sliding: float = _sliding_share(wheel, slip.length())

	var heading: Vector3 = trail.heading if trail.active else forward
	if speed > MOVING_MPS:
		var wanted: Vector3 = moving / speed

		if not trail.active:
			heading = wanted
		elif heading.dot(wanted) < 0.0:
			_lift(trail)

			return
		else:
			heading = heading.lerp(wanted, minf(speed * delta / STEER_OVER_M, 1.0))

	heading = (heading - normal * heading.dot(normal)).normalized()

	var across: Vector3 = heading.cross(normal).normalized()

	var tread: float = wheel.suspension_config.width_m() * TREAD_SHARE
	var pressure_pa: float = maxf(wheel.inflation.gauge_kpa, 50.0) * 1000.0
	var length: float = clampf(wheel.normal_load_n / pressure_pa / tread, MIN_PATCH_M, MAX_PATCH_M)

	var ahead: float = absf(heading.dot(forward))
	var sideways: float = absf(heading.dot(side))
	var span: float = tread * ahead + length * sideways
	var run: float = length * ahead + tread * sideways

	if trail.active:
		span = lerpf(trail.span, span, minf(speed * delta / STEER_OVER_M, 1.0))

	var heat: float = lerpf(COLD_SHARE, 1.0, smoothstep(SOFT_START_C, SOFT_FULL_C, contact_c))
	var rubber_w: float = wheel.sliding_power_w * sliding * heat * wheel.surface.mark_scale

	var carry: float = run + TRAIL_OFF_M
	trail.density = minf(
		(trail.density + delta * rubber_w / (span * carry)) / (1.0 + delta * speed / carry),
		MAX_DENSITY_J_M2,
	)

	var dark: float = 1.0 - exp(-trail.density / FULL_DENSITY_J_M2)

	if not trail.active and dark < START_DARK:
		if sliding <= 0.0 and dark < END_DARK:
			trail.density = 0.0

		return

	var line: Vector3 = Vector3.ZERO
	if slip.length() > CREEP_MPS:
		line = slip.normalized()

	var to: Vector3 = wheel.contact_point + heading * (run * 0.5)

	if not trail.active:
		_begin(
			trail,
			wheel,
			wheel.contact_point - heading * (run * 0.5),
			heading,
			across * (span * 0.5),
		)
		trail.normal = normal
		trail.dark = dark * FADE_IN_SHARE

		trail.aligned = _alignment(line, forward, ahead)
		trail.lean = line.dot(across) * minf(sliding * 1.5, 1.0)
		trail.look = _look(trail.aligned, trail.lean)

	trail.heading = heading
	trail.span = span

	var reach: Vector3 = to - trail.from
	if reach.dot(trail.travel) < -BACKWARDS_M or reach.length() > JUMP_M:
		_lift(trail)

		return

	var settle: float = minf((speed + 1.0) * delta / STEER_OVER_M, 1.0)

	if line != Vector3.ZERO:
		var ridge: Vector3 = line.cross(normal)
		if ridge.dot(trail.ridge) < 0.0:
			ridge = -ridge

		trail.ridge = trail.ridge.lerp(ridge, settle).normalized()
		trail.aligned = lerpf(trail.aligned, _alignment(line, forward, ahead), settle)

	trail.lean = lerpf(trail.lean, line.dot(across) * minf(sliding * 1.5, 1.0), settle)

	trail.run_m += speed * delta
	if trail.first and trail.run_m < run:
		trail.dark = maxf(trail.dark, dark * 0.85)

	var half: Vector3 = across * (span * 0.5)
	var streak: float = trail.streak + reach.dot(trail.ridge) / STREAK_REPEAT_M
	var spread: float = half.dot(trail.ridge) / STREAK_REPEAT_M
	var look: float = _look(trail.aligned, trail.lean)

	_write(
		trail,
		Transform3D(Basis(trail.half, half, reach), trail.from),
		Color(trail.left, trail.right, streak - spread, streak + spread),
		Color(
			trail.bias + (FIRST_PIECE if trail.first else 0.0) + trail.dark * 0.99,
			dark,
			trail.look,
			look,
		),
	)

	if dark < END_DARK:
		trail.active = false

		return

	var turned: bool = (
		heading.angle_to(trail.travel) > TURN_RAD
		or normal.angle_to(trail.normal) > BEND_RAD or absf(dark - trail.dark) > DARK_STEP
		or absf(span - trail.half.length() * 2.0) > WIDTH_STEP_M
	)
	if trail.run_m < MIN_PIECE_M or not (turned or trail.run_m > MAX_PIECE_M):
		return

	var whole: float = floorf(streak)

	trail.piece = -1
	trail.from = to
	trail.half = half
	trail.travel = heading
	trail.normal = normal

	trail.streak = streak - whole
	trail.left = streak - spread - whole
	trail.right = streak + spread - whole

	trail.dark = dark
	trail.look = look
	trail.bias = _edge_bias(wheel)

	trail.run_m = 0.0
	trail.first = false


func _begin(trail: Trail, wheel: Wheel, from: Vector3, heading: Vector3, half: Vector3) -> void:
	trail.active = true
	trail.piece = -1
	trail.written = -1

	trail.from = from
	trail.half = half
	trail.travel = heading
	trail.ridge = half.normalized()

	var spread: float = half.length() / STREAK_REPEAT_M

	trail.streak = randf()
	trail.left = trail.streak - spread
	trail.right = trail.streak + spread

	trail.bias = _edge_bias(wheel)

	trail.run_m = 0.0
	trail.first = true


func _write(trail: Trail, frame: Transform3D, streaks: Color, look: Color) -> void:
	if trail.piece < 0:
		trail.piece = marks.claim()

	marks.write(trail.piece, frame, streaks, look)

	trail.written = trail.piece
	trail.written_frame = frame
	trail.written_streaks = streaks
	trail.written_look = look


func _lift(trail: Trail) -> void:
	if trail.active and trail.written >= 0:
		var faded: Color = trail.written_look
		faded.g = 0.0

		marks.write(trail.written, trail.written_frame, trail.written_streaks, faded)

	trail.active = false
	trail.density = 0.0


func _sliding_share(wheel: Wheel, slip_mps: float) -> float:
	var combined: float = Vector2(
		wheel.slip_ratio / wheel.kappa_peak(),
		wheel.slip_angle_rad / wheel.alpha_peak(),
	).length()

	return (
		smoothstep(SLIDE_START, SLIDE_FULL, combined) * smoothstep(CREEP_MPS, SLIDING_MPS, slip_mps)
	)


func _alignment(line: Vector3, forward: Vector3, ahead: float) -> float:
	return pow(absf(line.dot(forward)) * ahead, 6.0)


func _edge_bias(wheel: Wheel) -> float:
	var loaded: float = wheel.normal_load_n / maxf(wheel.tire_model.reference_load_n, 1.0)
	var bias: float = clampf(loaded / maxf(wheel.inflation.ratio, 0.1) - 1.0, -1.0, 1.0)

	return roundf((bias + 1.0) * 2.0)


func _look(aligned: float, lean: float) -> float:
	return (roundf(clampf(aligned, 0.0, 1.0) * 15.0) + clampf(lean * 0.5 + 0.5, 0.0, 1.0) * 0.95)
