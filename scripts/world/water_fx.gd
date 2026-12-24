@tool
class_name WaterFx
extends Node

const SURFACE: Shader = preload("res://shaders/world/water_surface.gdshader")
const WAVES: Shader = preload("res://shaders/world/water_waves.gdshader")

const RIPPLES: Shader = preload("res://shaders/world/water_ripples.gdshader")
const UNDERWATER: Shader = preload("res://shaders/world/water_underwater.gdshader")

const WIND: Vector2 = Vector2(0.8, 0.6)

const FFT_SIZE: int = 128

const TILE_M: Vector3 = Vector3(37.0, 11.0, 3.5)
const TILE_TURN: Vector3 = Vector3(0.0, -0.37, 0.61)

const SHORTEST_M: Vector3 = Vector3(2.2, 0.55, 0.11)
const LONGEST_M: Vector3 = Vector3(9.0, 2.2, 0.55)

const SLOPE_RMS: Vector3 = Vector3(0.05, 0.085, 0.1)
const ALIGNED: Vector3 = Vector3(6.0, 3.0, 1.0)

const RIPPLE_M: float = 36.0
const RIPPLE_PIXELS: int = 384

const STEP_S: float = 1.0 / 60.0
const LONGEST_STEP_S: float = 1.0 / 30.0

const MOST_SOURCES: int = 32
const MOST_HITS: int = 24

const SETTLE_S: float = 14.0
const FOLLOW: float = 0.2

const DEPTH_STEP_M: float = 0.045

const STALE_TICKS: int = 8
const STIR_FROM_MPS: float = 0.2
const STIR_TO_MPS: float = 1.5

const SEEN_M: float = 160.0
const FOLLOW_M: float = 30.0

const LENS_M: float = 0.5
const DIVING_M: float = 0.1

const SHAPE_PARAMETERS: Array[StringName] = [
	&"water_map",
	&"map_origin",
	&"map_size",
	&"map_level",
	&"strength",
	&"ruffle",
	&"patchy",
	&"flow_mps",
	&"ripple_scale",
	&"ripples",
	&"ripple_origin",
	&"ripple_drift",
	&"ripple_blend",
	&"absorption",
	&"water_up",
	&"water_down",
]

const ABSORPTION: Vector3 = Vector3(0.42, 0.09, 0.07)


class Source extends RefCounted:
	var at: Vector2
	var velocity: Vector2

	var depth: float = 0.0
	var angle: float = 0.0

	var half: Vector2 = Vector2.ONE
	var tick: int = 0

	var followed: Vector2
	var shown_depth: float = 0.0
	var placed: bool = false


static var _instance: WaterFx
static var _sources: Dictionary[int, Source] = { }

static var _hits: Array[Vector4] = []

var _wave_passes: Array[SubViewport] = []
var _wave_tiles: Array[SubViewport] = []
var _wave_start: ShaderMaterial

var _froth: NoiseTexture2D
var _gusts: NoiseTexture2D

var _buffers: Array[SubViewport] = []
var _steps: Array[ShaderMaterial] = []

var _front: int = 0

var _origin: Vector2 = Vector2.ZERO
var _drift: Vector2 = Vector2.ZERO

var _lag_s: float = 0.0
var _step_s: float = STEP_S
var _quiet_s: float = SETTLE_S + 1.0

var _time_s: float = 0.0

var _screen: MeshInstance3D
var _under: ShaderMaterial

var _lit: bool = false


static func attach(area: WaterArea) -> void:
	if not is_instance_valid(_instance):
		_sources.clear()
		_hits.clear()

		var root: Window = area.get_tree().root
		var old: Node = root.get_node_or_null(^"WaterFx")
		if old != null:
			root.remove_child(old)
			old.queue_free()

		_instance = WaterFx.new()
		root.add_child.call_deferred(_instance)

	area.cover(_instance._materials_for(area))
	_instance._lit = false


static func press(
	id: int,
	at: Vector2,
	velocity: Vector2,
	angle: float,
	half_size: Vector2,
	depth: float,
) -> void:
	var source: Source = _sources.get(id)
	if source == null:
		source = Source.new()
		_sources[id] = source

	source.at = at
	source.velocity = velocity
	source.angle = angle
	source.half = half_size
	source.depth = depth
	source.tick = Engine.get_physics_frames()


static func hit(at: Vector2, radius_m: float, depth_m: float) -> void:
	if _hits.size() < MOST_HITS * 2:
		_hits.append(Vector4(at.x, at.y, radius_m, depth_m))


func _init() -> void:
	name = "WaterFx"

	_build_waves()

	for i in range(2):
		var step := ShaderMaterial.new()
		step.shader = RIPPLES
		step.set_shader_parameter("size_m", RIPPLE_M)
		step.set_shader_parameter("pixels", float(RIPPLE_PIXELS))

		_steps.append(step)
		_buffers.append(_buffer(Vector2i(RIPPLE_PIXELS, RIPPLE_PIXELS), step))

	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	cells.frequency = 0.05
	cells.fractal_octaves = 3

	_froth = NoiseTexture2D.new()
	_froth.width = 256
	_froth.height = 256
	_froth.seamless = true
	_froth.noise = cells

	var smooth := FastNoiseLite.new()
	smooth.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	smooth.frequency = 0.02
	smooth.fractal_octaves = 2

	_gusts = NoiseTexture2D.new()
	_gusts.width = 256
	_gusts.height = 256
	_gusts.seamless = true
	_gusts.noise = smooth

	_build_underwater()


func _process(delta: float) -> void:
	var editing: bool = Engine.is_editor_hint()
	var camera: Camera3D = _camera()
	if camera == null or WaterArea.areas.is_empty():
		_run_waves(false)
		_screen.visible = false

		return

	if not editing:
		_dive(camera)

	if not _lit or (editing and Engine.get_process_frames() % 60 == 0):
		_light(camera)

	var focus: Vector3 = camera.global_position
	var followed: Variant = camera.get(&"target_vehicle")
	if followed is Node3D and (followed as Node3D).global_position.distance_to(focus) < FOLLOW_M:
		focus = (followed as Node3D).global_position

	var spot := Vector2(focus.x, focus.z)
	for area in WaterArea.areas:
		area.follow(spot)

	var seen: bool = editing or WaterArea.is_near(camera.global_position, SEEN_M)
	_run_waves(seen)

	if not seen:
		_sources.clear()
		_hits.clear()

		return

	_time_s = fmod(_time_s + delta, 3600.0)
	_wave_start.set_shader_parameter("time", _time_s)
	if editing:
		return

	WaterArea.level_at(focus)
	var flow := Vector2(WaterArea.flow_found.x, WaterArea.flow_found.z)
	_drift += flow * delta

	_quiet_s = 0.0 if not (_sources.is_empty() and _hits.is_empty()) else _quiet_s + delta

	if _quiet_s > SETTLE_S:
		_lag_s = 0.0
	else:
		_lag_s += delta
		if _lag_s > 0.001:
			var dt: float = clampf(_lag_s, STEP_S, LONGEST_STEP_S)
			_step_ripples(spot, flow, dt)
			_lag_s = minf(_lag_s - dt, 0.0)

	var blend: float = clampf(1.0 + _lag_s / _step_s, 0.0, 1.0)

	for area in WaterArea.areas:
		for material in area.materials:
			material.set_shader_parameter("ripples", _buffers[_front].get_texture())
			material.set_shader_parameter("ripple_origin", _origin)
			material.set_shader_parameter("ripple_drift", _drift)
			material.set_shader_parameter("ripple_blend", blend)


func _materials_for(area: WaterArea) -> Array[ShaderMaterial]:
	var detail: Array[Vector3] = [
		Vector3(0.5, WaterArea.NEAR_M * 0.7, WaterArea.NEAR_M),
		Vector3(1.0, WaterArea.MIDDLE_M * 0.75, WaterArea.MIDDLE_M),
		Vector3(0.0, 1.0, 2.0),
	]
	var materials: Array[ShaderMaterial] = []

	for lod in detail:
		var material := ShaderMaterial.new()
		material.shader = SURFACE
		material.render_priority = -1

		material.set_shader_parameter("swell_map", _wave_tiles[0].get_texture())
		material.set_shader_parameter("waves", _wave_tiles[1].get_texture())
		material.set_shader_parameter("chop_map", _wave_tiles[2].get_texture())
		material.set_shader_parameter("gust_map", _gusts)
		material.set_shader_parameter("ripples", _buffers[0].get_texture())
		material.set_shader_parameter("froth_map", _froth)
		material.set_shader_parameter("tile_m", TILE_M)
		material.set_shader_parameter("tile_turn", TILE_TURN)
		material.set_shader_parameter("wind_to", WIND)
		material.set_shader_parameter("ripple_m", RIPPLE_M)
		material.set_shader_parameter("ripple_pixels", float(RIPPLE_PIXELS))

		material.set_shader_parameter("water_map", area.map)
		material.set_shader_parameter("map_origin", area.map_origin)
		material.set_shader_parameter("map_size", area.map_size)
		material.set_shader_parameter("map_level", area.map_level)

		material.set_shader_parameter("lod_snap", lod.x)
		material.set_shader_parameter("lod_morph", Vector2(lod.y, lod.z))

		if RenderingServer.get_current_rendering_method() == "gl_compatibility":
			material.set_shader_parameter("caustics", 0.55)

		materials.append(material)

	return materials


func _camera() -> Camera3D:
	if not Engine.is_editor_hint():
		return get_viewport().get_camera_3d()

	var editor: Object = Engine.get_singleton(&"EditorInterface")
	var view: SubViewport = editor.call(&"get_editor_viewport_3d", 0)

	return view.get_camera_3d()


func _buffer(pixels: Vector2i, material: ShaderMaterial) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = pixels
	viewport.disable_3d = true
	viewport.use_hdr_2d = true
	viewport.transparent_bg = true
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	var rect := ColorRect.new()
	rect.size = Vector2(pixels)
	rect.material = material

	viewport.add_child(rect)
	add_child(viewport)

	return viewport


func _build_underwater() -> void:
	_under = ShaderMaterial.new()
	_under.shader = UNDERWATER
	_under.render_priority = -2
	_under.set_shader_parameter("swell_map", _wave_tiles[0].get_texture())
	_under.set_shader_parameter("waves", _wave_tiles[1].get_texture())
	_under.set_shader_parameter("chop_map", _wave_tiles[2].get_texture())
	_under.set_shader_parameter("gust_map", _gusts)
	_under.set_shader_parameter("tile_m", TILE_M)
	_under.set_shader_parameter("tile_turn", TILE_TURN)
	_under.set_shader_parameter("wind_to", WIND)
	_under.set_shader_parameter("ripple_m", RIPPLE_M)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_under.set_shader_parameter("caustics", 1.5)

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)

	_screen = MeshInstance3D.new()
	_screen.mesh = quad
	_screen.material_override = _under
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.custom_aabb = AABB(Vector3.ONE * -100000.0, Vector3.ONE * 200000.0)
	_screen.visible = false

	add_child(_screen)


func _build_waves() -> void:
	_wave_start = _wave_pass(_spectrum(), 0)

	var atlas := Vector2i(FFT_SIZE * 3, FFT_SIZE)
	_wave_passes.append(_buffer(atlas, _wave_start))

	for stage: Vector3i in [Vector3i(0, 1, 16), Vector3i(0, 16, 8), Vector3i(1, 1, 16)]:
		var across: ShaderMaterial = _butterfly(stage.x == 1, stage.y, stage.z)
		_wave_passes.append(_buffer(atlas, across))

	var whole: Texture2D = _wave_passes[-1].get_texture()

	for cascade in range(3):
		var last: ShaderMaterial = _butterfly(true, 16, 8)
		last.set_shader_parameter("source", whole)
		last.set_shader_parameter("cascade", cascade)
		_wave_tiles.append(_buffer(Vector2i(FFT_SIZE, FFT_SIZE), last))

	_wave_passes.append_array(_wave_tiles)


func _butterfly(down: bool, done: int, radix: int) -> ShaderMaterial:
	var material: ShaderMaterial = _wave_pass(_wave_passes[-1].get_texture(), 1)
	material.set_shader_parameter("down", down)
	material.set_shader_parameter("done", done)
	material.set_shader_parameter("radix", radix)

	return material


func _wave_pass(source: Texture2D, job: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WAVES
	material.set_shader_parameter("source", source)
	material.set_shader_parameter("job", job)
	material.set_shader_parameter("tile_m", TILE_M)

	return material


func _run_waves(running: bool) -> void:
	for viewport in _wave_passes:
		viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if running else SubViewport.UPDATE_DISABLED
		)


func _spectrum() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11

	var data := PackedFloat32Array()
	data.resize(FFT_SIZE * FFT_SIZE * 3 * 4)

	for cascade in range(3):
		var waves := PackedVector2Array()
		waves.resize(FFT_SIZE * FFT_SIZE)

		var downwind: float = WIND.angle() + TILE_TURN[cascade]
		var energy: float = 0.0

		for y in range(FFT_SIZE):
			for x in range(FFT_SIZE):
				var n := Vector2i(x, y)
				if n.x >= int(FFT_SIZE / 2.0):
					n.x -= FFT_SIZE

				if n.y >= int(FFT_SIZE / 2.0):
					n.y -= FFT_SIZE

				var k: Vector2 = Vector2(n) * (TAU / TILE_M[cascade])
				var wavelength: float = TAU / maxf(k.length(), 0.001)
				if wavelength < SHORTEST_M[cascade] or wavelength >= LONGEST_M[cascade]:
					continue

				var along: float = pow(0.5 + 0.5 * cos(k.angle() - downwind), ALIGNED[cascade])
				var size: float = sqrt(along + 0.03) / k.length_squared()
				var wave := Vector2(rng.randfn(), rng.randfn()) * size

				waves[y * FFT_SIZE + x] = wave
				energy += wave.length_squared() * k.length_squared()

		var scale: float = SLOPE_RMS[cascade] / sqrt(2.0 * energy)

		for y in range(FFT_SIZE):
			for x in range(FFT_SIZE):
				var wave: Vector2 = waves[y * FFT_SIZE + x] * scale
				var opposite: Vector2 = waves[
					(FFT_SIZE - y) % FFT_SIZE * FFT_SIZE + (FFT_SIZE - x) % FFT_SIZE
				] * scale
				var i: int = (y * FFT_SIZE * 3 + cascade * FFT_SIZE + x) * 4

				data[i] = wave.x
				data[i + 1] = wave.y
				data[i + 2] = opposite.x
				data[i + 3] = -opposite.y

	var image := Image.create_from_data(
		FFT_SIZE * 3,
		FFT_SIZE,
		false,
		Image.FORMAT_RGBAF,
		data.to_byte_array(),
	)

	return ImageTexture.create_from_image(image)


func _step_ripples(focus: Vector2, flow: Vector2, dt: float) -> void:
	var cell: float = RIPPLE_M / float(RIPPLE_PIXELS)

	var corner: Vector2 = focus - _drift - Vector2.ONE * RIPPLE_M * 0.5
	var origin: Vector2 = (corner / cell).floor() * cell
	var shift: Vector2 = (origin - _origin) / RIPPLE_M
	_origin = origin

	var now := PackedVector4Array()
	var was := PackedVector4Array()
	var halves := PackedVector2Array()

	var tick: int = Engine.get_physics_frames()
	var head: float = flow.length_squared() / 19.62

	for id: int in _sources.keys():
		if now.size() >= MOST_SOURCES:
			break

		var source: Source = _sources[id]
		var depth: float = source.depth if tick - source.tick <= STALE_TICKS else 0.0
		if head > 0.0:
			var stirring: float = smoothstep(STIR_FROM_MPS, STIR_TO_MPS, source.velocity.length())
			depth = lerpf(minf(depth, head), depth, stirring)

		var target: Vector2 = source.at - _drift

		if not source.placed:
			source.followed = target

		var before: Vector2 = source.followed
		var after: Vector2 = before + (source.velocity - flow) * dt
		after = after.lerp(target, FOLLOW)

		if after.distance_to(target) > 1.0:
			after = target
			before = target

		var shown: float = move_toward(source.shown_depth, depth, DEPTH_STEP_M)

		now.append(Vector4(after.x, after.y, shown, source.angle))
		was.append(Vector4(before.x, before.y, source.shown_depth, source.angle))
		halves.append(source.half)

		source.followed = after
		source.shown_depth = shown
		source.placed = true

		if depth <= 0.0 and shown <= 0.0:
			_sources.erase(id)

	var struck := PackedVector4Array()
	while not _hits.is_empty() and struck.size() < MOST_HITS:
		var blow: Vector4 = _hits.pop_front()
		struck.append(Vector4(blow.x - _drift.x, blow.y - _drift.y, blow.z, blow.w))

	var count: int = now.size()
	var hits: int = struck.size()
	now.resize(MOST_SOURCES)
	was.resize(MOST_SOURCES)
	halves.resize(MOST_SOURCES)
	struck.resize(MOST_HITS)

	_front = 1 - _front

	var step: ShaderMaterial = _steps[_front]
	step.set_shader_parameter("previous", _buffers[1 - _front].get_texture())
	step.set_shader_parameter("origin", origin)
	step.set_shader_parameter("shift", shift)
	step.set_shader_parameter("dt", dt)
	step.set_shader_parameter("dt_before", _step_s)
	step.set_shader_parameter("count", count)
	step.set_shader_parameter("now", now)
	step.set_shader_parameter("was", was)
	step.set_shader_parameter("halves", halves)
	step.set_shader_parameter("hits", hits)
	step.set_shader_parameter("hit", struck)

	_step_s = dt
	_buffers[_front].render_target_update_mode = SubViewport.UPDATE_ONCE


func _light(camera: Camera3D) -> void:
	var environment: Environment = camera.get_world_3d().environment
	if environment == null or environment.sky == null:
		return

	var scene: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().root
	if scene == null:
		return

	var sky := environment.sky.sky_material as ShaderMaterial
	var suns: Array[Node] = scene.find_children("*", "DirectionalLight3D", true, false)

	var top := Color(0.2, 0.42, 0.76)
	var horizon := Color(0.7, 0.8, 0.92)

	var direction := Vector3(0.45, 0.46, 0.77)
	var sunlight := Vector3(2.0, 2.2, 2.45)

	if sky != null:
		top = sky.get_shader_parameter("top_color")
		horizon = sky.get_shader_parameter("horizon_color")

	if not suns.is_empty():
		var sun := suns[0] as DirectionalLight3D
		var colour: Color = sun.light_color.srgb_to_linear() * sun.light_energy

		direction = sun.global_basis.z.normalized()
		sunlight = Vector3(colour.r, colour.g, colour.b)

	for area in WaterArea.areas:
		for material in area.materials:
			material.set_shader_parameter("sky_top", top)
			material.set_shader_parameter("sky_horizon", horizon)
			material.set_shader_parameter("sun_direction", direction)
			material.set_shader_parameter("sun_light", sunlight)

	_under.set_shader_parameter("sun_direction", direction)
	_lit = true


func _dive(camera: Camera3D) -> void:
	var eye: Vector3 = camera.global_position
	var area: WaterArea = WaterArea.over(eye)
	var level: float = WaterArea.level_at(eye)

	var diving: bool = area != null and eye.y < level + DIVING_M
	for body in WaterArea.areas:
		for material in body.materials:
			material.set_shader_parameter("diving", diving)

	_screen.visible = area != null and eye.y < level + LENS_M and not area.materials.is_empty()
	if not _screen.visible:
		return

	for parameter in SHAPE_PARAMETERS:
		_under.set_shader_parameter(parameter, area.materials[0].get_shader_parameter(parameter))

	_under.set_shader_parameter("surface_y", level)
	_under.set_shader_parameter("near_m", camera.near)
