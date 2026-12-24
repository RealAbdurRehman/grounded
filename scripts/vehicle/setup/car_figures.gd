class_name CarFigures
extends RefCounted

const GRAVITY: float = 9.81
const AIR_DENSITY: float = 1.2

const ROLLING: float = 0.015
const DRAG_USE: float = 1.12

const KW_TO_HP: float = 1.341
const NM_RPM_PER_KW: float = 9549.0

const RPM_STEP: float = 50.0
const RAD_S_TO_RPM: float = 30.0 / PI

const MOST_MPS: float = 140.0
const TOP_STEP_MPS: float = 0.25

const STEP_S: float = 0.01
const MOST_S: float = 60.0

const TRACTION_USE: float = 0.95
const CORNER_USE: float = 0.81
const LOAD_SHIFT_USE: float = 0.65

const BRAKE_USE: float = 0.95
const AWD_USE: float = 0.97


static func peak_power(build: CarBuild) -> Vector2:
	var best := Vector2.ZERO
	var engine: EngineConfig = build.engine
	var rpm: float = engine.idle_rpm

	while rpm <= engine.rev_limiter_rpm:
		var hp: float = engine.torque_nm(rpm, engine.boost) * rpm / NM_RPM_PER_KW * KW_TO_HP
		if hp > best.x:
			best = Vector2(hp, rpm)

		rpm += RPM_STEP

	return best


static func peak_torque(build: CarBuild) -> Vector2:
	var best := Vector2.ZERO
	var engine: EngineConfig = build.engine
	var rpm: float = engine.idle_rpm

	while rpm <= engine.rev_limiter_rpm:
		var nm: float = engine.torque_nm(rpm, engine.boost)
		if nm > best.x:
			best = Vector2(nm, rpm)

		rpm += RPM_STEP

	return best


static func rolling_radius(build: CarBuild) -> float:
	var end: int = 1 if build.driven[1] else 0

	return build.suspension[end].wheel_radius - 0.004


static func rpm_at(build: CarBuild, gear: int, speed: float) -> float:
	var ratio: float = absf(build.drivetrain.gear_ratios[gear]) * build.drivetrain.final_drive_ratio

	return speed / rolling_radius(build) * ratio * RAD_S_TO_RPM


static func wheel_force(build: CarBuild, gear: int, speed: float) -> float:
	var engine: EngineConfig = build.engine
	var rpm: float = maxf(rpm_at(build, gear, speed), engine.idle_rpm)
	if rpm > engine.rev_limiter_rpm:
		return 0.0

	var ratio: float = absf(build.drivetrain.gear_ratios[gear]) * build.drivetrain.final_drive_ratio
	var torque: float = engine.torque_nm(rpm, engine.boost) * ratio

	return torque * build.drivetrain.drivetrain_efficiency / rolling_radius(build)


static func drag_n(build: CarBuild, speed: float) -> float:
	var push: float = 0.5 * AIR_DENSITY * speed * speed * build.aero.frontal_area
	var induced: float = maxf(build.aero.downforce_coefficient, 0.0) / maxf(
		build.aero.downforce_efficiency,
		0.1,
	)

	return push * (build.aero.drag_coefficient + induced) * DRAG_USE


static func downforce_n(build: CarBuild, speed: float) -> float:
	var push: float = 0.5 * AIR_DENSITY * speed * speed * build.aero.frontal_area

	return push * build.aero.downforce_coefficient


static func resistance_n(build: CarBuild, speed: float) -> float:
	return drag_n(build, speed) + build.chassis.vehicle_mass * GRAVITY * ROLLING


static func top_speed(build: CarBuild) -> float:
	var best: float = 0.0
	var speed: float = 1.0

	while speed < MOST_MPS:
		var push: float = 0.0
		for gear in range(2, build.drivetrain.gear_ratios.size()):
			push = maxf(push, wheel_force(build, gear, speed))

		if push >= resistance_n(build, speed):
			best = speed

		speed += TOP_STEP_MPS

	return best


static func tire_n(build: CarBuild, end: int, load_n: float) -> float:
	var tire: Tire = build.tires[end]

	return tire.peak_lateral_force_n(load_n) / maxf(tire.lat_D, 0.01)


static func seconds_to(build: CarBuild, target: float) -> float:
	var mass: float = build.chassis.vehicle_mass

	var engine: EngineConfig = build.engine
	var drivetrain: DrivetrainConfig = build.drivetrain

	var radius: float = rolling_radius(build)

	var speed: float = 0.0
	var gained: float = 0.0

	var time: float = 0.0
	var shifting: float = 0.0

	var gear: int = 2

	var spinning: float = 0.0
	for end in 2:
		var wheel: SuspensionConfig = build.suspension[end]
		spinning += 2.0 * wheel.wheel_inertia / (wheel.wheel_radius * wheel.wheel_radius)

	while speed < target and time < MOST_S:
		var push: float = 0.0
		var ratio: float = absf(drivetrain.gear_ratios[gear]) * drivetrain.final_drive_ratio
		var rpm: float = rpm_at(build, gear, speed)

		if shifting > 0.0:
			shifting -= STEP_S
		else:
			var launch: float = maxf(engine.converter_stall_rpm, engine.idle_rpm)
			var turning: float = clampf(
				maxf(rpm, launch if gear == 2 else 0.0),
				0.0,
				engine.rev_limiter_rpm,
			)
			var coupled: float = clampf(rpm / maxf(turning * 0.3, 1.0), 0.0, 1.0)
			var gain: float = lerpf(engine.converter_torque_ratio, 1.0, coupled)

			push = engine.torque_nm(turning, engine.boost) * ratio * gain
			push *= drivetrain.drivetrain_efficiency / radius

		var last: bool = gear >= drivetrain.gear_ratios.size() - 1
		if not last and rpm >= engine.rev_limiter_rpm - 150.0:
			gear += 1
			shifting = drivetrain.shift_delay_seconds

		var down: float = downforce_n(build, speed)
		var weight: float = mass * GRAVITY + down

		var moved: float = mass * gained * build.cg_height_m / build.wheelbase_m

		var front_n: float = maxf(weight * build.front_weight - moved, 0.0)
		var rear_n: float = maxf(weight - front_n, 0.0)

		var grip: float = 0.0
		for end in 2:
			if build.driven[end]:
				grip += 2.0 * tire_n(build, end, (front_n if end == 0 else rear_n) * 0.5) \
						* build.tires[end].long_D

		if build.driven[0] and build.driven[1]:
			grip *= AWD_USE

		var turned: float = engine.flywheel_inertia * ratio * ratio / (radius * radius)
		var heavy: float = mass + spinning + turned

		push = minf(push, grip * TRACTION_USE)
		gained = maxf(push - resistance_n(build, speed), 0.0) / heavy
		speed += gained * STEP_S
		time += STEP_S

		if push > 0.0 and gained <= 0.001 and time > 5.0:
			return MOST_S

	return time


static func braking_m(build: CarBuild, from: float) -> float:
	var mass: float = build.chassis.vehicle_mass
	var brakes: Array[BrakeConfig] = [build.chassis.front_brakes, build.chassis.rear_brakes]

	var speed: float = from
	var lost: float = 8.0
	var metres: float = 0.0

	while speed > 0.3:
		var weight: float = mass * GRAVITY + downforce_n(build, speed)
		var moved: float = mass * lost * build.cg_height_m / build.wheelbase_m
		var front_n: float = clampf(weight * build.front_weight + moved, 0.0, weight)

		var force: float = 0.0
		for end in 2:
			var load_n: float = (front_n if end == 0 else weight - front_n) * 0.5
			var holds: float = tire_n(build, end, load_n) * build.tires[end].long_D * BRAKE_USE
			var clamps: float = brakes[end].max_torque_nm / build.suspension[end].wheel_radius

			force += 2.0 * minf(holds, clamps)

		lost = (force + drag_n(build, speed)) / mass
		metres += speed * STEP_S
		speed -= lost * STEP_S

	return metres


static func cornering_g(build: CarBuild) -> float:
	var mass: float = build.chassis.vehicle_mass
	var total: float = 0.0

	for end in 2:
		var share: float = build.front_weight if end == 0 else 1.0 - build.front_weight
		var axle_n: float = mass * GRAVITY * share
		var shifted: float = axle_n * build.cg_height_m / build.track_m * LOAD_SHIFT_USE

		var tire: Tire = build.tires[end]
		var lean: float = build.suspension[end].static_camber_deg
		var leaning: float = 1.0 - 0.012 * absf(lean + 1.0)

		var holds: float = tire.peak_lateral_force_n(axle_n * 0.5 + shifted)
		holds += tire.peak_lateral_force_n(maxf(axle_n * 0.5 - shifted, 0.0))
		total += holds * leaning

	return total * CORNER_USE / (mass * GRAVITY)
