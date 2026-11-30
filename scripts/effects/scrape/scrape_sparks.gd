class_name ScrapeSparks
extends Node3D

const SHADER: Shader = preload("res://shaders/effects/scrape/sparks.gdshader")

const MOST: int = 512

const GRAVITY_MPS2: float = 9.81

const LEAST_DRAG: float = 1.2
const MOST_DRAG: float = 3.6

const LEAST_RADIUS_M: float = 0.0021
const MOST_RADIUS_M: float = 0.0052

const SHORTEST_LIFE_S: float = 0.09
const LONGEST_LIFE_S: float = 0.48

const GLINT_RADIUS_M: float = 0.0075
const GLINT_LIFE_S: float = 0.045

const BOUNCE: float = 0.3
const BOUNCE_KEEP: float = 0.72

const LIFT_M: float = 0.006

const NEVER_S: float = 100.0
const REFINEMENTS: int = 5

const FASTEST_EYE_MPS: float = 150.0
const EYE_EASE_S: float = 0.05

const WARM_FRAMES: int = 20
const WARM_SIZE_M: float = 0.02

const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)


class Flight extends RefCounted:
	var at: Vector3
	var velocity: Vector3


static var _mesh: ArrayMesh

var _node: MultiMeshInstance3D = MultiMeshInstance3D.new()
var _sparks: MultiMesh = MultiMesh.new()
var _material: ShaderMaterial = ShaderMaterial.new()

var _clock_s: float = 0.0
var _empty_s: float = 0.0
var _next: int = 0

var _warming: int = 0
var _sample: MeshInstance3D

var _eye: Vector3 = Vector3.INF
var _eye_velocity: Vector3 = Vector3.ZERO


func _init() -> void:
	name = "Sparks"
	top_level = true

	if _mesh == null:
		_mesh = _make_mesh()

	_material.shader = SHADER

	_sparks.transform_format = MultiMesh.TRANSFORM_3D
	_sparks.use_colors = true
	_sparks.use_custom_data = true
	_sparks.mesh = _mesh
	_sparks.instance_count = MOST

	clear()

	_node.multimesh = _sparks
	_node.material_override = _material
	_node.custom_aabb = EVERYWHERE
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_node.visible = false

	add_child(_node)


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


func warm(material: Material) -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * WARM_SIZE_M

	_sample = MeshInstance3D.new()
	_sample.mesh = box
	_sample.material_override = material
	add_child(_sample)

	_warming = WARM_FRAMES


func _process(_delta: float) -> void:
	if _warming > 0:
		_warm_up()
		return

	if not _node.visible:
		return

	var drawn_s: float = _clock_s - 1.0 / float(Engine.physics_ticks_per_second)
	_material.set_shader_parameter("spark_time", drawn_s)


func _warm_up() -> void:
	_warming -= 1

	_node.visible = _warming > 0
	_sample.global_position = (get_parent() as Node3D).global_position

	if _warming == 0:
		_sample.queue_free()


func clear() -> void:
	var nothing := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for i in range(MOST):
		_sparks.set_instance_transform(i, nothing)

	_empty_s = _clock_s
	_next = 0

	_node.visible = false


func settle(delta: float) -> void:
	_clock_s += delta
	_follow_eye(delta)

	if _warming == 0:
		_node.visible = _clock_s < _empty_s


func _follow_eye(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return

	var eye: Vector3 = camera.global_position
	var moved: Vector3 = (eye - _eye) / delta
	_eye = eye

	if not moved.is_finite() or moved.length() > FASTEST_EYE_MPS:
		return

	_eye_velocity = _eye_velocity.lerp(moved, 1.0 - exp(-delta / EYE_EASE_S))
	_material.set_shader_parameter("camera_velocity", _eye_velocity)


func emit(at: Vector3, velocity: Vector3, ground: Plane, heat: float, back_s: float) -> void:
	var size: float = pow(randf(), 2.2)
	var radius: float = lerpf(LEAST_RADIUS_M, MOST_RADIUS_M, size)
	var life_s: float = lerpf(SHORTEST_LIFE_S, LONGEST_LIFE_S, size) * randf_range(0.6, 1.3)
	var drag: float = lerpf(MOST_DRAG, LEAST_DRAG, size) * randf_range(0.85, 1.2)

	_add(at, velocity, drag, ground, heat, _clock_s - back_s, life_s, radius)


func glint(at: Vector3, velocity: Vector3, ground: Plane, heat: float, back_s: float) -> void:
	var data := Basis(
		velocity,
		Vector3(_clock_s - back_s, GLINT_LIFE_S, 1.0),
		Vector3(NEVER_S, NEVER_S, ground.distance_to(at)),
	)

	_store(at, data, ground, GLINT_RADIUS_M * randf_range(0.7, 1.3), heat, 1.0)
	_empty_s = maxf(_empty_s, _clock_s - back_s + GLINT_LIFE_S)


func _add(
	at: Vector3,
	velocity: Vector3,
	drag: float,
	ground: Plane,
	heat: float,
	born_s: float,
	life_s: float,
	radius: float,
) -> void:
	var height: float = ground.distance_to(at)
	if height < LIFT_M:
		at += ground.normal * (LIFT_M - height)
		height = LIFT_M

	var first_s: float = _landing_s(at, velocity, drag, ground)
	var second_s: float = NEVER_S

	if first_s < life_s:
		var hit: Flight = _fly(at, velocity, drag, first_s)
		var normal: Vector3 = ground.normal
		var into: float = hit.velocity.dot(normal)

		var away: Vector3 = (
			(hit.velocity - normal * into) * BOUNCE_KEEP + normal * (absf(into) * BOUNCE)
		)
		second_s = _landing_s(ground.project(hit.at) + normal * LIFT_M, away, drag, ground)

	var data := Basis(velocity, Vector3(born_s, life_s, drag), Vector3(first_s, second_s, height))

	_store(at, data, ground, radius, heat, 0.0)
	_empty_s = maxf(_empty_s, born_s + life_s)


func _store(
	at: Vector3,
	data: Basis,
	ground: Plane,
	radius: float,
	heat: float,
	kind: float,
) -> void:
	var up: Vector3 = ground.normal

	_sparks.set_instance_transform(_next, Transform3D(data, at))
	_sparks.set_instance_custom_data(_next, Color(BOUNCE, BOUNCE_KEEP, radius, heat))
	_sparks.set_instance_color(_next, Color(up.x, up.y, up.z, kind))

	_next = (_next + 1) % MOST


static func _fly(at: Vector3, velocity: Vector3, drag: float, time_s: float) -> Flight:
	var slowed: float = exp(-drag * time_s)
	var settled := Vector3(0.0, -GRAVITY_MPS2 / drag, 0.0)

	var flight := Flight.new()
	flight.at = at + settled * time_s + (velocity - settled) * ((1.0 - slowed) / drag)
	flight.velocity = settled + (velocity - settled) * slowed

	return flight


static func _landing_s(at: Vector3, velocity: Vector3, drag: float, ground: Plane) -> float:
	var normal: Vector3 = ground.normal
	var fall: float = GRAVITY_MPS2 * normal.y

	if fall < 1.0:
		return NEVER_S

	var rise: float = velocity.dot(normal)
	var height: float = maxf(ground.distance_to(at), 0.0)
	var time_s: float = (rise + sqrt(rise * rise + 2.0 * fall * height)) / fall

	for i in range(REFINEMENTS):
		var flight: Flight = _fly(at, velocity, drag, time_s)
		var closing: float = flight.velocity.dot(normal)

		if closing > -0.05:
			time_s += 0.05
			continue

		time_s = maxf(time_s - ground.distance_to(flight.at) / closing, 0.001)

	return time_s


static func _make_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var parts := PackedVector2Array()

	for along: float in [0.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			points.append(Vector3(along, side, 0.0))
			parts.append(Vector2(along, side))

	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = parts
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 3, 0, 3, 1])

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return mesh
