class_name LoadingScreen
extends CanvasLayer

const DRAW_LAYER: int = 100

const LEFT_SHARE: float = 0.085
const WIDE_SHARE: float = 0.3

const TITLE_CAP_SHARE: float = 0.038
const GAP_SHARE: float = 0.02
const BAR_PX: float = 2.0

const SAMPLE_AHEAD_M: float = 3.0
const SAMPLE_SIZE_M: float = 0.2

const SETTLE_FRAMES: int = 2
const DRAW_FRAMES: int = 6
const FADE_S: float = 0.3

static var head_share: float = 0.0

var _car: Vehicle

var _canvas: Control
var _slanted: FontVariation = HudStyle.slanted(2)

var _samples: Node3D
var _frames: int = 0

var _share: float = 0.0
var _was_muted: bool = false


func _init(car: Vehicle) -> void:
	name = "Loading"
	layer = DRAW_LAYER
	_car = car


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)

	_car.held = true
	_was_muted = AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	RenderQuality.set_process(false)


func _process(_delta: float) -> void:
	_frames += 1

	if _samples == null:
		if _frames == SETTLE_FRAMES:
			_ready_ruts()

		if _frames > SETTLE_FRAMES and not _waiting():
			_samples = _draw_samples()
			_frames = 0

		return

	if _frames <= DRAW_FRAMES:
		return

	set_process(false)
	_samples.queue_free()

	var fade: Tween = create_tween()
	fade.tween_property(_canvas, "modulate:a", 0.0, FADE_S)
	fade.tween_callback(queue_free)


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	AudioServer.set_bus_mute(0, _was_muted)
	RenderQuality.set_process(true)
	head_share = 0.0

	if is_instance_valid(_car):
		_car.held = false


func _waiting() -> bool:
	var traffic := get_tree().get_first_node_in_group("traffic") as Traffic
	var others: float = 1.0 if traffic == null else traffic.load_share()

	var own: bool = _car.deformer == null or _car.deformer.is_prepared()

	_share = 0.9 * others + (0.1 if own else 0.0)
	_canvas.queue_redraw()

	return others < 1.0 or not own


func _ready_ruts() -> void:
	var ruts: RutLayers = RutLayers.shared(_car)

	for terrain in _terrains():
		ruts.ground_for(terrain)


func _terrains() -> Array[Node]:
	return _car.get_parent().find_children("*", SurfaceType.TERRAIN_CLASS, true, false)


func _scattered_on(terrain: Node) -> Array[MultiMeshInstance3D]:
	var made: Array[MultiMeshInstance3D] = []
	var assets: Object = terrain.get("assets")

	for i in assets.get_mesh_count():
		var asset: Object = assets.get_mesh_asset(i)

		for lod in asset.get_lod_count():
			var mesh: Mesh = asset.get_mesh(lod)
			if mesh == null:
				continue

			var sample: MultiMeshInstance3D = _batch_of(mesh, true, false)
			sample.material_override = asset.get_material_override()
			sample.cast_shadow = asset.cast_shadows
			made.append(sample)

	return made


func _batch_of(mesh: Mesh, colors: bool, custom_data: bool) -> MultiMeshInstance3D:
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_colors = colors
	one.use_custom_data = custom_data
	one.mesh = mesh
	one.instance_count = 1
	one.set_instance_transform(0, Transform3D.IDENTITY)

	var batch := MultiMeshInstance3D.new()
	batch.multimesh = one

	return batch


func _draw_samples() -> Node3D:
	var samples := Node3D.new()
	samples.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_car.get_parent().add_child(samples)

	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return samples

	var spot: Vector3 = camera.global_transform * Vector3(0.0, 0.0, -SAMPLE_AHEAD_M)
	var drawn: Dictionary = { }

	for node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var copy: GeometryInstance3D = _copy_of(node, drawn)
		if copy != null:
			_place(samples, copy, spot)

	for terrain in _terrains():
		for sample in _scattered_on(terrain):
			_place(samples, sample, spot)

	_place(samples, _dented_sample(), spot)

	return samples


func _copy_of(node: Node, drawn: Dictionary) -> GeometryInstance3D:
	var single := node as MeshInstance3D
	var many := node as MultiMeshInstance3D

	var mesh: Mesh = null
	if single != null:
		mesh = single.mesh
	elif many != null and many.multimesh != null:
		mesh = many.multimesh.mesh

	if mesh == null:
		return null

	var from := node as GeometryInstance3D
	var look: Array = [
		from.material_override,
		from.material_overlay,
		from.cast_shadow,
		many != null,
	]

	for i in mesh.get_surface_count():
		look.append(
			single.get_active_material(i) if single != null else mesh.surface_get_material(i)
		)

		if mesh is ArrayMesh:
			look.append((mesh as ArrayMesh).surface_get_format(i))

	if drawn.has(look):
		return null

	drawn[look] = true

	var copy: GeometryInstance3D
	if single != null:
		var part := MeshInstance3D.new()
		part.mesh = mesh

		for i in single.get_surface_override_material_count():
			part.set_surface_override_material(i, single.get_surface_override_material(i))

		copy = part
	else:
		copy = _batch_of(mesh, many.multimesh.use_colors, many.multimesh.use_custom_data)

	copy.material_override = from.material_override
	copy.material_overlay = from.material_overlay
	copy.cast_shadow = from.cast_shadow

	return copy


func _dented_sample() -> MeshInstance3D:
	var shape: Array = []
	shape.resize(Mesh.ARRAY_MAX)

	shape[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	shape[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	shape[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])

	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(&"bend")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape, [shape.duplicate()])

	var sample := MeshInstance3D.new()
	sample.mesh = mesh
	sample.material_overlay = CrashGrit.overlay()
	sample.set_blend_shape_value(0, 0.5)

	return sample


func _place(samples: Node3D, sample: GeometryInstance3D, spot: Vector3) -> void:
	samples.add_child(sample)

	var bounds: AABB = sample.get_aabb()
	var shrink: float = SAMPLE_SIZE_M / maxf(bounds.get_longest_axis_size(), SAMPLE_SIZE_M)

	sample.global_transform = Transform3D(
		Basis.from_scale(Vector3.ONE * shrink),
		spot - bounds.get_center() * shrink,
	)


static func paint(canvas: Control, font: Font, share: float) -> void:
	var view: Vector2 = canvas.size

	var left: float = view.y * LEFT_SHARE
	var middle: float = view.y * 0.5

	canvas.draw_rect(Rect2(Vector2.ZERO, view), HudStyle.SHADE)
	canvas.draw_string(
		font,
		Vector2(left, middle),
		"Loading",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		HudStyle.font_size(view.y * TITLE_CAP_SHARE),
		HudStyle.INK,
	)

	var bar := Rect2(left, middle + view.y * GAP_SHARE, view.y * WIDE_SHARE, BAR_PX)
	canvas.draw_rect(bar, Color(HudStyle.INK, 0.14))

	bar.size.x *= share
	canvas.draw_rect(bar, HudStyle.ACCENT)


func _draw_canvas() -> void:
	paint(_canvas, _slanted, lerpf(head_share, 1.0, _share))
