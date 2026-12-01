class_name AIWheel
extends Wheel

var hub_index: int = 0
var hit_body: int = 0


func _ready() -> void:
	pass


func setup(hub: AICarModel.Hub, index: int, front: bool) -> void:
	hub_index = index

	suspension_config = hub.suspension
	tire_model = hub.tire
	can_steer = hub.steers
	is_driven = hub.drive_share > 0.0
	has_handbrake = not front

	is_front = front
	axle_index = 0 if front else 1
	mass_fraction = 0.25

	position = hub.mount
	_side = signf(hub.mount.x)
	_side_known = true

	spring_displacement = hub.static_travel
	inflation.update(tire_model, tire_model.inflation_temp_c, hub.static_load)


func touch(collider_id: int) -> void:
	if collider_id == hit_body:
		return

	hit_body = collider_id
	_ground.collider_id = collider_id
	surface = SurfaceType.of_body(collider_id)


func roll(delta: float) -> void:
	_spin_angle = fposmod(_spin_angle + angular_velocity_rad_s * delta, TAU)


func spin_angle() -> float:
	return _spin_angle


func alignment() -> Basis:
	return _alignment_basis()


func is_bent() -> bool:
	return damage_toe_rad != 0.0 or damage_camber_rad != 0.0 or damage_tilt_rad != 0.0


func lift() -> void:
	is_grounded = false
	normal_load_n = 0.0
	longitudinal_force_n = 0.0
	lateral_force_n = 0.0
	sliding_power_w = 0.0
	ground_speed_mps = 0.0
	slip_ratio = 0.0
	slip_angle_rad = 0.0
