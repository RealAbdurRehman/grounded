class_name DustClouds
extends PuffCloud

const SHADER: Shader = preload("res://shaders/effects/terrain/dust.gdshader")

const MAX_PUFFS: int = 600
const LIFE_SCALE: float = 1.5
const SCAN_BACK_M: float = 44.0

const MAX_KINDS: int = 8

var _styles: Array[SprayStyle] = []
var _colors: PackedColorArray = PackedColorArray()
var _rises: PackedFloat32Array = PackedFloat32Array()


func _init(vehicle: RoadCar) -> void:
	super(vehicle, MAX_PUFFS, SHADER, &"dust_time")

	name = "DustClouds"

	_colors.resize(MAX_KINDS)
	_rises.resize(MAX_KINDS)


func settle(delta: float) -> void:
	if _tidy(delta):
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

	_place(Transform3D(data, at), custom)
	flow.add(_next, at, velocity, wind, born_s, life_s, floor_y, size_m, custom, _rises[kind])
	_remember(at, born_s, life_s)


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
