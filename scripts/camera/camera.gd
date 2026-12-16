class_name GameCamera
extends Camera3D

enum CameraMode {
	FLY,
	FOLLOW,
}

@export_group("Fly Mode")
@export var base_speed: float = 15.0
@export var fast_multiplier: float = 4.0
@export var mouse_sensitivity: float = 0.004

@export_group("Follow Mode")
@export var target_vehicle: Node3D

@export var follow_smoothing: float = 42.0
@export var max_follow_distance: float = 4.5
@export var follow_offset: Vector3 = Vector3(0.0, 1.25, 4.0)

@export var swing_smoothing: float = 4.0
@export var max_swing_deg: float = 8.0

@export_group("Cockpit")
@export var cockpit_near: float = 0.03
@export var cockpit_yaw_limit_deg: float = 140.0
@export var cockpit_pitch_limit_deg: float = 60.0

@export_group("Follow Collision")
@export var clip_radius: float = 0.1
@export_flags_3d_physics var clip_mask: int = 1

@export var clip_min_distance: float = 1.2
@export var clip_release_speed: float = 4.0

@export var ground_clearance: float = 0.1

var current_mode: CameraMode = CameraMode.FOLLOW

var _cockpit: bool = false
var _follow_near: float = 0.05

var _yaw: float = 0.0
var _pitch: float = 0.0

var _follow_yaw: float = 0.0
var _follow_pitch: float = 0.0

var _swing: float = 0.0
var _last_car_yaw: float = 0.0

var _smooth_position: Vector3 = Vector3.ZERO
var _smooth_ready: bool = false

var _clip_ratio: float = 1.0
var _clip_shape: SphereShape3D = SphereShape3D.new()
var _clip_exclude: Array[RID] = []
var _clip_exclude_age_s: float = 0.0


func _ready() -> void:
	add_to_group("car_followers")
	add_to_group("game_camera")

	_yaw = rotation.y
	_pitch = rotation.x
	_follow_near = near

	_clip_shape.radius = clip_radius

	if current_mode == CameraMode.FOLLOW:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	var car := target_vehicle as Vehicle
	if car != null:
		car.input_enabled = current_mode != CameraMode.FLY

	if current_mode == CameraMode.FLY:
		_process_debug_fly(delta)
	elif current_mode == CameraMode.FOLLOW and is_instance_valid(target_vehicle):
		if _cockpit:
			_process_cockpit()
		else:
			_process_follow_car(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		toggle_cockpit()

	if current_mode == CameraMode.FLY:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if event.pressed:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_yaw -= event.relative.x * mouse_sensitivity

			_pitch -= event.relative.y * mouse_sensitivity
			_pitch = clamp(_pitch, -PI / 2 + 0.01, PI / 2 - 0.01)

			rotation = Vector3(_pitch, _yaw, 0)
	elif current_mode == CameraMode.FOLLOW:
		if (
			event is InputEventMouseButton and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
		):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_follow_yaw -= event.relative.x * mouse_sensitivity

			_follow_pitch -= event.relative.y * mouse_sensitivity
			_follow_pitch = clamp(_follow_pitch, deg_to_rad(-80.0), deg_to_rad(80.0))

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func toggle_cockpit() -> void:
	if current_mode != CameraMode.FOLLOW:
		return

	_cockpit = not _cockpit
	_follow_yaw = 0.0
	_follow_pitch = 0.0
	_smooth_ready = false
	_apply_near()


func _apply_near() -> void:
	if _cockpit and current_mode == CameraMode.FOLLOW:
		near = cockpit_near
	else:
		near = _follow_near


func set_fly_mode(enabled: bool) -> void:
	current_mode = CameraMode.FLY if enabled else CameraMode.FOLLOW
	_apply_near()

	if current_mode == CameraMode.FOLLOW:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_follow_yaw = 0.0
		_follow_pitch = 0.0
		_smooth_ready = false
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func follow_car(car: Vehicle) -> void:
	target_vehicle = car

	var definition: CarDefinition = (car.get_node("Body") as CarBody).definition
	follow_offset = definition.camera_offset
	max_follow_distance = maxf(follow_offset.length() + 0.8, 5.0)

	_follow_yaw = 0.0
	_follow_pitch = 0.0
	_smooth_ready = false

	if current_mode == CameraMode.FOLLOW:
		if _cockpit:
			_process_cockpit()
		else:
			_process_follow_car(1.0)


func _process_debug_fly(delta: float) -> void:
	var direction := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direction.z -= 1
	if Input.is_key_pressed(KEY_S):
		direction.z += 1
	if Input.is_key_pressed(KEY_A):
		direction.x -= 1
	if Input.is_key_pressed(KEY_D):
		direction.x += 1
	if Input.is_key_pressed(KEY_E):
		direction.y += 1
	if Input.is_key_pressed(KEY_Q):
		direction.y -= 1

	if direction != Vector3.ZERO:
		direction = direction.normalized()

		var current_speed := base_speed
		if Input.is_key_pressed(KEY_SHIFT):
			current_speed *= fast_multiplier

		global_position += (global_transform.basis * direction) * current_speed * delta


func _process_follow_car(delta: float) -> void:
	var car_basis := target_vehicle.global_transform.basis
	_update_swing(car_basis, delta)

	var yaw_basis := car_basis.rotated(Vector3.UP, _follow_yaw + _swing)
	var orbit_basis := yaw_basis.rotated(yaw_basis.x, _follow_pitch)

	var target_position: Vector3 = target_vehicle.global_position + (orbit_basis * follow_offset)
	var look_target: Vector3 = target_vehicle.global_position + Vector3(
		0.0,
		follow_offset.y * 0.5,
		0.0,
	)

	var target_transform := Transform3D().looking_at(look_target - target_position, Vector3.UP)
	target_transform.origin = target_position

	if not _smooth_ready:
		_smooth_position = global_position
		_smooth_ready = true

	var weight = 1.0 - exp(-follow_smoothing * delta)
	_smooth_position = _smooth_position.lerp(target_transform.origin, weight)
	global_basis = global_basis.slerp(target_transform.basis, weight)

	var offset_from_car: Vector3 = _smooth_position - target_vehicle.global_position
	if offset_from_car.length() > max_follow_distance:
		_smooth_position = target_vehicle.global_position + offset_from_car.normalized() * max_follow_distance

	global_position = _clear_of_world(look_target, _smooth_position, delta)

	_yaw = rotation.y
	_pitch = rotation.x


func _process_cockpit() -> void:
	var body := target_vehicle.get_node_or_null(^"Body") as CarBody
	if body == null:
		return

	var car_basis := target_vehicle.global_transform.basis
	var eye: Vector3 = body.driver_eye(car_basis)

	var yaw_limit: float = deg_to_rad(cockpit_yaw_limit_deg)
	var pitch_limit: float = deg_to_rad(cockpit_pitch_limit_deg)
	_follow_yaw = clampf(_follow_yaw, -yaw_limit, yaw_limit)
	_follow_pitch = clampf(_follow_pitch, -pitch_limit, pitch_limit)

	var head := car_basis * Basis.from_euler(Vector3(_follow_pitch, _follow_yaw, 0.0))
	global_transform = Transform3D(head, eye)

	_smooth_position = eye
	_yaw = rotation.y
	_pitch = rotation.x


func _update_swing(car_basis: Basis, delta: float) -> void:
	var forward: Vector3 = -car_basis.z
	if Vector2(forward.x, forward.z).length() < 0.2:
		return

	var car_yaw: float = atan2(-forward.x, -forward.z)
	var turned: float = wrapf(car_yaw - _last_car_yaw, -PI, PI)
	_last_car_yaw = car_yaw

	if not _smooth_ready:
		_swing = 0.0
		return

	var limit: float = deg_to_rad(max_swing_deg)
	_swing = clampf((_swing - turned) * exp(-swing_smoothing * delta), -limit, limit)


func _clear_of_world(pivot: Vector3, wanted: Vector3, delta: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_refresh_clip_exclude(delta)

	var ground_ray := PhysicsRayQueryParameters3D.create(
		wanted + Vector3.UP * 1.5,
		wanted + Vector3.DOWN,
		clip_mask,
		_clip_exclude,
	)
	var ground: Dictionary = space.intersect_ray(ground_ray)
	if not ground.is_empty():
		wanted.y = maxf(wanted.y, ground.position.y + ground_clearance)

	var motion: Vector3 = wanted - pivot
	var length: float = motion.length()
	if length < 0.01:
		return wanted

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _clip_shape
	query.transform = Transform3D(Basis.IDENTITY, pivot)
	query.motion = motion
	query.collision_mask = clip_mask
	query.exclude = _clip_exclude

	var reach: PackedFloat32Array = space.cast_motion(query)
	var ratio: float = reach[0] if reach.size() > 0 else 1.0
	ratio = maxf(ratio, minf(clip_min_distance / length, 1.0))

	if ratio < _clip_ratio:
		_clip_ratio = ratio
	else:
		_clip_ratio = lerpf(_clip_ratio, ratio, 1.0 - exp(-clip_release_speed * delta))

	return pivot + motion * _clip_ratio


func _refresh_clip_exclude(delta: float) -> void:
	_clip_exclude_age_s += delta
	if _clip_exclude_age_s < 0.25 and not _clip_exclude.is_empty():
		return

	_clip_exclude_age_s = 0.0
	_clip_exclude.clear()

	for car in get_tree().get_nodes_in_group("crash_cars"):
		if car is CollisionObject3D:
			_clip_exclude.append(car.get_rid())
