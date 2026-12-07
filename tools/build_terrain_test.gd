@tool
extends EditorScript

const DATA_DIR: String = "res://resources/terrain"
const ASSETS_PATH: String = DATA_DIR + "/terrain_assets.tres"
const WATER_MESH_PATH: String = DATA_DIR + "/river_water.res"
const GRASS_PROCESS_PATH: String = DATA_DIR + "/grass_process.tres"
const GRASS_FAR_PROCESS_PATH: String = DATA_DIR + "/grass_far_process.tres"
const GRASS_BLADES_PATH: String = DATA_DIR + "/grass_blades.res"
const GRASS_TUFTS_PATH: String = DATA_DIR + "/grass_tufts.res"
const TEXTURE_DIR: String = "res://assets/textures/terrain/"
const TERRAIN_SHADER: String = "res://shaders/world/terrain3d.gdshader"
const WATER_SCRIPT: String = "res://scripts/world/water_area.gd"
const GRASS_SHADER: String = "res://shaders/world/terrain_grass.gdshader"
const GRASS_PROCESS_SHADER: String = "res://shaders/world/terrain_grass_process.gdshader"
const PROP_SHADER: String = "res://shaders/world/faded_prop.gdshader"
const ROCK_SCENE: String = "res://assets/models/rocks/rock_moss_set_01/rock_moss_set_01_1k.gltf"
const ROCK_MESH_DIR: String = "res://assets/models/rocks/rock_moss_set_01/"
const TREE_DIR: String = "res://assets/models/trees/"
const PLANT_DIR: String = "res://assets/models/plants/"

const PARTICLES: String = "res://addons/terrain_3d/extras/particle_example/Terrain3DParticles.tscn"
const PARTICLE_PROCESS: String = "res://addons/terrain_3d/extras/particle_example/process_material.tres"

const ROAD_MANAGER: String = "res://addons/road-generator/nodes/road_manager.gd"
const ROAD_CONTAINER: String = "res://addons/road-generator/nodes/road_container.gd"
const ROAD_POINT: String = "res://addons/road-generator/nodes/road_point.gd"
const ROAD_SHADER: String = "res://shaders/world/road.gdshader"
const ROAD_MARKINGS: String = "res://addons/road-generator/resources/road_texture@2x.png"
const SURFACES: String = "res://assets/textures/surfaces/"

const TELEMETRY: String = "res://scenes/ui/telemetry.tscn"
const CAMERA_SCRIPT: String = "res://scripts/camera/camera.gd"
const SUN_SCRIPT: String = "res://scripts/world/sunlight.gd"
const TRAFFIC_SCRIPT: String = "res://scripts/ai/traffic.gd"
const VEHICLE: String = "res://scenes/vehicles/jeep/wrangler.tscn"

const SIZE: int = 512
const FOLIAGE: bool = true
const WALL_FROM: float = 185.0
const WALL_TO: float = 256.0
const MAX_SLOPE: float = 0.26
const MAX_SAG_M: float = 0.065
const HALF: int = SIZE / 2
const REGION_SIZE: int = 256

const GRASS: int = 0
const GRASS_GREEN: int = 1
const DIRT: int = 2
const GRAVEL: int = 3
const MUD: int = 4
const SAND: int = 5
const ROCK: int = 6
const CONCRETE: int = 7
const SNOW: int = 8
const ICE: int = 9
const TEXTURE_COUNT: int = 10

const TEXTURES: Array[Dictionary] = [
	{ "name": "Grass", "file": "grass", "uv": 0.1, "color": Color(0.86, 0.9, 0.74), "detile": 0.15 },
	{ "name": "Grass Green", "file": "grass_green", "uv": 0.12, "color": Color(0.8, 0.86, 0.72), "detile": 0.15 },
	{ "name": "Dirt", "file": "dirt", "uv": 0.16, "color": Color(1.0, 0.96, 0.9), "detile": 0.2 },
	{ "name": "Gravel", "file": "gravel", "uv": 0.2, "color": Color(0.92, 0.92, 0.9), "detile": 0.2 },
	{ "name": "Mud", "file": "mud", "uv": 0.15, "color": Color(1.0, 0.9, 0.78), "detile": 0.2 },
	{ "name": "Sand", "file": "sand", "uv": 0.12, "color": Color(1.0, 0.97, 0.92), "detile": 0.15 },
	{ "name": "Rock", "file": "rock", "uv": 0.06, "color": Color(0.56, 0.54, 0.5), "detile": 0.1 },
	{ "name": "Concrete", "file": "concrete", "uv": 0.22, "color": Color(1.0, 1.0, 1.0), "detile": 0.1 },
	{ "name": "Snow", "file": "snow", "uv": 0.1, "color": Color(1.35, 1.38, 1.45), "detile": 0.15 },
	{ "name": "Ice", "file": "ice", "uv": 0.08, "color": Color(1.0, 1.0, 1.0), "detile": 0.1 },
]

const BOG: Vector2 = Vector2(108, 24)
const DUNES: Vector2 = Vector2(-105, 125)
const HILL: Vector2 = Vector2(112, -132)
const SKIDPAN: Vector2 = Vector2(12, 5)
const SKIDPAN_R: float = 36.0
const SKIDPAN_APRON_M: float = 22.0
const POND: Vector2 = Vector2(-88, 6)
const POND_R: float = 18.0
const POND_APRON_M: float = 16.0

const RIVER: Array[Vector2] = [
	Vector2(-280, 172), Vector2(-210, 184), Vector2(-150, 176), Vector2(-90, 186),
	Vector2(-30, 178), Vector2(30, 188), Vector2(95, 176), Vector2(150, 186),
	Vector2(210, 172), Vector2(280, 180),
]
const WATER_DEPTH_M: float = 0.38
const WATER_LEAST_HALF_M: float = 5.0
const WATER_MOST_HALF_M: float = 22.0
const RIVER_FLAT_WEST_X: float = -145.0
const RIVER_FLAT_EAST_X: float = 120.0

const ASPHALT: Dictionary = {
	"half": 4.75, "grade": 0.1, "smooth": 34, "closed": true, "point_m": 16.0,
	"points": [
		Vector2(-98, -42), Vector2(-130, -36), Vector2(-154, -12), Vector2(-152, 20),
		Vector2(-126, 44), Vector2(-96, 52), Vector2(-64, 64), Vector2(-22, 84),
		Vector2(18, 92), Vector2(58, 104), Vector2(100, 98), Vector2(130, 86),
		Vector2(152, 50), Vector2(155, 12), Vector2(150, -22), Vector2(128, -52),
		Vector2(92, -66), Vector2(48, -68), Vector2(5, -66), Vector2(-38, -56),
		Vector2(-66, -48),
	],
}

const ROADS: Array[Dictionary] = [
	{
		"name": "StageLink", "texture": GRAVEL, "half": 3.0, "grade": 0.12, "smooth": 12, "closed": false,
		"points": [Vector2(48, -68), Vector2(46, -84), Vector2(44, -96), Vector2(42, -108)],
	},
	{
		"name": "RallyStage", "texture": GRAVEL, "half": 3.4, "grade": 0.12, "smooth": 30, "closed": true,
		"points": [
			Vector2(60, -108), Vector2(10, -108), Vector2(-40, -108), Vector2(-90, -108),
			Vector2(-125, -108), Vector2(-141, -114), Vector2(-147, -130), Vector2(-141, -146),
			Vector2(-125, -152), Vector2(-80, -152), Vector2(-30, -152), Vector2(20, -152),
			Vector2(70, -152), Vector2(98, -152), Vector2(114, -146), Vector2(120, -130),
			Vector2(114, -114), Vector2(98, -108),
		],
		"jumps": [
			{ "at": Vector2(-5, -108), "rise": 0.4, "half": 9.0 },
			{ "at": Vector2(-52, -108), "rise": 0.55, "half": 10.0 },
			{ "at": Vector2(-85, -108), "rise": 0.4, "half": 10.0 },
			{ "at": Vector2(30, -152), "rise": 0.6, "half": 10.0 },
		],
		"whoops": [
			{ "from": Vector2(-100, -152), "to": Vector2(-35, -152), "amp": 0.35, "wave": 15.0 },
		],
		"berms": [
			{ "at": Vector2(-147, -130), "len": 56.0, "slope": 0.2 },
			{ "at": Vector2(120, -130), "len": 56.0, "slope": 0.2 },
		],
	},
	{
		"name": "BogTrack", "texture": DIRT, "half": 2.4, "grade": 0.14, "smooth": 12, "closed": false,
		"points": [
			Vector2(102, 96), Vector2(106, 76), Vector2(118, 56), Vector2(120, 34),
			Vector2(108, 16), Vector2(92, 22), Vector2(90, 44), Vector2(104, 62),
			Vector2(122, 76), Vector2(128, 86),
		],
	},
	{
		"name": "DuneTrack", "texture": SAND, "half": 2.6, "grade": 0.14, "smooth": 12, "closed": false,
		"points": [
			Vector2(-72, 66), Vector2(-90, 86), Vector2(-122, 96), Vector2(-148, 116),
			Vector2(-136, 140), Vector2(-106, 148), Vector2(-82, 134), Vector2(-84, 108),
			Vector2(-70, 88), Vector2(-48, 86), Vector2(-30, 86),
		],
	},
]

const SPAWN_INDEX: int = 15

const TREES: Array[Dictionary] = [
	{ "scene": "spruce_a", "scale": Vector2(1.5, 2.3), "radius": 0.22, "conifer": true },
	{ "scene": "spruce_b", "scale": Vector2(1.5, 2.2), "radius": 0.2, "conifer": true },
	{ "scene": "pine_a", "scale": Vector2(2.2, 3.2), "radius": 0.14, "conifer": true },
	{ "scene": "ash_a", "scale": Vector2(0.95, 1.35), "radius": 0.2, "conifer": false },
	{ "scene": "ash_b", "scale": Vector2(1.0, 1.4), "radius": 0.18, "conifer": false },
]
const BUSH_IDS: Array[int] = [5, 6]
const FERN_ID: int = 7
const SORREL_ID: int = 8
const STONE_ID: int = 9

const ROCK_TRIES_M: float = 18.0
const MOST_ROCKS: int = 60
const ROCK_ROAD_GAP_M: float = 4.0
const ROCK_TRIANGLES: int = 2500
const STONE_TRIANGLES: int = 300
const FERN_TRIANGLES: int = 800
const ROCK_FADE_M: Vector2 = Vector2(370.0, 405.0)
const ROCK_RANGE_M: float = 415.0

const TREE_RANGES: Array = [75.0, 330.0]
const BUSH_RANGES: Array = [60.0, 150.0]
const FERN_RANGE_M: float = 70.0
const FERN_FADE_M: Vector2 = Vector2(36.0, 44.0)
const SORREL_RANGE_M: float = 62.0
const SORREL_FADE_M: Vector2 = Vector2(30.0, 36.0)
const STONE_RANGE_M: float = 70.0
const STONE_FADE_M: Vector2 = Vector2(36.0, 44.0)

const TRAFFIC_CARS: int = 3

const GRASS_LAYERS: Array[Dictionary] = [
	{
		"name": "Grass", "process": GRASS_PROCESS_PATH, "mesh": GRASS_BLADES_PATH,
		"blades": 7, "segments": 3, "width": 0.016, "spread": 0.06,
		"spacing": 0.3, "cell": 14.0, "grid": 3, "min_dist": 0.0, "fade": 0.85,
	},
	{
		"name": "GrassFar", "process": GRASS_FAR_PROCESS_PATH, "mesh": GRASS_TUFTS_PATH,
		"blades": 4, "segments": 1, "width": 0.05, "spread": 0.09,
		"spacing": 0.5, "cell": 20.0, "grid": 5, "min_dist": 18.0, "fade": 0.6,
	},
]
const GRASS_DENSITY: Dictionary = { GRASS: 0.55, GRASS_GREEN: 1.0 }
const GRASS_HEIGHT: Dictionary = { GRASS: 0.62, GRASS_GREEN: 1.0 }
const TREE_DENSITY: float = 0.4
const TREE_ROAD_GAP_M: float = 20.0

var _root: Node3D
var _height := PackedFloat32Array()
var _wet := PackedFloat32Array()
var _bad := PackedFloat32Array()
var _dune := PackedFloat32Array()
var _road_mask := PackedFloat32Array()
var _road_texture := PackedByteArray()
var _drive := PackedByteArray()
var _pad_skid := PackedFloat32Array()
var _pad_pond := PackedFloat32Array()
var _cap := PackedFloat32Array()
var _asphalt_d := PackedFloat32Array()
var _river_d := PackedFloat32Array()
var _river_line := PackedVector2Array()
var _river_level := PackedFloat32Array()
var _asphalt_line := PackedVector2Array()
var _asphalt_profile := PackedFloat32Array()
var _weights: Array[PackedFloat32Array] = []
var _rng := RandomNumberGenerator.new()
var _trunk_shapes: Dictionary = {}


func _run() -> void:
	_root = EditorInterface.get_edited_scene_root() as Node3D
	if _root == null:
		push_error("Open a scene with a Node3D root first.")
		return

	var started: int = Time.get_ticks_msec()
	_rng.seed = 7

	for old in ["Telemetry", "Camera", "Environment", "Vehicle", "Terrain3D", "Rocks", "TreeTrunks", "River", "Roads", "Traffic", "Props"]:
		var node: Node = _root.get_node_or_null(old)
		if node != null:
			_root.remove_child(node)
			node.queue_free()

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))

	_shape_land()
	_flatten_pads()
	_smooth_for_driving()
	_carve_river()
	_carve_asphalt()
	for road in ROADS:
		_carve_road(road)
	_smooth_for_driving()
	_paint()
	_report_paint()

	var asphalt: Node = _add_roads()
	_flatten_under(asphalt)
	_report_drive("Final")

	var terrain: Terrain3D = _make_terrain()
	_place_rocks(terrain)
	if FOLIAGE:
		_place_plants(terrain)
		_add_grass(terrain)
	_add_water()
	_add_props()
	_add_scene_nodes(terrain)

	EditorInterface.mark_scene_as_unsaved()
	EditorInterface.save_scene()
	print("Terrain test map built in %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))


func _noise(seed_value: int, period_m: float, octaves: int, kind: int = FastNoiseLite.FRACTAL_FBM) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed_value
	noise.frequency = 1.0 / period_m
	noise.fractal_type = kind
	noise.fractal_octaves = octaves

	return noise


func _bump(at: Vector2, center: Vector2, radius: float) -> float:
	return exp(-at.distance_squared_to(center) / (radius * radius))


func _zone(at: Vector2, center: Vector2, inner: float, outer: float) -> float:
	return 1.0 - smoothstep(inner, outer, at.distance_to(center))


func _shape_land() -> void:
	var hills: FastNoiseLite = _noise(11, 190.0, 3)
	var detail: FastNoiseLite = _noise(12, 60.0, 2)
	var ridges: FastNoiseLite = _noise(14, 90.0, 3, FastNoiseLite.FRACTAL_RIDGED)
	var crags: FastNoiseLite = _noise(15, 40.0, 2, FastNoiseLite.FRACTAL_RIDGED)
	var warp: FastNoiseLite = _noise(16, 60.0, 2)
	var pools: FastNoiseLite = _noise(19, 26.0, 2)
	var dune_wave: FastNoiseLite = _noise(20, 60.0, 2)

	_height.resize(SIZE * SIZE)
	_wet.resize(SIZE * SIZE)
	_bad.resize(SIZE * SIZE)
	_dune.resize(SIZE * SIZE)
	_drive.resize(SIZE * SIZE)

	for j in SIZE:
		for i in SIZE:
			var v: int = j * SIZE + i
			var at := Vector2(i - HALF, j - HALF)
			var warped: Vector2 = at + Vector2(warp.get_noise_2dv(at), warp.get_noise_2dv(at + Vector2(311, 97))) * 18.0

			var wet: float = _zone(warped, BOG, 22.0, 44.0)
			var bad: float = _zone(warped, HILL, 30.0, 70.0)
			var dune: float = _zone(warped, DUNES, 34.0, 66.0)
			_wet[v] = wet
			_bad[v] = bad
			_dune[v] = dune

			var calm: float = 1.0 - 0.8 * maxf(wet, dune)
			var flat: float = maxf(
				_zone(at, SKIDPAN, SKIDPAN_R + 8.0, SKIDPAN_R + 60.0),
				_zone(at, POND, POND_R + 6.0, POND_R + 44.0),
			)

			var h: float = 5.0 * hills.get_noise_2dv(at) + 0.9 * calm * detail.get_noise_2dv(at)
			h *= 1.0 - 0.9 * flat

			h += 11.0 * _bump(at, HILL, 55.0)
			h += 6.0 * _bump(at, Vector2(30, -62), 34.0)
			h -= 4.0 * _bump(at, Vector2(-10, 92), 40.0)
			h -= 2.0 * _bump(at, BOG, 34.0)

			h -= 0.2 * wet * smoothstep(0.15, 0.45, pools.get_noise_2dv(at))

			var wave: float = sin((warped.x * 0.6 + warped.y * 0.8) / 80.0 * TAU + 1.5 * dune_wave.get_noise_2dv(at))
			h += 3.2 * dune * (0.55 + 0.45 * wave)

			var wall: float = _wall(at)
			var high: float = smoothstep(9.0, 16.0, h) * smoothstep(0.02, 0.3, wall)
			h += 1.2 * high * (crags.get_noise_2dv(at) + 0.3)

			h += wall * (28.0 + 16.0 * ridges.get_noise_2dv(at))

			_height[v] = h
			_drive[v] = 1 if wall < 0.02 else 0


func _flatten_pads() -> void:
	_pad_skid.resize(SIZE * SIZE)
	_pad_pond.resize(SIZE * SIZE)
	_flatten_pad(SKIDPAN, SKIDPAN_R, SKIDPAN_APRON_M, false)
	_flatten_pad(POND, POND_R, POND_APRON_M, true)


func _flatten_pad(center: Vector2, radius: float, apron: float, pond: bool) -> void:
	var level: float = _smooth_height_at(center)
	var reach: int = ceili(radius + apron)
	var ci: int = int(round(center.x)) + HALF
	var cj: int = int(round(center.y)) + HALF

	for j in range(maxi(cj - reach, 0), mini(cj + reach + 1, SIZE)):
		for i in range(maxi(ci - reach, 0), mini(ci + reach + 1, SIZE)):
			var at := Vector2(i - HALF, j - HALF)
			var d: float = at.distance_to(center)
			var t: float = 1.0 - smoothstep(radius, radius + apron, d)
			if t <= 0.0:
				continue

			var v: int = j * SIZE + i
			_height[v] = lerpf(_height[v], level, t)

			var inside: float = 1.0 - smoothstep(radius - 1.5, radius + 0.5, d)
			if pond:
				_pad_pond[v] = maxf(_pad_pond[v], inside)
			else:
				_pad_skid[v] = maxf(_pad_skid[v], inside)


func _wall(at: Vector2) -> float:
	var edge: float = maxf(absf(at.x), absf(at.y)) * 0.7 + at.length() * 0.3

	return pow(smoothstep(WALL_FROM, WALL_TO, edge), 1.5)


func _smooth_for_driving() -> void:
	_ensure_road_arrays()

	var allowed: int = SIZE * SIZE / 2000

	for pass_index in 40:
		var soft: PackedFloat32Array = _blurred(_height, 3)
		var need := PackedFloat32Array()
		need.resize(SIZE * SIZE)
		var broken: int = 0

		for j in range(2, SIZE - 2):
			for i in range(2, SIZE - 2):
				var v: int = j * SIZE + i
				if _drive[v] == 0 or _road_mask[v] > 0.05 or _pad_skid[v] > 0.5 or _pad_pond[v] > 0.5:
					continue

				var h: float = _height[v]
				var slope: float = Vector2((_height[v + 1] - _height[v - 1]) * 0.5, (_height[v + SIZE] - _height[v - SIZE]) * 0.5).length()
				var sag_x: float = 0.5 * (_height[v - 2] + _height[v + 2]) - h
				var sag_y: float = 0.5 * (_height[v - 2 * SIZE] + _height[v + 2 * SIZE]) - h
				var excess: float = maxf(maxf(absf(sag_x), absf(sag_y)) / MAX_SAG_M, slope / MAX_SLOPE)
				if excess > 1.0:
					need[v] = 1.0
					broken += 1

		if broken <= allowed:
			print("Drive smoothing: stopped after %d passes with %d cells over the limits" % [pass_index, broken])
			return

		var spread: PackedFloat32Array = _blurred(need, 3)
		for v in SIZE * SIZE:
			if _drive[v] == 0 or _road_mask[v] > 0.05 or _pad_skid[v] > 0.5 or _pad_pond[v] > 0.5:
				continue

			var w: float = minf(spread[v] * 3.0, 1.0)
			if w > 0.0:
				_height[v] = lerpf(_height[v], soft[v], w * 0.8)

	print("Drive smoothing: used all passes")


func _report_drive(label: String) -> void:
	var slopes := PackedFloat32Array()
	var sags := PackedFloat32Array()
	var near_road: PackedFloat32Array = _blurred(_road_mask, 6)
	var over: Array[int] = [0, 0, 0, 0]
	var deck: int = 0

	for j in range(2, SIZE - 2):
		for i in range(2, SIZE - 2):
			var v: int = j * SIZE + i
			if _drive[v] == 0:
				continue
			if _asphalt_d[v] < 6.5:
				deck += 1
				continue

			var h: float = _height[v]
			var slope: float = Vector2((_height[v + 1] - _height[v - 1]) * 0.5, (_height[v + SIZE] - _height[v - SIZE]) * 0.5).length()
			var sag: float = maxf(
				absf(0.5 * (_height[v - 2] + _height[v + 2]) - h),
				absf(0.5 * (_height[v - 2 * SIZE] + _height[v + 2 * SIZE]) - h),
			)
			slopes.append(slope)
			sags.append(sag)

			if slope > 0.3 or sag > 0.08:
				if _road_mask[v] > 0.05:
					over[0] += 1
				elif near_road[v] > 0.01:
					over[1] += 1
				elif _river_d[v] < 34.0:
					over[2] += 1
				else:
					over[3] += 1

	slopes.sort()
	sags.sort()
	var n: int = slopes.size()
	print(
		"%s: %d drivable cells (%d under the asphalt left out); slope p50 %.3f p90 %.3f p99 %.3f max %.3f; 4 m sag p50 %.3f p90 %.3f p99 %.3f max %.3f; cells over the limits: tracks %d, beside roads %d, river %d, elsewhere %d (%.2f%%)" % [
			label, n, deck,
			slopes[n / 2], slopes[int(n * 0.9)], slopes[int(n * 0.99)], slopes[n - 1],
			sags[n / 2], sags[int(n * 0.9)], sags[int(n * 0.99)], sags[n - 1],
			over[0], over[1], over[2], over[3],
			100.0 * (over[0] + over[1] + over[2] + over[3]) / n,
		],
	)


func _smooth_height_at(at: Vector2) -> float:
	var f := Vector2(at.x + HALF, at.y + HALF)
	var i: int = clampi(int(floor(f.x)), 0, SIZE - 2)
	var j: int = clampi(int(floor(f.y)), 0, SIZE - 2)
	var u: float = clampf(f.x - i, 0.0, 1.0)
	var v: float = clampf(f.y - j, 0.0, 1.0)

	var a: float = lerpf(_height[j * SIZE + i], _height[j * SIZE + i + 1], u)
	var b: float = lerpf(_height[(j + 1) * SIZE + i], _height[(j + 1) * SIZE + i + 1], u)

	return lerpf(a, b, v)


func _spline(points: Array, closed: bool, step_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count: int = points.size()
	var spans: int = count if closed else count - 1

	for k in spans:
		var p0: Vector2 = points[(k - 1 + count) % count] if closed or k > 0 else points[0]
		var p1: Vector2 = points[k]
		var p2: Vector2 = points[(k + 1) % count]
		var p3: Vector2 = points[(k + 2) % count] if closed or k + 2 < count else points[count - 1]

		var steps: int = maxi(int(p1.distance_to(p2) / step_m), 1)
		for s in steps:
			var t: float = float(s) / steps
			var t2: float = t * t
			var t3: float = t2 * t
			out.append(
				0.5 * (
					2.0 * p1
					+ (p2 - p0) * t
					+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3
				)
			)

	if not closed:
		out.append(points[count - 1])

	return out


func _profile(line: PackedVector2Array, closed: bool, window: int, grade: float, step_m: float, sink: float) -> PackedFloat32Array:
	var raw := PackedFloat32Array()
	raw.resize(line.size())
	for k in line.size():
		raw[k] = _smooth_height_at(line[k]) - sink

	var count: int = line.size()
	var smooth := PackedFloat32Array()
	smooth.resize(count)

	for k in count:
		var total: float = 0.0
		var weight: float = 0.0
		for o in range(-window, window + 1):
			var at: int = k + o
			if closed:
				at = (at + count) % count
			elif at < 0 or at >= count:
				continue

			var w: float = 1.0 - absf(float(o)) / (window + 1)
			total += raw[at] * w
			weight += w
		smooth[k] = total / weight

	if not closed:
		smooth[0] = raw[0]
		smooth[count - 1] = raw[count - 1]

	var rise: float = grade * step_m
	for pass_index in 3:
		for k in range(1, count):
			smooth[k] = clampf(smooth[k], smooth[k - 1] - rise, smooth[k - 1] + rise)
		for k in range(count - 2, -1, -1):
			smooth[k] = clampf(smooth[k], smooth[k + 1] - rise, smooth[k + 1] + rise)
		if closed:
			smooth[0] = clampf(smooth[0], smooth[count - 1] - rise, smooth[count - 1] + rise)

	return smooth


func _nearest(line: PackedVector2Array, reach: float, stride: int = 1) -> Dictionary:
	var best_d := PackedFloat32Array()
	var best_k := PackedInt32Array()
	best_d.resize(SIZE * SIZE)
	best_d.fill(INF)
	best_k.resize(SIZE * SIZE)

	var r: int = ceili(reach)

	for k in range(0, line.size(), stride):
		var p: Vector2 = line[k]
		var ci: int = int(round(p.x)) + HALF
		var cj: int = int(round(p.y)) + HALF

		for j in range(maxi(cj - r, 0), mini(cj + r + 1, SIZE)):
			for i in range(maxi(ci - r, 0), mini(ci + r + 1, SIZE)):
				var d: float = Vector2(i - HALF, j - HALF).distance_to(p)
				var index: int = j * SIZE + i
				if d < best_d[index]:
					best_d[index] = d
					best_k[index] = k

	return { "d": best_d, "k": best_k }


func _carve_river() -> void:
	var line: PackedVector2Array = _spline(RIVER, false, 0.5)

	var bed := PackedFloat32Array()
	bed.resize(line.size())
	var lowest: float = INF
	for k in line.size():
		lowest = minf(lowest, _smooth_height_at(line[k]))
		bed[k] = lowest

	var window: int = 80
	var level := PackedFloat32Array()
	level.resize(line.size())
	for k in line.size():
		var total: float = 0.0
		var n: int = 0
		for o in range(-window, window + 1, 4):
			var at: int = clampi(k + o, 0, line.size() - 1)
			total += _smooth_height_at(line[at])
			n += 1
		level[k] = minf(total / n, bed[k] + 6.0) - 3.6

	for k in range(1, line.size()):
		level[k] = minf(level[k], level[k - 1] + 0.004)

	for k in range(line.size() - 2, -1, -1):
		if line[k].x < RIVER_FLAT_WEST_X:
			level[k] = minf(level[k], level[k + 1] + 0.00075)

	for k in range(1, line.size()):
		if line[k].x > RIVER_FLAT_EAST_X:
			level[k] = minf(level[k], level[k - 1] + 0.00075)

	_river_line = line
	_river_level = level

	var near: Dictionary = _nearest(line, 42.0, 2)
	var dist: PackedFloat32Array = near["d"]
	var index: PackedInt32Array = near["k"]

	_river_d = dist

	for v in SIZE * SIZE:
		var d: float = dist[v]
		if d == INF:
			continue

		var floor_h: float = level[index[v]] + 0.25 * (d / 8.0) * (d / 8.0)
		var bank: float = smoothstep(7.0, 40.0, d)
		var carved: float = lerpf(floor_h, _height[v], bank)

		var at := Vector2(v % SIZE - HALF, v / SIZE - HALF)
		var inside: float = 1.0 - smoothstep(0.15, 0.6, _wall(at))
		var target: float = minf(_height[v], floor_h if d < 7.0 else carved)
		_height[v] = lerpf(_height[v], target, inside)


func _carve_asphalt() -> void:
	var step_m: float = 0.5
	var line: PackedVector2Array = _spline(ASPHALT["points"], true, step_m)
	var profile: PackedFloat32Array = _profile(line, true, int(ASPHALT["smooth"] / step_m), ASPHALT["grade"], step_m, 0.0)

	_asphalt_line = line
	_asphalt_profile = profile

	var half: float = ASPHALT["half"]
	var reach: float = half + 30.0
	var near: Dictionary = _nearest(line, reach)
	var dist: PackedFloat32Array = near["d"]
	var index: PackedInt32Array = near["k"]

	_asphalt_d = dist
	_ensure_road_arrays()

	var edge_noise: FastNoiseLite = _noise(22, 5.0, 2)

	for v in SIZE * SIZE:
		var d: float = dist[v]
		if d == INF:
			continue

		var deck: float = profile[index[v]]
		var gutter: float = clampf((d - half) / 1.5, 0.0, 1.0) * 0.45
		var target: float = deck - 0.1 - gutter
		var shoulder: float = minf(3.0 + 12.5 * sqrt(absf(_height[v] - target)), reach - half - 1.0)
		var t: float = 1.0 - smoothstep(half + 1.5, half + 1.5 + shoulder, d)

		_height[v] = lerpf(_height[v], target, t)

		var at := Vector2(v % SIZE - HALF, v / SIZE - HALF)
		var ragged: float = half + 1.8 + 0.7 * edge_noise.get_noise_2dv(at)
		var painted: float = 1.0 - smoothstep(ragged - 0.8, ragged + 0.5, d)

		if painted > _road_mask[v]:
			_road_mask[v] = painted
			_road_texture[v] = GRAVEL


func _ensure_road_arrays() -> void:
	if _road_mask.is_empty():
		_road_mask.resize(SIZE * SIZE)
		_road_texture.resize(SIZE * SIZE)


func _carve_road(road: Dictionary) -> void:
	var step_m: float = 0.5
	var line: PackedVector2Array = _spline(road["points"], road["closed"], step_m)
	var profile: PackedFloat32Array = _profile(
		line,
		road["closed"],
		int(road["smooth"] / step_m),
		road["grade"],
		step_m,
		0.05,
	)

	var along := PackedFloat32Array()
	along.resize(line.size())
	for k in range(1, line.size()):
		along[k] = along[k - 1] + line[k].distance_to(line[k - 1])

	var bank := PackedFloat32Array()
	bank.resize(line.size())
	_add_road_features(road, line, along, profile, bank)

	var half: float = road["half"]
	var reach: float = half + 28.0
	var near: Dictionary = _nearest(line, reach)
	var dist: PackedFloat32Array = near["d"]
	var index: PackedInt32Array = near["k"]

	_ensure_road_arrays()

	var edge_noise: FastNoiseLite = _noise(21, 6.0, 2)

	for v in SIZE * SIZE:
		var d: float = dist[v]
		if d == INF:
			continue

		var at := Vector2(v % SIZE - HALF, v / SIZE - HALF)
		var k: int = index[v]
		var tangent: Vector2 = (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized()
		var side: float = tangent.cross(at - line[k])

		var road_h: float = profile[k] + bank[k] * clampf(side, -half, half) - 0.05 * clampf(d / half, 0.0, 1.0)
		var shoulder: float = minf(3.0 + 12.5 * sqrt(absf(_height[v] - road_h)), reach - half - 0.5)
		var t: float = 1.0 - smoothstep(half, half + shoulder, d)

		_height[v] = lerpf(_height[v], road_h, t)

		var ragged: float = half + 0.35 + 0.9 * edge_noise.get_noise_2dv(at)
		var painted: float = 1.0 - smoothstep(ragged - 0.9, ragged + 0.6, d)

		if painted > _road_mask[v]:
			_road_mask[v] = painted
			_road_texture[v] = road["texture"]


func _closest_index(line: PackedVector2Array, at: Vector2) -> int:
	var best: int = 0
	var best_d: float = INF
	for k in line.size():
		var d: float = line[k].distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = k

	return best


func _add_road_features(road: Dictionary, line: PackedVector2Array, along: PackedFloat32Array, profile: PackedFloat32Array, bank: PackedFloat32Array) -> void:
	for jump: Dictionary in road.get("jumps", []):
		var s0: float = along[_closest_index(line, jump["at"])]
		for k in line.size():
			var t: float = (along[k] - s0) / float(jump["half"])
			if absf(t) < 1.0:
				profile[k] += float(jump["rise"]) * 0.5 * (1.0 + cos(PI * t))

	for run: Dictionary in road.get("whoops", []):
		var a: float = along[_closest_index(line, run["from"])]
		var b: float = along[_closest_index(line, run["to"])]
		for k in line.size():
			var s: float = along[k] - a
			if s < 0.0 or s > b - a:
				continue

			var fade: float = smoothstep(0.0, 8.0, s) * smoothstep(0.0, 8.0, (b - a) - s)
			profile[k] += float(run["amp"]) * fade * (0.5 - 0.5 * cos(TAU * s / float(run["wave"])))

	for berm: Dictionary in road.get("berms", []):
		var k0: int = _closest_index(line, berm["at"])
		var s0: float = along[k0]
		var span: int = int(float(berm["len"]) * 0.5 / 0.5)
		var before: Vector2 = line[maxi(k0 - span, 0)]
		var after: Vector2 = line[mini(k0 + span, line.size() - 1)]
		var turn: float = signf((line[k0] - before).cross(after - line[k0]))
		for k in line.size():
			var t: float = absf(along[k] - s0) / (float(berm["len"]) * 0.5)
			if t < 1.0:
				bank[k] -= turn * float(berm["slope"]) * (1.0 - smoothstep(0.5, 1.0, t))


func _slope_at(i: int, j: int) -> float:
	var l: float = _height[j * SIZE + maxi(i - 1, 0)]
	var r: float = _height[j * SIZE + mini(i + 1, SIZE - 1)]
	var u: float = _height[maxi(j - 1, 0) * SIZE + i]
	var d: float = _height[mini(j + 1, SIZE - 1) * SIZE + i]

	return rad_to_deg(atan(Vector2((r - l) * 0.5, (d - u) * 0.5).length()))


func _paint() -> void:
	_weights.clear()
	for t in TEXTURE_COUNT:
		var w := PackedFloat32Array()
		w.resize(SIZE * SIZE)
		_weights.append(w)

	var dry_noise: FastNoiseLite = _noise(31, 85.0, 3)
	var spot_noise: FastNoiseLite = _noise(32, 30.0, 3)
	var mud_noise: FastNoiseLite = _noise(19, 26.0, 2)
	var rock_noise: FastNoiseLite = _noise(34, 22.0, 2)
	var gravel_noise: FastNoiseLite = _noise(35, 40.0, 3)
	var hole_noise: FastNoiseLite = _noise(36, 9.0, 2)

	var blurred: PackedFloat32Array = _blurred(_height, 12)

	for j in SIZE:
		for i in SIZE:
			var v: int = j * SIZE + i
			var at := Vector2(i - HALF, j - HALF)
			var h: float = _height[v]
			var slope: float = _slope_at(i, j)
			var hollow: float = clampf((blurred[v] - h) / 1.2, -1.0, 1.0)
			var rd: float = _river_d[v]
			var inside: float = 1.0 - smoothstep(0.15, 0.6, _wall(at))

			var wet: float = _wet[v]
			var bad: float = _bad[v]
			var riverbed: float = (1.0 - smoothstep(8.0, 14.0, rd)) * inside
			var sandy: float = maxf(_dune[v], riverbed)

			var rock_start: float = 30.0 + 5.0 * rock_noise.get_noise_2dv(at)
			var rocky: float = smoothstep(rock_start, rock_start + 6.0, slope)
			var crest: float = smoothstep(8.5, 12.5, h) * smoothstep(0.25, 0.55, rock_noise.get_noise_2dv(at * 1.7))
			rocky = maxf(rocky, crest)

			var open: float = (1.0 - maxf(maxf(wet, bad), sandy)) * (1.0 - rocky)

			var dry: float = smoothstep(0.0, 0.3, dry_noise.get_noise_2dv(at) + 0.02 * (h - 5.0) - 0.4 * hollow)
			var lush: float = open * (1.0 - dry)
			var meadow: float = open * dry
			lush += (1.0 - smoothstep(14.0, 34.0, rd)) * inside * 0.7 * (1.0 - sandy) * (1.0 - rocky)

			var pool: float = smoothstep(0.12, 0.3, mud_noise.get_noise_2dv(at) + 0.3 * hollow)
			var w_mud: float = wet * pool * (1.0 - rocky)
			lush += wet * (1.0 - pool) * (1.0 - rocky)

			var gravel_patch: float = smoothstep(0.2, 0.4, gravel_noise.get_noise_2dv(at)) + smoothstep(14.0, 24.0, slope)
			var w_gravel: float = bad * clampf(gravel_patch, 0.0, 1.0) * (1.0 - rocky)
			var w_dirt: float = bad * (1.0 - clampf(gravel_patch, 0.0, 1.0)) * (1.0 - rocky)
			meadow += bad * smoothstep(0.45, 0.7, spot_noise.get_noise_2dv(at)) * 0.6 * (1.0 - rocky)

			var w_sand: float = sandy * (1.0 - rocky) * 1.2
			var w_rock: float = rocky * 1.3
			w_gravel += rocky * smoothstep(rock_start - 12.0, rock_start, slope) * (1.0 - smoothstep(rock_start, rock_start + 6.0, slope)) * 0.8

			w_dirt += open * smoothstep(0.55, 0.75, spot_noise.get_noise_2dv(at)) * 0.7

			var road: float = _road_mask[v]
			var keep: float = 1.0 - road
			var snowy: float = smoothstep(26.0, 36.0, h + 4.0 * rock_noise.get_noise_2dv(at * 0.7)) * (1.0 - smoothstep(40.0, 58.0, slope))
			var skid: float = _pad_skid[v]
			var pond: float = _pad_pond[v]
			var pond_d: float = at.distance_to(POND)
			var ring: float = smoothstep(POND_R - 1.0, POND_R + 1.0, pond_d) * (1.0 - smoothstep(POND_R + 4.0, POND_R + 9.0, pond_d)) * smoothstep(-0.3, 0.3, spot_noise.get_noise_2dv(at * 1.5) + 0.35)
			var cover: float = (1.0 - skid) * (1.0 - pond) * (1.0 - snowy) * (1.0 - ring * 0.85)
			var snow_w: float = (snowy * 1.6 + ring * 2.5) * (1.0 - skid) * (1.0 - pond)
			var weights: Array[float] = [
				meadow * keep * cover, lush * keep * cover, w_dirt * keep * cover, w_gravel * keep * cover,
				w_mud * keep * cover, w_sand * keep * cover, w_rock * keep * cover,
				skid * 8.0, snow_w * keep, pond * 8.0,
			]

			if road > 0.0:
				var texture: int = _road_texture[v]
				weights[texture] += road * 4.0
				weights[DIRT] += road * (1.0 - road) * 2.0

				var holes: float = smoothstep(0.1, 0.5, hole_noise.get_noise_2dv(at))
				if texture == DIRT:
					weights[MUD] += road * clampf(wet * 1.6, 0.0, 1.0) * (0.3 + holes) * 6.0
				if rd < 26.0:
					weights[SAND] += road * (1.0 - smoothstep(10.0, 26.0, rd)) * 5.0

			for t in TEXTURE_COUNT:
				_weights[t][v] = weights[t]


func _report_paint() -> void:
	var counts: Array[int] = []
	counts.resize(TEXTURE_COUNT)
	var total: int = 0
	for v in SIZE * SIZE:
		if _drive[v] == 0:
			continue
		counts[_dominant(v)] += 1
		total += 1

	var text: String = ""
	for t in TEXTURE_COUNT:
		text += " %s %.1f%%" % [TEXTURES[t]["name"], 100.0 * counts[t] / total]
	print("Paint on drivable ground:" + text)


func _blurred(source: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(source.size())
	var out := PackedFloat32Array()
	out.resize(source.size())

	for j in SIZE:
		var run: float = 0.0
		for i in range(-radius, radius + 1):
			run += source[j * SIZE + clampi(i, 0, SIZE - 1)]
		for i in SIZE:
			tmp[j * SIZE + i] = run / (2 * radius + 1)
			run += source[j * SIZE + clampi(i + radius + 1, 0, SIZE - 1)]
			run -= source[j * SIZE + clampi(i - radius, 0, SIZE - 1)]

	for i in SIZE:
		var run: float = 0.0
		for j in range(-radius, radius + 1):
			run += tmp[clampi(j, 0, SIZE - 1) * SIZE + i]
		for j in SIZE:
			out[j * SIZE + i] = run / (2 * radius + 1)
			run += tmp[clampi(j + radius + 1, 0, SIZE - 1) * SIZE + i]
			run -= tmp[clampi(j - radius, 0, SIZE - 1) * SIZE + i]

	return out


func _dominant(v: int) -> int:
	var best: int = 0
	var most: float = -1.0
	for t in TEXTURE_COUNT:
		if _weights[t][v] > most:
			most = _weights[t][v]
			best = t

	return best


func _share(v: int, texture: int) -> float:
	var total: float = 0.0
	for t in TEXTURE_COUNT:
		total += _weights[t][v]

	return _weights[texture][v] / maxf(total, 0.0001)


func _control_image() -> Image:
	var bytes := PackedByteArray()
	bytes.resize(SIZE * SIZE * 4)

	for v in SIZE * SIZE:
		var first: int = 0
		var second: int = 0
		var w1: float = -1.0
		var w2: float = -1.0

		for t in TEXTURE_COUNT:
			var w: float = _weights[t][v]
			if w > w1:
				second = first
				w2 = w1
				first = t
				w1 = w
			elif w > w2:
				second = t
				w2 = w

		var share: float = clampf(w2 / maxf(w1 + w2, 0.0001), 0.0, 0.5)
		var blend: float = smoothstep(0.12, 0.5, share) * 0.5
		var value: int = ((first & 0x1F) << 27) | ((second & 0x1F) << 22) | ((int(blend * 255.0) & 0xFF) << 14)
		bytes.encode_u32(v * 4, value)

	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, bytes)


func _color_image() -> Image:
	var tint_noise: FastNoiseLite = _noise(41, 55.0, 3)
	var fine_noise: FastNoiseLite = _noise(42, 9.0, 2)

	var bytes := PackedByteArray()
	bytes.resize(SIZE * SIZE * 4)

	for v in SIZE * SIZE:
		var at := Vector2(v % SIZE - HALF, v / SIZE - HALF)
		var mud: float = _share(v, MUD)
		var grass: float = _share(v, GRASS) + _share(v, GRASS_GREEN)
		var sand: float = _share(v, SAND)

		var shade: float = 1.0 + 0.06 * tint_noise.get_noise_2dv(at) + 0.03 * fine_noise.get_noise_2dv(at)
		var color := Color(shade, shade, shade)
		color = color.lerp(Color(shade * 0.96, shade * 1.02, shade * 0.9), grass * clampf(0.5 + tint_noise.get_noise_2dv(at * 1.3), 0.0, 1.0))
		color = color.lerp(Color(0.86, 0.8, 0.72), mud * 0.5)

		var rd: float = _river_d[v]
		var damp: float = sand * (1.0 - smoothstep(10.0, 13.0, rd))
		color = color.lerp(Color(0.82, 0.8, 0.77), damp * 0.6)

		var wet: float = clampf(mud * 0.9 + damp * 0.2, 0.0, 1.0)
		var alpha: float = 0.5 - 0.24 * wet

		bytes[v * 4] = clampi(int(color.r * 255.0), 0, 255)
		bytes[v * 4 + 1] = clampi(int(color.g * 255.0), 0, 255)
		bytes[v * 4 + 2] = clampi(int(color.b * 255.0), 0, 255)
		bytes[v * 4 + 3] = clampi(int(alpha * 255.0), 0, 255)

	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, bytes)


func _mesh_asset(id: int, label: String, scene: PackedScene, ranges: Array, shadow_lod: int, impostor: int = 0) -> Terrain3DMeshAsset:
	var asset := Terrain3DMeshAsset.new()
	asset.name = label
	asset.scene_file = scene
	asset.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_ON
	asset.last_shadow_lod = shadow_lod
	for k in ranges.size():
		asset.set("lod%d_range" % k, ranges[k])
	asset.last_lod = ranges.size() - 1
	asset.fade_margin = 0.0
	asset.shadow_impostor = impostor

	return asset


func _make_terrain() -> Terrain3D:
	var assets := Terrain3DAssets.new()
	for t in TEXTURE_COUNT:
		var spec: Dictionary = TEXTURES[t]
		var texture := Terrain3DTextureAsset.new()
		texture.name = spec["name"]
		texture.albedo_texture = load(TEXTURE_DIR + spec["file"] + "_alb_ht.webp")
		texture.normal_texture = load(TEXTURE_DIR + spec["file"] + "_nrm_rgh.webp")
		texture.uv_scale = spec["uv"]
		texture.albedo_color = spec["color"]
		texture.detiling_rotation = spec["detile"]
		texture.detiling_shift = spec["detile"]
		texture.ao_strength = 0.6
		assets.set_texture_asset(t, texture)

	if FOLIAGE:
		for k in TREES.size():
			var tree: Dictionary = TREES[k]
			assets.set_mesh_asset(k, _mesh_asset(k, tree["scene"], load(TREE_DIR + tree["scene"] + ".tscn"), TREE_RANGES, 1, 1))
		assets.set_mesh_asset(5, _mesh_asset(5, "bush_a", load(TREE_DIR + "bush_a.tscn"), BUSH_RANGES, 1, 1))
		assets.set_mesh_asset(6, _mesh_asset(6, "bush_b", load(TREE_DIR + "bush_b.tscn"), BUSH_RANGES, 1, 1))

		assets.set_mesh_asset(FERN_ID, _mesh_asset(FERN_ID, "fern", _fern_scene(), [FERN_RANGE_M], 0))

		var sorrel: PackedScene = load(PLANT_DIR + "shrub_sorrel_01/shrub_sorrel_01_1k.gltf")
		assets.set_mesh_asset(SORREL_ID, _mesh_asset(SORREL_ID, "sorrel", sorrel, [SORREL_RANGE_M], 0))
		assets.get_mesh_asset(SORREL_ID).cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
		assets.get_mesh_asset(SORREL_ID).material_override = _faded(_first_material(sorrel), SORREL_FADE_M, 0.5, PLANT_DIR + "shrub_sorrel_01/shrub_sorrel_01_faded.tres")

		assets.set_mesh_asset(STONE_ID, _mesh_asset(STONE_ID, "stone", _stone_scene(), [STONE_RANGE_M], 0))
		assets.get_mesh_asset(STONE_ID).cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF

	assets.take_over_path(ASSETS_PATH)
	ResourceSaver.save(assets, ASSETS_PATH)

	_clear_regions()

	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.region_size = REGION_SIZE
	terrain.data_directory = DATA_DIR
	terrain.free_editor_textures = false
	terrain.add_to_group("surface_gravel", true)
	_root.add_child(terrain, true)
	terrain.owner = _root

	terrain.assets = assets
	terrain.collision_mode = Terrain3DCollision.FULL_GAME

	var material: Terrain3DMaterial = terrain.material
	material.world_background = Terrain3DMaterial.NONE
	material.shader_override = load(TERRAIN_SHADER)
	material.shader_override_enabled = true
	material.macro_variation_enabled = true
	material.set_shader_param("blend_sharpness", 0.6)
	material.set_shader_param("macro_variation1", Color(0.88, 0.93, 0.84))
	material.set_shader_param("macro_variation2", Color(1.0, 0.94, 0.82))

	var height := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, _height.to_byte_array())
	terrain.data.import_images([height, _control_image(), _color_image()], Vector3(-HALF, 0.0, -HALF), 0.0, 1.0)

	return terrain


func _clear_regions() -> void:
	var folder: String = ProjectSettings.globalize_path(DATA_DIR)
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("terrain3d") and file.ends_with(".res"):
			DirAccess.remove_absolute(folder.path_join(file))


func _first_material(scene: PackedScene) -> BaseMaterial3D:
	var node: Node = scene.instantiate()
	var part := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var material := part.mesh.surface_get_material(0) as BaseMaterial3D
	node.free()

	return material


func _faded(source: BaseMaterial3D, fade: Vector2, cutoff: float, path: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(PROP_SHADER)
	material.set_shader_parameter("albedo_texture", source.albedo_texture)
	material.set_shader_parameter("normal_texture", source.normal_texture)
	material.set_shader_parameter("roughness_texture", source.roughness_texture)
	material.set_shader_parameter("alpha_scissor_threshold", cutoff)
	material.set_shader_parameter("fade_m", fade)
	material.take_over_path(path)
	ResourceSaver.save(material, path)

	return load(path)


func _fixed_detail(source: Mesh, most: int, material: Material, path: String) -> ArrayMesh:
	var arrays: Array = source.surface_get_arrays(0)
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

	if order.size() / 3 > most:
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(60.0, 25.0, [])
		for level in range(importer.get_surface_lod_count(0)):
			var fewer: PackedInt32Array = importer.get_surface_lod_indices(0, level)
			if fewer.size() / 3 <= most:
				order = fewer
				break

	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	mesh.take_over_path(path)
	ResourceSaver.save(mesh, path)

	return load(path)


func _fern_scene() -> PackedScene:
	var path: String = PLANT_DIR + "fern_02/fern.tscn"
	var fern: PackedScene = load(PLANT_DIR + "fern_02/fern_02_1k.gltf")
	var node: Node = fern.instantiate()
	var source: Mesh = (node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var material: ShaderMaterial = _faded(source.surface_get_material(0), FERN_FADE_M, 0.5, PLANT_DIR + "fern_02/fern_02_faded.tres")
	var mesh: ArrayMesh = _fixed_detail(source, FERN_TRIANGLES, material, PLANT_DIR + "fern_02/fern.res")
	node.free()

	var holder := MeshInstance3D.new()
	holder.name = "Fern"
	holder.mesh = mesh
	var packed := PackedScene.new()
	packed.pack(holder)
	packed.take_over_path(path)
	ResourceSaver.save(packed, path)
	holder.free()

	return packed


func _stone_scene() -> PackedScene:
	var path: String = ROCK_MESH_DIR + "stone.tscn"
	var rock: Node = (load(ROCK_SCENE) as PackedScene).instantiate()
	var source: Mesh = (rock.find_children("*", "MeshInstance3D", true, false)[2] as MeshInstance3D).mesh
	var material: ShaderMaterial = _faded(source.surface_get_material(0), STONE_FADE_M, 0.0, ROCK_MESH_DIR + "stone_faded.tres")
	var mesh: ArrayMesh = _fixed_detail(source, STONE_TRIANGLES, material, ROCK_MESH_DIR + "stone.res")
	rock.free()

	var holder := MeshInstance3D.new()
	holder.name = "Stone"
	holder.mesh = mesh
	var packed := PackedScene.new()
	packed.pack(holder)
	packed.take_over_path(path)
	ResourceSaver.save(packed, path)
	holder.free()

	return packed


func _rock_meshes() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var scene: Node = (load(ROCK_SCENE) as PackedScene).instantiate()
	var parts: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	var first: Material = (parts[0] as MeshInstance3D).mesh.surface_get_material(0)
	var material: ShaderMaterial = _faded(first, ROCK_FADE_M, 0.0, ROCK_MESH_DIR + "rock_faded.tres")

	var index: int = 1
	for node in parts:
		var path: String = ROCK_MESH_DIR + "rock_%d.res" % index
		var saved: Mesh = _fixed_detail((node as MeshInstance3D).mesh, ROCK_TRIANGLES, material, path)
		found.append({ "mesh": saved, "shape": saved.create_convex_shape(true, true), "box": saved.get_aabb() })
		index += 1

	scene.free()

	return found


func _vertex(at: Vector2) -> int:
	var i: int = int(round(at.x)) + HALF
	var j: int = int(round(at.y)) + HALF
	if i < 0 or j < 0 or i >= SIZE or j >= SIZE:
		return -1

	return j * SIZE + i


func _near_road(at: Vector2, gap: float) -> bool:
	var r: int = ceili(gap)
	for dj in range(-r, r + 1, 2):
		for di in range(-r, r + 1, 2):
			var v: int = _vertex(at + Vector2(di, dj))
			if v >= 0 and _road_mask[v] > 0.01:
				return true

	return false


func _place_rocks(terrain: Terrain3D) -> void:
	var meshes: Array[Dictionary] = _rock_meshes()

	var holder := Node3D.new()
	holder.name = "Rocks"
	_root.add_child(holder, true)
	holder.owner = _root

	var count: int = 0
	var spots: int = int(SIZE / ROCK_TRIES_M)
	var chosen: Array[Vector2] = []

	for gj in spots:
		for gi in spots:
			var at := Vector2(
				(gi + _rng.randf()) * ROCK_TRIES_M - HALF,
				(gj + _rng.randf()) * ROCK_TRIES_M - HALF,
			)
			var v: int = _vertex(at)
			if v < 0 or _road_mask[v] > 0.01:
				continue
			if maxf(absf(at.x), absf(at.y)) > 215.0 or _river_d[v] < 9.0:
				continue

			var chance: float = 0.015 + _share(v, ROCK) * 0.9 + _bad[v] * 0.12 + _share(v, GRAVEL) * 0.1
			if _rng.randf() <= chance:
				chosen.append(at)

	for k in range(chosen.size() - 1, 0, -1):
		var swap: int = _rng.randi_range(0, k)
		var held: Vector2 = chosen[k]
		chosen[k] = chosen[swap]
		chosen[swap] = held

	for at in chosen:
		if count >= MOST_ROCKS:
			break

		var group: int = 1 + (_rng.randi_range(1, 3) if _rng.randf() < 0.45 else 0)
		for k in group:
			var spot: Vector2 = at
			var size: float = _rng.randf_range(0.45, 1.35) * (1.0 if k == 0 else 0.6)
			if k == 0 and _rng.randf() < 0.12:
				size = _rng.randf_range(1.6, 2.4)
			if k > 0:
				spot += Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(2.5, 7.0)
			if _near_road(spot, ROCK_ROAD_GAP_M + 2.0 * size) or _on_pad(spot, 6.0):
				continue
			if _add_rock(holder, meshes[_rng.randi() % meshes.size()], spot, size, terrain):
				count += 1


func _on_pad(at: Vector2, margin: float) -> bool:
	return at.distance_to(SKIDPAN) < SKIDPAN_R + SKIDPAN_APRON_M + margin or at.distance_to(POND) < POND_R + POND_APRON_M + margin


func _add_rock(holder: Node3D, rock: Dictionary, at: Vector2, size: float, terrain: Terrain3D) -> bool:
	var box: AABB = rock["box"]
	var center: float = _smooth_height_at(at)
	var lowest: float = center

	for attempt in 3:
		var reach: float = maxf(box.size.x, box.size.z) * 0.5 * size
		lowest = center
		for k in 8:
			var probe: Vector2 = at + Vector2.from_angle(k * TAU / 8.0) * reach * 0.8
			lowest = minf(lowest, _smooth_height_at(probe))

		var needed: float = (center - lowest + 0.1) / 0.55
		if box.size.y * size >= needed:
			break
		size = needed / box.size.y

	if size > 2.6 or box.size.y * size < (center - lowest + 0.1) / 0.55:
		return false

	var normal: Vector3 = terrain.data.get_normal(Vector3(at.x, 0.0, at.y))
	if not normal.is_finite() or normal.length() < 0.5:
		normal = Vector3.UP

	var up: Vector3 = Vector3.UP.slerp(normal.normalized(), 0.6)
	up = (up + Vector3(_rng.randf_range(-0.15, 0.15), 0.0, _rng.randf_range(-0.15, 0.15))).normalized()

	var basis := Basis(Vector3.UP, _rng.randf() * TAU)
	var axis: Vector3 = Vector3.UP.cross(up)
	if axis.length() > 0.001:
		basis = Basis(axis.normalized(), Vector3.UP.angle_to(up)) * basis

	var tall: float = box.size.y * size
	var top: float = center + _rng.randf_range(0.55, 0.75) * tall
	top = minf(top, lowest - 0.1 + tall)
	var origin := Vector3(at.x, top - box.end.y * size, at.y)

	var body := StaticBody3D.new()
	body.name = "Rock"
	body.add_to_group("surface_gravel", true)
	body.transform = Transform3D(basis.scaled(Vector3.ONE * size), origin)
	holder.add_child(body, true)
	body.owner = _root

	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = rock["mesh"]
	mesh.visibility_range_end = ROCK_RANGE_M
	body.add_child(mesh, true)
	mesh.owner = _root

	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = rock["shape"]
	body.add_child(shape, true)
	shape.owner = _root

	return true


func _plantable(at: Vector2, road_gap: float) -> int:
	var v: int = _vertex(at)
	if v < 0 or _wall(at) > 0.05:
		return -1
	if _river_d[v] < 15.0 or _road_mask[v] > 0.01:
		return -1
	if at.distance_to(SKIDPAN) < SKIDPAN_R + SKIDPAN_APRON_M or at.distance_to(POND) < POND_R + POND_APRON_M + 6.0:
		return -1
	if _near_road(at, road_gap):
		return -1

	return v


func _upright(at: Vector2, scale: float, lean: float) -> Transform3D:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU)
	var tilt := Vector3(_rng.randf_range(-lean, lean), 0.0, _rng.randf_range(-lean, lean))
	if tilt.length() > 0.0001:
		basis = Basis(tilt.normalized(), tilt.length()) * basis

	return Transform3D(basis.scaled(Vector3.ONE * scale), Vector3(at.x, _smooth_height_at(at) - 0.08 * scale, at.y))


func _place_plants(terrain: Terrain3D) -> void:
	var forest_noise: FastNoiseLite = _noise(51, 120.0, 3)
	var clump_noise: FastNoiseLite = _noise(52, 18.0, 2)

	var trees: Array = []
	for k in TREES.size():
		trees.append([])
	var bushes: Array = [[], []]
	var ferns: Array[Transform3D] = []
	var sorrels: Array[Transform3D] = []
	var stones: Array[Transform3D] = []

	var trunks := StaticBody3D.new()
	trunks.name = "TreeTrunks"
	trunks.add_to_group("surface_dirt", true)
	_root.add_child(trunks, true)
	trunks.owner = _root

	var step: float = 5.5
	var cells: int = int(SIZE / step)

	for gj in cells:
		for gi in cells:
			var at := Vector2((gi + _rng.randf()) * step - HALF, (gj + _rng.randf()) * step - HALF)
			var v: int = _plantable(at, 6.0)
			if v < 0:
				continue

			var green: float = _share(v, GRASS_GREEN) + _share(v, GRASS) * 0.7
			var slope: float = _slope_at(v % SIZE, v / SIZE)
			if slope > 32.0:
				continue

			var forest: float = smoothstep(0.2, 0.4, forest_noise.get_noise_2dv(at)) * green * (1.0 - _wet[v] * 0.5)
			var edge: float = forest * (1.0 - forest) * 4.0

			if _rng.randf() < forest * TREE_DENSITY and not _near_road(at, TREE_ROAD_GAP_M * 0.5) and _clear_of_asphalt(at):
				var conifer_bias: float = smoothstep(4.0, 26.0, _height[v])
				var pick: int
				if _rng.randf() < 0.35 + 0.55 * conifer_bias:
					pick = _rng.randi_range(0, 2)
				else:
					pick = _rng.randi_range(3, 4)
				var spec: Dictionary = TREES[pick]
				var scale: float = _rng.randf_range(spec["scale"].x, spec["scale"].y)
				var xform: Transform3D = _upright(at, scale, 0.04)
				trees[pick].append(xform)
				_add_trunk(trunks, xform.origin, spec["radius"] * scale)

				if _rng.randf() < 0.55:
					var fern_at: Vector2 = at + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, 3.5)
					if _plantable(fern_at, 3.0) >= 0:
						ferns.append(_upright(fern_at, _rng.randf_range(0.5, 0.9), 0.1))
			elif _rng.randf() < edge * 0.45 + green * 0.025 + _bad[v] * 0.03:
				var bush: Transform3D = _upright(at, _rng.randf_range(0.8, 1.6), 0.08)
				bushes[_rng.randi_range(0, 1)].append(bush)

			var tuft: float = smoothstep(0.2, 0.55, clump_noise.get_noise_2dv(at))
			if _rng.randf() < tuft * (green * 0.35 + _wet[v] * 0.5) * (1.0 - _share(v, MUD)):
				for n in _rng.randi_range(1, 3):
					var plant_at: Vector2 = at + Vector2(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-2.5, 2.5))
					if _plantable(plant_at, 3.0) >= 0:
						sorrels.append(_upright(plant_at, _rng.randf_range(1.2, 2.2), 0.1))

			var stony: float = _share(v, ROCK) + _share(v, GRAVEL) * 0.6 + _bad[v] * 0.25
			if _rng.randf() < stony * 0.5:
				for n in _rng.randi_range(1, 4):
					var stone_at: Vector2 = at + Vector2(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-2.5, 2.5))
					if _plantable(stone_at, 2.5) >= 0:
						var size: float = _rng.randf_range(0.08, 0.2)
						var stone: Transform3D = _upright(stone_at, size, 0.5)
						stone.origin.y -= 0.15 * size
						stones.append(stone)

	for k in TREES.size():
		terrain.instancer.add_transforms(k, _typed(trees[k]), PackedColorArray(), false)
	terrain.instancer.add_transforms(BUSH_IDS[0], _typed(bushes[0]), PackedColorArray(), false)
	terrain.instancer.add_transforms(BUSH_IDS[1], _typed(bushes[1]), PackedColorArray(), false)
	terrain.instancer.add_transforms(FERN_ID, ferns, PackedColorArray(), false)
	terrain.instancer.add_transforms(SORREL_ID, sorrels, PackedColorArray(), false)
	terrain.instancer.add_transforms(STONE_ID, stones, PackedColorArray(), true)

	var total_trees: int = 0
	for list in trees:
		total_trees += list.size()
	print("Plants: %d trees, %d bushes, %d ferns, %d sorrel, %d stones" % [total_trees, bushes[0].size() + bushes[1].size(), ferns.size(), sorrels.size(), stones.size()])

	terrain.data.save_directory(DATA_DIR)


func _clear_of_asphalt(at: Vector2) -> bool:
	for k in range(0, _asphalt_line.size(), 8):
		if _asphalt_line[k].distance_squared_to(at) < TREE_ROAD_GAP_M * TREE_ROAD_GAP_M:
			return false

	return true


func _typed(list: Array) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for xform in list:
		out.append(xform)

	return out


func _add_trunk(trunks: StaticBody3D, base: Vector3, radius: float) -> void:
	var size: int = clampi(int(round(radius / 0.05)), 2, 12)
	if not _trunk_shapes.has(size):
		var made := CylinderShape3D.new()
		made.radius = size * 0.05
		made.height = 4.0
		_trunk_shapes[size] = made
	var shape: CylinderShape3D = _trunk_shapes[size]

	var node := CollisionShape3D.new()
	node.name = "Trunk"
	node.shape = shape
	node.position = base + Vector3.UP * 1.9
	trunks.add_child(node, true)
	node.owner = _root


func _owned(parent: Node, child: Node) -> void:
	parent.add_child(child, true)
	child.owner = _root


func _add_props() -> void:
	var holder := Node3D.new()
	holder.name = "Props"
	_owned(_root, holder)

	var cone_material := StandardMaterial3D.new()
	cone_material.albedo_color = Color(1.0, 0.36, 0.06)
	cone_material.roughness = 0.55
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.03
	cone_mesh.bottom_radius = 0.15
	cone_mesh.height = 0.5
	cone_mesh.radial_segments = 12
	cone_mesh.rings = 1
	cone_mesh.material = cone_material
	var plate_material := StandardMaterial3D.new()
	plate_material.albedo_color = Color(0.1, 0.1, 0.1)
	plate_material.roughness = 0.8
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(0.4, 0.03, 0.4)
	plate_mesh.material = plate_material
	var cone_shape := CylinderShape3D.new()
	cone_shape.radius = 0.15
	cone_shape.height = 0.5

	var cones: int = 0
	for n in 7:
		_add_cone(holder, Vector2(-20.0 + n * 8.0, 5.0), cone_mesh, plate_mesh, cone_shape)
		cones += 1
	for n in 12:
		_add_cone(holder, SKIDPAN + Vector2.from_angle(n * TAU / 12.0) * 24.0, cone_mesh, plate_mesh, cone_shape)
		cones += 1
	for n in 4:
		_add_cone(holder, Vector2(50.0, -3.0 + n * 3.5), cone_mesh, plate_mesh, cone_shape)
		cones += 1

	var crate_materials: Array[StandardMaterial3D] = []
	for tint in [Color(0.55, 0.38, 0.2), Color(0.62, 0.45, 0.25), Color(0.47, 0.32, 0.17)]:
		var crate_material := StandardMaterial3D.new()
		crate_material.albedo_color = tint
		crate_material.roughness = 0.85
		crate_materials.append(crate_material)
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.58, 0.58, 0.58)
	var crate_shape := BoxShape3D.new()
	crate_shape.size = Vector3(0.58, 0.58, 0.58)

	var crates: int = 0
	for row in 4:
		for column in 6:
			for depth in 2:
				var at := Vector2(-4.0 + depth * 0.62, 24.0 + column * 0.62)
				var crate := RigidBody3D.new()
				crate.name = "Crate"
				crate.mass = 10.0
				crate.position = Vector3(at.x, _smooth_height_at(at) + 0.31 + row * 0.61, at.y)
				_owned(holder, crate)
				var crate_visual := MeshInstance3D.new()
				crate_visual.name = "Mesh"
				crate_visual.mesh = crate_mesh
				crate_visual.material_override = crate_materials[_rng.randi() % crate_materials.size()]
				_owned(crate, crate_visual)
				var crate_body := CollisionShape3D.new()
				crate_body.name = "Shape"
				crate_body.shape = crate_shape
				_owned(crate, crate_body)
				crate.sleeping = true
				crates += 1

	var tire_material := StandardMaterial3D.new()
	tire_material.albedo_color = Color(0.06, 0.06, 0.06)
	tire_material.roughness = 0.9
	var tire_mesh := TorusMesh.new()
	tire_mesh.inner_radius = 0.17
	tire_mesh.outer_radius = 0.37
	tire_mesh.rings = 16
	tire_mesh.ring_segments = 8
	tire_mesh.material = tire_material
	var tire_shape := CylinderShape3D.new()
	tire_shape.radius = 0.37
	tire_shape.height = 0.6

	var stacks: int = 0
	var count: int = _asphalt_line.size()
	for k in range(0, count, 20):
		var p: Vector2 = _asphalt_line[k]
		if p.x > -126.0:
			continue

		var tangent: Vector2 = (_asphalt_line[(k + 1) % count] - _asphalt_line[(k - 1 + count) % count]).normalized()
		var before: Vector2 = _asphalt_line[(k - 12 + count) % count]
		var after: Vector2 = _asphalt_line[(k + 12) % count]
		var turn: float = signf((p - before).cross(after - p))
		var outward: Vector2 = Vector2(-tangent.y, tangent.x) * -turn
		var at: Vector2 = p + outward * 9.5

		var stack := StaticBody3D.new()
		stack.name = "TireStack"
		stack.position = Vector3(at.x, _smooth_height_at(at), at.y)
		_owned(holder, stack)
		for n in 3:
			var tire := MeshInstance3D.new()
			tire.name = "Tire"
			tire.mesh = tire_mesh
			tire.position = Vector3(0.0, 0.1 + n * 0.2, 0.0)
			_owned(stack, tire)
		var stack_shape := CollisionShape3D.new()
		stack_shape.name = "Shape"
		stack_shape.shape = tire_shape
		stack_shape.position = Vector3(0.0, 0.3, 0.0)
		_owned(stack, stack_shape)
		stacks += 1

	print("Props: %d cones, %d crates, %d tire stacks" % [cones, crates, stacks])


func _add_cone(holder: Node3D, at: Vector2, mesh: Mesh, plate: Mesh, shape: Shape3D) -> void:
	var body := RigidBody3D.new()
	body.name = "Cone"
	body.mass = 1.4
	body.position = Vector3(at.x, _smooth_height_at(at) + 0.03, at.y)
	_owned(holder, body)

	var visual := MeshInstance3D.new()
	visual.name = "Mesh"
	visual.mesh = mesh
	visual.position = Vector3(0.0, 0.25, 0.0)
	_owned(body, visual)

	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = plate
	base.position = Vector3(0.0, 0.015, 0.0)
	_owned(body, base)

	var collider := CollisionShape3D.new()
	collider.name = "Shape"
	collider.shape = shape
	collider.position = Vector3(0.0, 0.25, 0.0)
	_owned(body, collider)

	body.sleeping = true


func _water_half(k: int, side: Vector2) -> float:
	var p: Vector2 = _river_line[k]
	var above: float = _river_level[k] + WATER_DEPTH_M + 0.12
	var half: float = WATER_LEAST_HALF_M

	while half < WATER_MOST_HALF_M:
		var near: float = _smooth_height_at(p + side * half)
		if minf(near, _smooth_height_at(p + side * (half + 1.5))) >= above:
			break

		half += 0.5

	return half + 1.5


func _add_water() -> void:
	var keys := PackedInt32Array()
	var sides := PackedVector2Array()
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()

	for k in range(0, _river_line.size(), 4):
		var p: Vector2 = _river_line[k]
		var wet: bool = _smooth_height_at(p) < _river_level[k] + WATER_DEPTH_M + 3.0
		if absf(p.x) > HALF - 4 or not wet:
			continue

		var ahead: Vector2 = _river_line[mini(k + 4, _river_line.size() - 1)]
		var behind: Vector2 = _river_line[maxi(k - 4, 0)]
		var along: Vector2 = (ahead - behind).normalized()
		var side := Vector2(-along.y, along.x)

		keys.append(k)
		sides.append(side)
		left.append(_water_half(k, -side))
		right.append(_water_half(k, side))

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var order := PackedInt32Array()

	var run: float = 0.0
	var last: Vector2 = _river_line[keys[0]]

	for row in keys.size():
		var p: Vector2 = _river_line[keys[row]]
		var before: int = maxi(row - 1, 0)
		var after: int = mini(row + 1, keys.size() - 1)

		run += p.distance_to(last)
		last = p

		var y: float = _river_level[keys[row]] + WATER_DEPTH_M
		for s in [-1.0, 1.0]:
			var halves: PackedFloat32Array = left if s < 0.0 else right
			var half: float = maxf(halves[row], maxf(halves[before], halves[after]))
			var edge: Vector2 = p + sides[row] * half * s

			points.append(Vector3(edge.x, y, edge.y))
			normals.append(Vector3.UP)
			uvs.append(Vector2(0.5 + s * half / 18.0, run / 18.0))

		if row > 0:
			var a: int = (row - 1) * 2
			order.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = order

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ResourceSaver.save(mesh, WATER_MESH_PATH)

	var water := Node3D.new()
	water.name = "River"
	water.set_script(load(WATER_SCRIPT))
	water.set("shape", load(WATER_MESH_PATH))
	water.set("flow_speed_mps", 0.8)
	water.set("murk", 4.0)
	_root.add_child(water, true)
	water.owner = _root


func _road_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(ROAD_SHADER)
	material.set_shader_parameter("markings_tex", load(ROAD_MARKINGS))
	material.set_shader_parameter("albedo_tex", load(SURFACES + "asphalt/diff.jpg"))
	material.set_shader_parameter("normal_tex", load(SURFACES + "asphalt/nor.jpg"))
	material.set_shader_parameter("orm_tex", load(SURFACES + "asphalt/arm.jpg"))
	material.set_shader_parameter("tint", Color(1, 0.98, 0.95))
	material.set_shader_parameter("tile_m", 6.0)
	material.set_shader_parameter("normal_strength", 1.0)
	material.set_shader_parameter("paint_brightness", 0.8)
	material.set_shader_parameter("paint_roughness", 0.6)
	material.set_shader_parameter("verge", true)
	material.set_shader_parameter("verge_tex", load(SURFACES + "gravel/diff.jpg"))
	material.set_shader_parameter("grass_tex", load(SURFACES + "grass/diff.jpg"))
	material.set_shader_parameter("grass_normal_tex", load(SURFACES + "grass/nor.jpg"))
	material.set_shader_parameter("grass_orm_tex", load(SURFACES + "grass/arm.jpg"))
	material.set_shader_parameter("verge_tile_m", 2.5)
	material.set_shader_parameter("grass_tile_m", 24.0)

	return material


func _underside_material() -> ORMMaterial3D:
	var material := ORMMaterial3D.new()
	material.albedo_texture = load(SURFACES + "concrete/diff.jpg")
	material.orm_texture = load(SURFACES + "concrete/arm.jpg")
	material.normal_enabled = true
	material.normal_texture = load(SURFACES + "concrete/nor.jpg")
	material.uv1_scale = Vector3(0.25, 0.25, 0.25)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	return material


func _add_roads() -> Node:
	var holder := Node3D.new()
	holder.name = "Roads"
	_root.add_child(holder, true)
	holder.owner = _root

	var manager := Node3D.new()
	manager.name = "RoadManager"
	manager.set_script(load(ROAD_MANAGER))
	manager.set("material_resource", _road_material())
	manager.set("material_underside", _underside_material())
	manager.set("density", 2.0)
	manager.set("collider_group_name", "surface_asphalt")
	holder.add_child(manager, true)
	manager.owner = _root

	var container := Node3D.new()
	container.name = "AsphaltLoop"
	container.set_script(load(ROAD_CONTAINER))
	manager.add_child(container, true)
	container.owner = _root

	var stride: int = int(ASPHALT["point_m"] / 0.5)
	var count: int = _asphalt_line.size()
	var picks: Array[int] = []
	for k in range(0, count - stride / 2, stride):
		picks.append(k)

	var nodes: Array[Node3D] = []
	for n in picks.size():
		var k: int = picks[n]
		var p: Vector2 = _asphalt_line[k]
		var ahead: int = (k + 4) % count
		var behind: int = (k - 4 + count) % count
		var along := Vector3(
			_asphalt_line[ahead].x - _asphalt_line[behind].x,
			_asphalt_profile[ahead] - _asphalt_profile[behind],
			_asphalt_line[ahead].y - _asphalt_line[behind].y,
		).normalized()
		var x: Vector3 = Vector3.UP.cross(along).normalized()
		var y: Vector3 = along.cross(x).normalized()

		var point := Node3D.new()
		point.name = "Loop_%02d" % n
		point.set_script(load(ROAD_POINT))
		point.transform = Transform3D(Basis(x, y, along), Vector3(p.x, _asphalt_profile[k], p.y))
		var dirs: Array[int] = [2, 1]
		var kinds: Array[int] = [5, 5]
		point.set("traffic_dir", dirs)
		point.set("lanes", kinds)
		point.set("lane_width", 3.75)
		point.set("shoulder_width_l", 1.0)
		point.set("shoulder_width_r", 1.0)
		point.set("gutter_profile", Vector2(1.5, -0.45))
		container.add_child(point, true)
		point.owner = _root
		nodes.append(point)

	for n in nodes.size():
		var point: Node3D = nodes[n]
		var prior: Node3D = nodes[(n - 1 + nodes.size()) % nodes.size()]
		var next: Node3D = nodes[(n + 1) % nodes.size()]
		point.set("prior_mag", point.position.distance_to(prior.position) * 0.34)
		point.set("next_mag", point.position.distance_to(next.position) * 0.34)
		point.set("prior_pt_init", point.get_path_to(prior))
		point.set("next_pt_init", point.get_path_to(next))

	container.call("rebuild_segments", true)

	return container


func _flatten_under(container: Node) -> void:
	var cap := PackedFloat32Array()
	cap.resize(SIZE * SIZE)
	cap.fill(INF)
	var touched := PackedInt32Array()

	for node in container.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		var xform: Transform3D = (node as MeshInstance3D).global_transform
		for surface in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count: int = order.size() if not order.is_empty() else points.size()
			for t in range(0, count - 2, 3):
				var a: Vector3 = xform * points[order[t] if not order.is_empty() else t]
				var b: Vector3 = xform * points[order[t + 1] if not order.is_empty() else t + 1]
				var c: Vector3 = xform * points[order[t + 2] if not order.is_empty() else t + 2]
				_rasterize(a, b, c, cap, touched)

	var band: Dictionary = {}
	for v in touched:
		band[v] = true
		var vi: int = v % SIZE
		var vj: int = v / SIZE
		for dj in range(-8, 9):
			for di in range(-8, 9):
				var i: int = vi + di
				var j: int = vj + dj
				if i >= 0 and j >= 0 and i < SIZE and j < SIZE:
					band[j * SIZE + i] = true

	var cells: Array = band.keys()
	for pass_index in 10:
		for v in cells:
			var vi: int = v % SIZE
			var vj: int = v / SIZE
			var best: float = cap[v]
			for k in 8:
				var di: int = [1, -1, 0, 0, 1, 1, -1, -1][k]
				var dj: int = [0, 0, 1, -1, 1, -1, 1, -1][k]
				var i: int = vi + di
				var j: int = vj + dj
				if i < 0 or j < 0 or i >= SIZE or j >= SIZE:
					continue
				var step: float = 0.6 * (1.0 if k < 4 else 1.4142)
				best = minf(best, cap[j * SIZE + i] + step)
			cap[v] = best

	_cap = cap

	var lowered: int = 0
	for v in cells:
		if cap[v] < _height[v]:
			_height[v] = cap[v]
			lowered += 1

	print("Road flatten: %d road vertices, %d terrain vertices lowered" % [touched.size(), lowered])


func _rasterize(a: Vector3, b: Vector3, c: Vector3, cap: PackedFloat32Array, touched: PackedInt32Array) -> void:
	var min_i: int = maxi(int(floor(minf(a.x, minf(b.x, c.x)))) + HALF, 0)
	var max_i: int = mini(int(ceil(maxf(a.x, maxf(b.x, c.x)))) + HALF, SIZE - 1)
	var min_j: int = maxi(int(floor(minf(a.z, minf(b.z, c.z)))) + HALF, 0)
	var max_j: int = mini(int(ceil(maxf(a.z, maxf(b.z, c.z)))) + HALF, SIZE - 1)

	var area: float = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
	if absf(area) < 0.000001:
		return

	for j in range(min_j, max_j + 1):
		for i in range(min_i, max_i + 1):
			var x: float = i - HALF
			var z: float = j - HALF
			var w0: float = ((b.x - x) * (c.z - z) - (c.x - x) * (b.z - z)) / area
			var w1: float = ((c.x - x) * (a.z - z) - (a.x - x) * (c.z - z)) / area
			var w2: float = 1.0 - w0 - w1
			if w0 < -0.05 or w1 < -0.05 or w2 < -0.05:
				continue
			var y: float = a.y * w0 + b.y * w1 + c.y * w2 - 0.12
			var v: int = j * SIZE + i
			if y < cap[v]:
				if cap[v] == INF:
					touched.append(v)
				cap[v] = y


func _add_grass(terrain: Terrain3D) -> void:
	var colors := PackedVector3Array()
	var density := PackedFloat32Array()
	var height := PackedFloat32Array()
	colors.resize(32)
	density.resize(32)
	height.resize(32)

	for t in TEXTURE_COUNT:
		colors[t] = _paint_color(TEXTURES[t])
		density[t] = GRASS_DENSITY.get(t, 0.0)
		height[t] = GRASS_HEIGHT.get(t, 0.0)

	var blades := ShaderMaterial.new()
	blades.shader = load(GRASS_SHADER)

	for layer: Dictionary in GRASS_LAYERS:
		var mesh: ArrayMesh = _grass_mesh(layer["blades"], layer["segments"], layer["width"], layer["spread"])
		ResourceSaver.save(mesh, layer["mesh"])
		mesh.take_over_path(layer["mesh"])

		var process := (load(PARTICLE_PROCESS) as ShaderMaterial).duplicate(true) as ShaderMaterial
		process.shader = load(GRASS_PROCESS_SHADER)
		process.set_shader_parameter("ruts", false)
		process.set_shader_parameter("texture_filter", -1)
		process.set_shader_parameter("paint_colors", colors)
		process.set_shader_parameter("paint_density", density)
		process.set_shader_parameter("paint_height", height)
		process.set_shader_parameter("min_dist", layer["min_dist"])
		process.set_shader_parameter("position_offset", Vector3.ZERO)
		process.set_shader_parameter("min_scale", Vector3(1.0, 0.22, 1.0))
		process.set_shader_parameter("max_scale", Vector3(1.0, 0.46, 1.0))
		process.set_shader_parameter("clod_scale_boost", 0.12)
		process.set_shader_parameter("distance_fade_ammount", layer["fade"])
		process.set_shader_parameter("surface_slope_min", 0.75)
		ResourceSaver.save(process, layer["process"])
		process.take_over_path(layer["process"])

		var grass := (load(PARTICLES) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
		grass.name = layer["name"]
		terrain.add_child(grass, true)
		grass.owner = _root
		grass.add_to_group(&"rut_receivers", true)
		grass.set("process_material", process)
		grass.set("mesh", mesh)
		grass.set("mesh_material_override", blades)
		grass.set("instance_spacing", layer["spacing"])
		grass.set("cell_width", layer["cell"])
		grass.set("grid_width", layer["grid"])
		grass.set("shadow_mode", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func _paint_color(spec: Dictionary) -> Vector3:
	var image := Image.load_from_file(ProjectSettings.globalize_path(TEXTURE_DIR + spec["file"] + "_alb_ht.webp"))
	image.convert(Image.FORMAT_RGBA8)
	image.resize(16, 16, Image.INTERPOLATE_BILINEAR)

	var total := Color(0.0, 0.0, 0.0)
	for y in 16:
		for x in 16:
			total += image.get_pixel(x, y)

	var tint: Color = spec["color"]
	return Vector3(total.r * tint.r, total.g * tint.g, total.b * tint.b) / 256.0


func _grass_mesh(count: int, segments: int, width: float, spread: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + count

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var order := PackedInt32Array()

	for blade in count:
		var around: float = TAU * (float(blade) + rng.randf_range(-0.3, 0.3)) / count
		var out := Vector3(cos(around), 0.0, sin(around))
		var root: Vector3 = out * rng.randf_range(0.2, 1.0) * spread
		var facing: float = rng.randf_range(0.0, TAU)
		var side := Vector3(cos(facing), 0.0, sin(facing))
		var normal: Vector3 = side.cross(Vector3.UP).normalized()
		var tall: float = rng.randf_range(0.62, 1.0)
		var lean: float = rng.randf_range(0.12, 0.38) * tall
		var wide: float = width * rng.randf_range(0.75, 1.25)
		var tag: float = rng.randf()
		var first: int = points.size()

		for row in segments:
			var t: float = float(row) / segments
			var middle: Vector3 = root + Vector3.UP * t * tall + out * lean * t * t
			var half: float = wide * 0.5 * pow(1.0 - t, 0.7)
			for edge in [-1.0, 1.0]:
				points.append(middle + side * half * edge)
				normals.append(normal)
				uvs.append(Vector2(tag, t))

		points.append(root + Vector3.UP * tall + out * lean)
		normals.append(normal)
		uvs.append(Vector2(tag, 1.0))

		for row in segments - 1:
			var at: int = first + row * 2
			order.append_array([at, at + 1, at + 3, at, at + 3, at + 2])

		var last: int = first + (segments - 1) * 2
		order.append_array([last, last + 1, points.size() - 1])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = order

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_scene_nodes(terrain: Terrain3D) -> void:
	var k: int = (SPAWN_INDEX * int(ASPHALT["point_m"] / 0.5) + int(ASPHALT["point_m"] / 0.5) / 2) % _asphalt_line.size()
	var spawn: Vector2 = _asphalt_line[k]
	var ahead: Vector2 = _asphalt_line[(k + 6) % _asphalt_line.size()]
	var facing := Vector3(ahead.x - spawn.x, 0.0, ahead.y - spawn.y).normalized()
	var side := Vector3(-facing.z, 0.0, facing.x)
	var place := Vector3(spawn.x, _asphalt_profile[k] + 1.2, spawn.y) + side * 1.9

	var vehicle := (load(VEHICLE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	vehicle.name = "Vehicle"
	vehicle.transform = Transform3D(Basis.looking_at(facing), place)
	_root.add_child(vehicle, true)
	vehicle.owner = _root

	var telemetry := (load(TELEMETRY) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	telemetry.name = "Telemetry"
	_root.add_child(telemetry, true)
	telemetry.owner = _root
	_root.move_child(telemetry, 0)
	_root.set_editable_instance(telemetry, true)
	_link(telemetry.get_node("UI"), "vehicle", vehicle)
	_link(telemetry.get_node("UI"), "telemetry", telemetry.get_node("TelemetryData"))
	_link(telemetry.get_node("UI"), "weight_transfer", telemetry.get_node("WeightTransferData"))
	_link(telemetry.get_node("TelemetryData"), "vehicle", vehicle)
	_link(telemetry.get_node("WeightTransferData"), "vehicle", vehicle)
	_link(telemetry.get_node("Logger"), "telemetry", telemetry.get_node("TelemetryData"))

	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.transform = Transform3D(vehicle.transform.basis, vehicle.position - facing * 6.0 + Vector3.UP * 2.0)
	camera.current = true
	camera.set_script(load(CAMERA_SCRIPT))
	_root.add_child(camera, true)
	camera.owner = _root
	_root.move_child(camera, 1)
	_link(camera, "target_vehicle", vehicle)

	var environment := Node3D.new()
	environment.name = "Environment"
	_root.add_child(environment, true)
	environment.owner = _root
	_root.move_child(environment, 2)

	var sun := DirectionalLight3D.new()
	sun.name = "DirectionalLight3D"
	sun.transform = Transform3D(Basis.looking_at(Vector3(0.45, -0.46, -0.77).normalized(), Vector3.UP), Vector3.ZERO)
	sun.light_color = Color(0.9098039, 0.9529412, 1.0)
	sun.light_energy = 2.45
	sun.shadow_enabled = true
	sun.set_script(load(SUN_SCRIPT))
	environment.add_child(sun, true)
	sun.owner = _root

	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.2, 0.42, 0.76)
	sky_material.sky_horizon_color = Color(0.7, 0.8, 0.92)
	sky_material.sky_curve = 0.17
	sky_material.ground_horizon_color = Color(0.64, 0.74, 0.86)
	sky_material.ground_bottom_color = Color(0.42, 0.48, 0.55)
	var sky := Sky.new()
	sky.sky_material = sky_material

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.74, 0.88)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	environment.add_child(world_env, true)
	world_env.owner = _root

	var traffic := Node3D.new()
	traffic.name = "Traffic"
	traffic.set_script(load(TRAFFIC_SCRIPT))
	traffic.set("car_count", TRAFFIC_CARS)
	traffic.set("full_physics_m", 70.0)
	traffic.set("use_dirt_roads", false)
	_root.add_child(traffic, true)
	traffic.owner = _root

	_root.move_child(vehicle, 3)
	_root.move_child(terrain, 4)


func _link(node: Node, property: String, target: Node) -> void:
	node.set(property, target)
