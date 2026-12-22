class_name AITrafficVisuals
extends Node3D

const PAINT_SHADER: Shader = preload("res://shaders/ai/ai_paint.gdshader")

const DETAIL_M: float = 60.0
const DENTS_SEEN_M: float = 160.0
const SWITCH_MARGIN_M: float = 5.0

const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)

var _model: AICarModel

var _near: MultiMesh
var _far: MultiMesh
var _shade: MultiMesh

var _wheels: MultiMesh
var _hubs: MultiMesh

var _near_count: int = 0
var _far_count: int = 0
var _shade_count: int = 0

var _count: int = 0


func setup(model: AICarModel, capacity: int, paint_names: Array[String]) -> void:
	_model = model
	top_level = true

	var made: Dictionary = { }
	_dress(model.body_mesh, paint_names, made)
	_dress(model.far_mesh, paint_names, made)
	_dress(model.damage_mesh, paint_names, made)
	for proxy in model.proxies:
		_dress(proxy.mesh, paint_names, made)

	_near = _add(model.damage_mesh, capacity, true, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_far = _add(model.far_mesh, capacity, true, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_shade = _add(
		model.far_mesh,
		capacity,
		false,
		GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
	)
	_wheels = _add(
		model.wheel_mesh,
		capacity * model.corners.size(),
		false,
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	)

	if model.hub_mesh.get_surface_count() > 0:
		_hubs = _add(
			model.hub_mesh,
			capacity * model.corners.size(),
			false,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		)


func _add(
		mesh: Mesh,
		capacity: int,
		colored: bool,
		shadows: GeometryInstance3D.ShadowCastingSetting,
) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = colored
	many.mesh = mesh
	many.instance_count = capacity
	many.visible_instance_count = 0

	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = shadows
	node.custom_aabb = EVERYWHERE
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)

	return many


static func _dress(mesh: ArrayMesh, paint_names: Array[String], made: Dictionary) -> void:
	for surface in range(mesh.get_surface_count()):
		var source := mesh.surface_get_material(surface) as BaseMaterial3D
		if source == null:
			continue

		if not made.has(source):
			if source.resource_name in paint_names:
				made[source] = _paint(source)
			elif (
				source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				and source.albedo_texture == null
				and not source.resource_name.to_lower().contains("light")
			):
				made[source] = _dark_glass(source)
			else:
				made[source] = source

		mesh.surface_set_material(surface, made[source])


static func _paint(source: BaseMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PAINT_SHADER

	var texture: Texture2D = source.albedo_texture
	material.set_shader_parameter("albedo_tex", texture)
	material.set_shader_parameter("key_color", _main_color(texture))
	material.set_shader_parameter("base_tint", source.albedo_color)
	material.set_shader_parameter("metal", source.metallic)
	material.set_shader_parameter("rough", source.roughness)

	return material


static func _main_color(texture: Texture2D) -> Color:
	if texture == null:
		return Color.WHITE

	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()

	image.resize(48, 48, Image.INTERPOLATE_NEAREST)

	var bins: Dictionary = { }
	for y in range(48):
		for x in range(48):
			var pixel: Color = image.get_pixel(x, y)
			var key := Vector3i(int(pixel.r * 7.0), int(pixel.g * 7.0), int(pixel.b * 7.0))
			var held: Array = bins.get(key, [0, Vector3.ZERO])
			held[0] += 1
			held[1] += Vector3(pixel.r, pixel.g, pixel.b)
			bins[key] = held

	var best: Array = [0, Vector3.ONE]
	for key: Vector3i in bins:
		if bins[key][0] > best[0]:
			best = bins[key]

	var mean: Vector3 = best[1] / maxi(best[0], 1)

	return Color(mean.x, mean.y, mean.z)


static func _dark_glass(source: BaseMaterial3D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.02, 0.03, 0.035).lerp(source.albedo_color, 0.14)
	material.albedo_color.a = 1.0
	material.metallic = 0.55
	material.roughness = 0.12
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.set_meta(&"glass", true)
	CarBody.tame_gloss(material)

	return material


func begin() -> void:
	_near_count = 0
	_far_count = 0
	_shade_count = 0
	_count = 0


func show_car(car: AICar, color: Color, eye: Vector3) -> void:
	var frame: Transform3D = car.global_transform
	var away: float = eye.distance_squared_to(frame.origin)

	var dented: bool = car.dents != null and _within(away, DENTS_SEEN_M, car.dents.visible)
	if car.dents != null:
		car.dents.visible = dented

	if not dented:
		car.detailed = _within(away, DETAIL_M, car.detailed)
		if car.detailed:
			_near.set_instance_transform(_near_count, frame)
			_near.set_instance_color(_near_count, color)
			_near_count += 1
		else:
			_far.set_instance_transform(_far_count, frame)
			_far.set_instance_color(_far_count, color)
			_far_count += 1

		_shade.set_instance_transform(_shade_count, frame)
		_shade_count += 1

	var wheels: int = car.model.corners.size()
	for i in range(wheels):
		var slot: int = _count * wheels + i
		var rolling: Transform3D = frame * car.wheel_frame(i, true)
		if car.wheels[i].detached:
			rolling.basis = Basis.from_scale(Vector3.ZERO)

		_wheels.set_instance_transform(slot, rolling)

		if _hubs != null:
			_hubs.set_instance_transform(slot, frame * car.wheel_frame(i, false))

	_count += 1


func _within(away_sq: float, limit: float, inside: bool) -> bool:
	var reach: float = limit + (SWITCH_MARGIN_M if inside else -SWITCH_MARGIN_M)

	return away_sq < reach * reach


func end() -> void:
	_near.visible_instance_count = _near_count
	_far.visible_instance_count = _far_count
	_shade.visible_instance_count = _shade_count
	_wheels.visible_instance_count = _count * _model.corners.size()
	if _hubs != null:
		_hubs.visible_instance_count = _wheels.visible_instance_count
