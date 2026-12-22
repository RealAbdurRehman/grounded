class_name RaceGate
extends Node3D

const LINE_SHADER: Shader = preload("res://shaders/race/gate_line.gdshader")
const BEAM_SHADER: Shader = preload("res://shaders/race/gate_beam.gdshader")

const CHECKPOINT_TINT: Color = Color(1.0, 0.71, 0.12)
const FINISH_TINT: Color = Color(0.86, 0.88, 0.92)

const LIFT_M: float = 0.035
const COLUMN_M: float = 0.4

const LINE_ROWS: int = 4
const LINE_DEPTH_M: float = 1.6
const FINISH_SQUARE_M: float = 0.55

const BEAM_OUT_M: float = 0.45
const BEAM_HEIGHT_M: float = 3.6

const BEAM_WIDTH_M: float = 0.7
const BEAM_FAR_WIDTH_PER_M: float = 0.006

const FADE_S: float = 0.35

const SPARE_M: float = 3.0
const RISE_M: float = 5.0

var centre: Vector3 = Vector3.ZERO
var forward: Vector3 = Vector3.FORWARD
var across: Vector3 = Vector3.RIGHT

var half_width: float = 0.0

var _materials: Array[ShaderMaterial] = []

var _strength: float = 1.0
var _fade: Tween


func build(at: Vector3, heading: Vector3, half: float, finish: bool, ground: Callable) -> void:
	centre = at
	forward = Vector3(heading.x, 0.0, heading.z).normalized()
	across = forward.cross(Vector3.UP)
	half_width = half

	var tint: Color = FINISH_TINT if finish else CHECKPOINT_TINT
	_add_line(tint, half if finish else half + BEAM_OUT_M, finish, ground)

	var beam: ShaderMaterial = _material(BEAM_SHADER, tint)
	beam.set_shader_parameter(&"width_m", BEAM_WIDTH_M)
	beam.set_shader_parameter(&"far_width_per_m", BEAM_FAR_WIDTH_PER_M)

	for side: float in [-1.0, 1.0]:
		var foot: Vector3 = ground.call(centre + across * side * (half + BEAM_OUT_M))
		_add_beam(foot, beam)


func show_gate(on: bool) -> void:
	if _fade != null:
		_fade.kill()

	if on:
		visible = true

	_fade = create_tween()
	_fade.tween_method(_set_strength, _strength, 1.0 if on else 0.0, FADE_S)

	if not on:
		_fade.tween_callback(hide)


func hide_now() -> void:
	_set_strength(0.0)
	visible = false


func distance_past(at: Vector3) -> float:
	return (at - centre).dot(forward)


func on_line(at: Vector3) -> bool:
	return absf((at - centre).dot(across)) < half_width + SPARE_M and absf(at.y - centre.y) < RISE_M


func _set_strength(value: float) -> void:
	_strength = value

	for material in _materials:
		material.set_shader_parameter(&"strength", value)


func _add_line(tint: Color, reach: float, finish: bool, ground: Callable) -> void:
	var width: float = reach * 2.0
	var columns: int = ceili(width / COLUMN_M)

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)

	for i in columns + 1:
		var aside: float = -reach + width * i / columns

		for j in LINE_ROWS + 1:
			var along: float = (float(j) / LINE_ROWS - 0.5) * LINE_DEPTH_M
			var spot: Vector3 = ground.call(centre + across * aside + forward * along)
			tool.set_uv(Vector2(aside + reach, along))
			tool.add_vertex(spot + Vector3.UP * LIFT_M)

	for i in columns:
		for j in LINE_ROWS:
			var near: int = i * (LINE_ROWS + 1) + j
			var next: int = near + LINE_ROWS + 1

			for index: int in [near, near + 1, next, near + 1, next + 1, next]:
				tool.add_index(index)

	var material: ShaderMaterial = _material(LINE_SHADER, tint)
	material.set_shader_parameter(&"width_m", width)
	material.set_shader_parameter(&"square_m", FINISH_SQUARE_M if finish else 0.0)

	_add_mesh(tool.commit(), material, Vector3.ZERO)


func _add_beam(foot: Vector3, material: ShaderMaterial) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)

	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		tool.set_uv(corner)
		tool.add_vertex(Vector3(corner.x - 0.5, corner.y * BEAM_HEIGHT_M, 0.0))

	var beam: MeshInstance3D = _add_mesh(tool.commit(), material, foot)
	beam.custom_aabb = AABB(Vector3(-2.0, 0.0, -2.0), Vector3(4.0, BEAM_HEIGHT_M, 4.0))


func _material(shader: Shader, tint: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"tint", tint)
	_materials.append(material)

	return material


func _add_mesh(mesh: Mesh, material: ShaderMaterial, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position = at

	add_child(instance)

	return instance
