class_name SkidMarks
extends MultiMeshInstance3D

const SHADER: Shader = preload("res://shaders/effects/skid/skid_mark.gdshader")

const MAX_PIECES: int = 8192

const STREAK_SIZE: int = 512
const GRAIN_SIZE: int = 256

const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)

static var _shared: SkidMarks

var _material: ShaderMaterial = ShaderMaterial.new()
var _claimed: int = 0


static func shared(car: Node) -> SkidMarks:
	if not is_instance_valid(_shared) or _shared.is_queued_for_deletion():
		_shared = SkidMarks.new()
		car.get_parent().add_child.call_deferred(_shared)

	return _shared


func _init() -> void:
	name = "SkidMarks"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_colors = true
	pieces.use_custom_data = true
	pieces.mesh = _make_mesh()
	pieces.instance_count = MAX_PIECES
	pieces.visible_instance_count = 1
	pieces.set_instance_transform(0, _nothing())
	pieces.custom_aabb = EVERYWHERE

	multimesh = pieces
	custom_aabb = EVERYWHERE

	_material.shader = SHADER
	_material.render_priority = -1
	_material.set_shader_parameter("streak_tex", _make_streaks())
	_material.set_shader_parameter("grain_tex", _make_grain())
	_material.set_shader_parameter("capacity", MAX_PIECES)

	material_override = _material


func claim() -> int:
	var id: int = _claimed
	_claimed += 1

	var slot: int = id % MAX_PIECES
	multimesh.set_instance_transform(slot, _nothing())
	multimesh.visible_instance_count = mini(_claimed, MAX_PIECES)

	_material.set_shader_parameter("newest", slot)

	return id


func write(id: int, frame: Transform3D, streaks: Color, look: Color) -> void:
	if _claimed - id > MAX_PIECES:
		return

	var slot: int = id % MAX_PIECES

	multimesh.set_instance_transform(slot, frame)
	multimesh.set_instance_custom_data(slot, streaks)
	multimesh.set_instance_color(slot, look)


static func _nothing() -> Transform3D:
	return Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)


static func _make_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(
		[
			Vector3(-1.0, 0.0, 0.0),
			Vector3(1.0, 0.0, 0.0),
			Vector3(1.0, 0.0, 1.0),
			Vector3(-1.0, 0.0, 1.0),
		]
	)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return mesh


static func _make_streaks() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.65
	noise.frequency = 0.17
	noise.seed = 5

	var image: Image = Image.create_empty(STREAK_SIZE, 4, false, Image.FORMAT_R8)

	for x in range(STREAK_SIZE):
		var around: float = TAU * float(x) / float(STREAK_SIZE)
		var ring := Vector2(cos(around), sin(around)) * float(STREAK_SIZE) / TAU
		var shade: float = clampf(0.5 + noise.get_noise_2dv(ring) * 1.1, 0.0, 1.0)

		for y in range(4):
			image.set_pixel(x, y, Color(shade, 0.0, 0.0))

	image.generate_mipmaps()

	return ImageTexture.create_from_image(image)


static func _make_grain() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2
	noise.frequency = 0.16

	noise.seed = 17
	var stones: PackedByteArray = noise \
			.get_seamless_image(GRAIN_SIZE, GRAIN_SIZE, 0, true) \
			.get_data()

	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 3
	noise.frequency = 0.022

	noise.seed = 29
	var blotches: PackedByteArray = noise.get_seamless_image(GRAIN_SIZE, GRAIN_SIZE).get_data()

	var data := PackedByteArray()
	data.resize(GRAIN_SIZE * GRAIN_SIZE * 2)

	for i in range(GRAIN_SIZE * GRAIN_SIZE):
		data[i * 2] = stones[i]
		data[i * 2 + 1] = blotches[i]

	var image: Image = Image.create_from_data(GRAIN_SIZE, GRAIN_SIZE, false, Image.FORMAT_RG8, data)
	image.generate_mipmaps()

	return ImageTexture.create_from_image(image)
