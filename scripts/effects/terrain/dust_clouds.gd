class_name DustClouds
extends MultiMeshInstance3D

const SHADER: Shader = preload("res://shaders/effects/terrain/dust.gdshader")

const MAX_PUFFS: int = 600
const LIFE_SCALE: float = 1.5
const SCAN_BACK_M: float = 44.0

const MAX_KINDS: int = 8

const NOISE_SIZE: int = 256

const REACH_M: float = 20.0
const BOUNDS_INTERVAL_S: float = 0.25

const WARM_UP_S: float = 0.5
const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)

static var _noise: ImageTexture
static var _puff_mesh: ArrayMesh

var obstacles: TireSmokeObstacles
var flow: TireSmokeFlow = TireSmokeFlow.new(MAX_PUFFS)

var _sun: DirectionalLight3D
var _material: ShaderMaterial = ShaderMaterial.new()

var _styles: Array[SprayStyle] = []
var _colors: PackedColorArray = PackedColorArray()
var _rises: PackedFloat32Array = PackedFloat32Array()

var _born_at: PackedVector3Array = PackedVector3Array()
var _dies_s: PackedFloat32Array = PackedFloat32Array()

var _next: int = 0

var _clock_s: float = 0.0
var _empty_s: float = WARM_UP_S
var _since_bounds_s: float = 0.0

var _bounds: AABB = AABB()


func _init(vehicle: Vehicle) -> void:
	name = "DustClouds"
	top_level = true
	custom_aabb = EVERYWHERE
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	obstacles = TireSmokeObstacles.new(vehicle)

	_colors.resize(MAX_KINDS)
	_rises.resize(MAX_KINDS)

	_born_at.resize(MAX_PUFFS)
	_dies_s.resize(MAX_PUFFS)


func _ready() -> void:
	global_transform = Transform3D.IDENTITY

	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.use_colors = true
	puffs.mesh = _shared_mesh()
	puffs.instance_count = MAX_PUFFS

	var nothing := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for i in range(MAX_PUFFS):
		puffs.set_instance_transform(i, nothing)
		puffs.set_instance_color(i, Color(0.0, 0.0, 0.0, 1.0))

	multimesh = puffs

	if _noise == null:
		_noise = _make_noise()

	_material.shader = SHADER
	_material.render_priority = 1
	_material.set_shader_parameter("noise_tex", _noise)

	material_override = _material

	var suns: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		_sun = suns[0]


func _process(_delta: float) -> void:
	if not visible:
		return

	var ahead_s: float = (
		Engine.get_physics_interpolation_fraction() / float(Engine.physics_ticks_per_second)
	)

	_material.set_shader_parameter("dust_time", _clock_s + ahead_s)
	obstacles.send(_material)

	if is_instance_valid(_sun):
		_material.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())


func advance(delta: float) -> void:
	_clock_s += delta


func settle(delta: float) -> void:
	_since_bounds_s += delta
	if _since_bounds_s >= BOUNDS_INTERVAL_S:
		_since_bounds_s = 0.0
		_shrink_bounds()

	visible = _clock_s < _empty_s
	if visible:
		var newest: Vector3 = _born_at[wrapi(_next - 1, 0, MAX_PUFFS)]
		var near := AABB(newest - Vector3.ONE * SCAN_BACK_M, Vector3.ONE * SCAN_BACK_M * 2.0)

		obstacles.update(delta, _bounds.intersection(near))
		flow.step(_clock_s, obstacles, multimesh)


func add(
	style: SprayStyle,
	at: Vector3,
	velocity: Vector3,
	wind: Vector3,
	floor_y: float,
	size_m: float,
	growth_m: float,
	life_s: float,
	opacity: float,
	back_s: float,
) -> void:
	life_s *= LIFE_SCALE

	var kind: int = _kind_of(style)
	var born_s: float = _clock_s - back_s

	var data := Basis(velocity, Vector3(born_s, floor_y, life_s), Vector3(wind.x, wind.z, size_m))
	var custom := Color(opacity, growth_m, float(kind) + randf() * 0.98, 0.0)

	multimesh.set_instance_transform(_next, Transform3D(data, at))
	multimesh.set_instance_custom_data(_next, custom)
	multimesh.set_instance_color(_next, Color(0.0, 0.0, 0.0, 1.0))

	flow.add(_next, at, velocity, wind, born_s, life_s, floor_y, size_m, custom, _rises[kind])

	_born_at[_next] = at
	_dies_s[_next] = born_s + life_s
	_next = (_next + 1) % MAX_PUFFS

	if _clock_s >= _empty_s:
		_bounds = AABB(at, Vector3.ZERO)
	else:
		_bounds = _bounds.expand(at)

	_empty_s = maxf(_empty_s, born_s + life_s)
	custom_aabb = _bounds.grow(REACH_M)


func _kind_of(style: SprayStyle) -> int:
	var kind: int = _styles.find(style)
	if kind >= 0:
		return kind

	kind = mini(_styles.size(), MAX_KINDS - 1)
	if _styles.size() < MAX_KINDS:
		_styles.append(style)

	_colors[kind] = style.dust_color
	_rises[kind] = style.dust_rise_mps

	_material.set_shader_parameter("dust_colors", _colors)
	_material.set_shader_parameter("dust_rises", _rises)

	return kind


func _shrink_bounds() -> void:
	var found: bool = false

	for i in range(MAX_PUFFS):
		if _dies_s[i] <= _clock_s:
			continue

		if found:
			_bounds = _bounds.expand(_born_at[i])
		else:
			_bounds = AABB(_born_at[i], Vector3.ZERO)
			found = true

	if found:
		custom_aabb = _bounds.grow(REACH_M)


static func _shared_mesh() -> ArrayMesh:
	if _puff_mesh != null:
		return _puff_mesh

	var points := PackedVector3Array()
	var corners: int = 8
	var reach: float = 1.0 / cos(PI / corners)

	for i in range(1, corners - 1):
		for k in [0, i, i + 1]:
			var angle: float = TAU * (float(k) + 0.5) / corners
			points.append(Vector3(cos(angle), sin(angle), 0.0) * reach)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points

	_puff_mesh = ArrayMesh.new()
	_puff_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return _puff_mesh


static func _make_noise() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.45
	noise.frequency = 0.018

	noise.seed = 7
	var lumps: PackedByteArray = noise \
			.get_seamless_image(NOISE_SIZE, NOISE_SIZE, 0, true) \
			.get_data()

	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.025

	noise.seed = 11
	var swirl_x: PackedByteArray = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()

	noise.seed = 23
	var swirl_y: PackedByteArray = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()

	var data := PackedByteArray()
	data.resize(NOISE_SIZE * NOISE_SIZE * 3)

	for i in range(NOISE_SIZE * NOISE_SIZE):
		data[i * 3] = lumps[i]
		data[i * 3 + 1] = swirl_x[i]
		data[i * 3 + 2] = swirl_y[i]

	var image: Image = Image.create_from_data(
		NOISE_SIZE,
		NOISE_SIZE,
		false,
		Image.FORMAT_RGB8,
		data,
	)

	image.generate_mipmaps()

	return ImageTexture.create_from_image(image)
