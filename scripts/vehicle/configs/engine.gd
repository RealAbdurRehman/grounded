class_name EngineConfig
extends Resource

@export_group("Torque Curve")
## Lowest amount of torque the engine makes, in Nm.
@export var displacement: float = 140.0

## Highest amount of torque the engine makes, in Nm.
@export var boost: float = 225.0

## How fast torque drops after the peak.
@export var falloff: float = 1.0

## RPM where engine makes highest torque.
@export var cam_peak_rpm: float = 4000.0

@export var peak_end_rpm: float = 0.0

@export var low_bandwidth: float = 0.0

## How wide the torque curve is.
@export var bandwidth: float = 3000.0

@export_group("Turbo")
@export var turbo_gain: float = 0.0

@export var turbo_from_rpm: float = 2500.0
@export var turbo_full_rpm: float = 4000.0

@export_group("RPM Limits")
@export var max_rpm: float = 6800.0

@export var idle_rpm: float = 750.0
@export var rev_limiter_rpm: float = 6500.0

@export_group("Engine Resistance")
## How heavy the flywheel is. Higher results in slower revs.
@export var flywheel_inertia: float = 0.20

## Drag force, in Nm.
@export var engine_braking_factor: float = 45.0

## How fast the engine RPM matches wheel speed.
@export var clutch_blend_rate: float = 22.0

@export var converter_stall_rpm: float = 0.0
@export_range(1.0, 3.0, 0.05) var converter_torque_ratio: float = 1.0


func torque_nm(rpm: float, peak_nm: float) -> float:
	var diff_rpm: float = rpm - clampf(rpm, cam_peak_rpm, maxf(peak_end_rpm, cam_peak_rpm))
	var width: float = low_bandwidth if diff_rpm < 0.0 and low_bandwidth > 0.0 else bandwidth
	var exponent: float = -pow(falloff * diff_rpm, 2.0) / maxf(pow(width, 2.0), 1.0)

	var spooled: float = 1.0 + turbo_gain * smoothstep(turbo_from_rpm, turbo_full_rpm, rpm)

	return maxf(displacement + (peak_nm - displacement) * exp(exponent), 0.0) * spooled
