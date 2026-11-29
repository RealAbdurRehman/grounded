class_name CrashGrit
extends RefCounted

const SHADER: Shader = preload("res://shaders/effects/damage/crash_grit.gdshader")

const TEXTURE_SIZE: int = 256

const FOLDS_PER_M: float = 5.0
const SHARDS_PER_M: float = 12.0

const SHARD_SHARE: float = 0.55
const MEAN_HEIGHT: float = 0.2

static var _overlay: ShaderMaterial

var _fold_heights: FastNoiseLite = _cells(FOLDS_PER_M, FastNoiseLite.RETURN_DISTANCE2_SUB, 5)
var _fold_ids: FastNoiseLite = _cells(FOLDS_PER_M, FastNoiseLite.RETURN_CELL_VALUE, 5)

var _shard_heights: FastNoiseLite = _cells(SHARDS_PER_M, FastNoiseLite.RETURN_DISTANCE2_SUB, 9)
var _shard_ids: FastNoiseLite = _cells(SHARDS_PER_M, FastNoiseLite.RETURN_CELL_VALUE, 9)


func jag(point: Vector3) -> Vector3:
	return (
		_bend(_fold_heights, _fold_ids, point)
		+ _bend(_shard_heights, _shard_ids, point) * SHARD_SHARE
	)


static func overlay() -> ShaderMaterial:
	if _overlay == null:
		_overlay = ShaderMaterial.new()
		_overlay.shader = SHADER
		_overlay.render_priority = -1
		_overlay.set_shader_parameter(&"grit", _texture())

	return _overlay


static func _bend(heights: FastNoiseLite, ids: FastNoiseLite, point: Vector3) -> Vector3:
	var id: float = ids.get_noise_3dv(point)
	var way := Vector3(sin(id * 143.0), sin(id * 311.0), sin(id * 74.0))

	return way.normalized() * (heights.get_noise_3dv(point) + 1.0 - MEAN_HEIGHT)


static func _cells(
	per_m: float,
	kind: FastNoiseLite.CellularReturnType,
	seed_value: int,
) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE

	noise.cellular_return_type = kind
	noise.frequency = per_m
	noise.seed = seed_value

	return noise


static func _texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 4
	noise.frequency = 0.02

	noise.seed = 3
	var patches: PackedByteArray = noise.get_seamless_image(TEXTURE_SIZE, TEXTURE_SIZE).get_data()

	noise.frequency = 0.09
	noise.seed = 17
	var grain: PackedByteArray = noise.get_seamless_image(TEXTURE_SIZE, TEXTURE_SIZE).get_data()

	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB

	noise.frequency = 0.045
	var cracks: PackedByteArray = noise.get_seamless_image(TEXTURE_SIZE, TEXTURE_SIZE).get_data()

	var data := PackedByteArray()
	data.resize(TEXTURE_SIZE * TEXTURE_SIZE * 3)

	for i in range(TEXTURE_SIZE * TEXTURE_SIZE):
		data[i * 3] = patches[i]
		data[i * 3 + 1] = cracks[i]
		data[i * 3 + 2] = grain[i]

	var image: Image = Image.create_from_data(
		TEXTURE_SIZE,
		TEXTURE_SIZE,
		false,
		Image.FORMAT_RGB8,
		data,
	)

	image.generate_mipmaps()

	return ImageTexture.create_from_image(image)
