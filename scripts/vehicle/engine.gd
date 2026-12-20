class_name VehicleEngine
extends Node

const CONVERTER_LOCK_RATIO: float = 0.3

const LAUNCH_ARM_IDLE_SHARE: float = 1.1
const LAUNCH_MIN_THROTTLE: float = 0.05

const LAUNCH_SLIP_OPEN: float = 0.4
const LAUNCH_SLIP_CLOSED: float = 0.95

@export var config: EngineConfig

var current_rpm: float = 850.0
var output_torque_nm: float = 0.0

var is_rev_limiter_active: bool = false

var power_factor: float = 1.0
var boost_factor: float = 1.0

var drag_nm: float = 0.0
var is_seized: bool = false

var converter_gain: float = 1.0

var _launching: bool = false


func _ready() -> void:
	current_rpm = config.idle_rpm


func calculate_raw_torque(rpm: float) -> float:
	return config.torque_nm(rpm, lerpf(config.displacement, config.boost, boost_factor))


func calculate_power_kw(rpm: float) -> float:
	return (calculate_raw_torque(rpm) * rpm) / 9549.0


func update_engine(
	delta: float,
	throttle_input: float,
	target_drivetrain_rpm: float,
	is_clutch_engaged: bool,
	is_shifting: bool = false,
	can_launch: bool = false,
) -> float:
	if is_seized:
		current_rpm = move_toward(current_rpm, 0.0, delta * 20000.0)
		output_torque_nm = 0.0

		return output_torque_nm

	if current_rpm >= config.rev_limiter_rpm:
		is_rev_limiter_active = true
	elif current_rpm <= config.rev_limiter_rpm - 250.0:
		is_rev_limiter_active = false

	var effective_throttle: float = 0.0 if is_rev_limiter_active else throttle_input

	if is_shifting or not is_clutch_engaged:
		_launching = false

	if is_shifting:
		current_rpm = lerp(
			current_rpm,
			max(target_drivetrain_rpm, config.idle_rpm),
			clamp(12.0 * delta, 0.0, 1.0),
		)
	elif not is_clutch_engaged:
		var net_torque: float = 0.0
		if effective_throttle > 0.01:
			net_torque = calculate_raw_torque(current_rpm) * effective_throttle * power_factor
		else:
			net_torque = -(config.engine_braking_factor + drag_nm) * (current_rpm / config.max_rpm)

		var rpm_accel: float = (net_torque / config.flywheel_inertia) * (60.0 / (2.0 * PI))
		current_rpm += rpm_accel * delta
	else:
		var wheel_rpm: float = maxf(target_drivetrain_rpm, config.idle_rpm)
		var target_rpm: float = wheel_rpm

		var launch_rpm: float = lerpf(
			config.idle_rpm,
			maxf(config.converter_stall_rpm, config.idle_rpm),
			effective_throttle,
		)

		if (
			not _launching and can_launch and effective_throttle > LAUNCH_MIN_THROTTLE
			and target_drivetrain_rpm < config.idle_rpm * LAUNCH_ARM_IDLE_SHARE
		):
			_launching = true

		if _launching:
			var closed: float = smoothstep(
				LAUNCH_SLIP_OPEN,
				LAUNCH_SLIP_CLOSED,
				target_drivetrain_rpm / maxf(launch_rpm, 1.0),
			)
			if closed >= 1.0 or effective_throttle < LAUNCH_MIN_THROTTLE * 0.5:
				_launching = false

			target_rpm = wheel_rpm + maxf(launch_rpm - wheel_rpm, 0.0) * (1.0 - closed)

		current_rpm = lerp(
			current_rpm,
			target_rpm,
			clamp(config.clutch_blend_rate * delta, 0.0, 1.0),
		)

	if current_rpm < config.idle_rpm:
		current_rpm = move_toward(current_rpm, config.idle_rpm, delta * 1200.0)

	current_rpm = clamp(current_rpm, 0.0, config.max_rpm)

	var spin: float = clampf(
		(current_rpm - config.idle_rpm) / (config.max_rpm - config.idle_rpm),
		0.0,
		1.0,
	)

	converter_gain = 1.0
	if is_clutch_engaged and not is_shifting and effective_throttle > 0.01:
		var coupled: float = target_drivetrain_rpm / maxf(current_rpm * CONVERTER_LOCK_RATIO, 1.0)
		converter_gain = lerpf(config.converter_torque_ratio, 1.0, clampf(coupled, 0.0, 1.0))

	if effective_throttle > 0.01:
		var made_nm: float = calculate_raw_torque(current_rpm) * effective_throttle * power_factor
		output_torque_nm = made_nm - drag_nm * spin
	else:
		output_torque_nm = -(config.engine_braking_factor + drag_nm) * spin

	return output_torque_nm
