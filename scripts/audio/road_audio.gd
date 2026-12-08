class_name RoadAudio
extends Node

const FOLDER: String = "res://assets/audio/surfaces/"

const LOOPS: Array[StringName] = [
	&"asphalt", &"rumble", &"gravel", &"stones", &"dirt", &"grass",
	&"sand", &"mud", &"skid", &"scrub", &"wade", &"water_roll",
]

const ROLL_DB: Dictionary = {
	"asphalt": { &"asphalt": -19.0, &"rumble": -17.0 },
	"concrete": { &"asphalt": -17.0, &"rumble": -18.0 },
	"gravel": { &"gravel": -11.0, &"stones": -16.0 },
	"dirt": { &"dirt": -12.0, &"stones": -25.0 },
	"grass": { &"grass": -11.0 },
	"sand": { &"sand": -15.0 },
	"mud": { &"mud": -12.0 },
	"snow": { &"grass": -17.0 },
	"ice": { &"asphalt": -27.0 },
}

const DB_PER_TENFOLD_SPEED: Dictionary = {
	"asphalt": 35.0,
	"concrete": 35.0,
	"gravel": 18.0,
	"dirt": 18.0,
	"grass": 16.0,
	"sand": 15.0,
	"mud": 15.0,
	"snow": 16.0,
	"ice": 32.0,
}

const REFERENCE_MPS: float = 25.0
const MOST_ROLL: float = 1.6
const STILL_MPS: float = 0.4

const SKID_DB: float = -13.0
const SCRUB_DB: float = -16.0
const LOOSE_SKID_DB: float = -11.0
const WET_SKID_DB: float = -20.0

const SKID_FROM: float = 0.95
const SKID_TO: float = 2.2
const SLIDE_LEAST_W: float = 1500.0
const SLIDE_FULL_W: float = 40000.0

const WADE_DB: float = -12.0
const SPRAY_DB: float = -15.0
const WET_ROAD_DB: float = -29.0
const FULL_CHURN_W: float = 60000.0
const THRASH_FROM_W: float = 2000.0
const THRASH_TO_W: float = 30000.0
const LAPPING: float = 0.07
const DEEP_M: float = 0.12

const SPLASH_DB: float = -15.0
const SURGE_DB: float = -24.0
const FALLBACK_DB: float = -24.0
const STRIKE_LEAST_MPS: float = 0.5
const STRIKE_LEAST_J: float = 15.0
const FULL_SPLASH_J: float = 25000.0
const MEDIUM_SPLASH_J: float = 800.0
const BIG_SPLASH_J: float = 4000.0
const GATHER_S: float = 0.05
const SPLASH_REST_S: float = 0.18
const STRIKE_FADE_S: float = 0.25
const SPRAY_UP_SHARE: float = 0.55
const SPLASHES_PER_SIZE: int = 3
const SURGE_MPS: float = 6.0
const DRY_S: float = 0.8

const PEBBLE_DB: float = -19.0
const PEBBLES: int = 8
const PEBBLES_PER_S: float = 9.0
const PEBBLE_MPS: float = 16.0

const THUMP_DB: float = -12.0
const THUMP_FROM_MPS: float = 1.5
const THUMP_FULL_MPS: float = 4.5
const THUMP_REST_S: float = 0.14
const THUMPS: int = 3

const SKIDS: int = 4

const RISE_S: float = 0.05
const FALL_S: float = 0.12
const HEAR_FULL_M: float = 6.0
const SILENT: float = 0.0004

var _vehicle: Vehicle

var _players: Dictionary[StringName, AudioStreamPlayer] = { }
var _wanted: Dictionary[StringName, float] = { }
var _levels: Dictionary[StringName, float] = { }

var _shots: AudioStreamPlayer
var _skids: Array[AudioStream] = []
var _splashes: Array[AudioStream] = []
var _surges: Array[AudioStream] = []
var _fallbacks: Array[AudioStream] = []
var _pebbles: Array[AudioStream] = []
var _thumps: Array[AudioStream] = []

var _strike_j: float = 0.0
var _strike_mps: float = 0.0
var _gather_s: float = 0.0
var _splash_rest_s: float = 0.0
var _falling: Array[Vector2] = []
var _dry_s: float = 0.0
var _from_dry: bool = false

var _pebble_rate: float = 0.0
var _pebble_mps: float = 0.0

var _bump_mps: Dictionary[Wheel, float] = { }
var _bump_rest_s: Dictionary[Wheel, float] = { }

var _roll_pitch: float = 1.0
var _skid_pitch: float = 1.0


func _init(vehicle: Vehicle) -> void:
	_vehicle = vehicle
	name = "Road"


static func stream(loop: StringName) -> AudioStream:
	var file: StringName = &"skid_0" if loop == &"skid" else loop

	return load(FOLDER + "%s.wav" % file)


static func surface_key(surface: SurfaceType) -> String:
	var key: String = surface.label.to_lower().trim_prefix("wet ")

	return key if ROLL_DB.has(key) else "asphalt"


static func is_hard(surface: SurfaceType) -> bool:
	return surface.mark_scale > 0.0


static func rolling_amount(key: String, speed: float) -> float:
	if speed <= STILL_MPS:
		return 0.0

	var amount: float = pow(speed / REFERENCE_MPS, DB_PER_TENFOLD_SPEED[key] / 20.0)

	return minf(amount, MOST_ROLL) * smoothstep(STILL_MPS, STILL_MPS * 3.0, speed)


func _ready() -> void:
	AudioMix.setup()

	for loop in LOOPS:
		var player := AudioStreamPlayer.new()
		player.stream = stream(loop)
		player.bus = AudioMix.TIRES
		player.volume_db = EngineVoice.SILENT_DB
		add_child(player)
		player.play(randf() * player.stream.get_length())

		_players[loop] = player
		_levels[loop] = 0.0
		_wanted[loop] = 0.0

	_skids = _load_set("skid", SKIDS)
	_splashes = _load_set("splash", SPLASHES_PER_SIZE * 3)
	_surges = _load_set("surge", 2)
	_fallbacks = _load_set("fallback", 2)
	_pebbles = _load_set("pebble", PEBBLES)
	_thumps = _load_set("thump", THUMPS)

	var layers := AudioStreamPolyphonic.new()
	layers.polyphony = 16

	_shots = AudioStreamPlayer.new()
	_shots.stream = layers
	_shots.bus = AudioMix.TIRES
	add_child(_shots)
	_shots.play()

	_vehicle.water.struck.connect(_on_water_struck)


func _load_set(prefix: String, count: int) -> Array[AudioStream]:
	var sounds: Array[AudioStream] = []
	for i in range(count):
		sounds.append(load(FOLDER + "%s_%d.wav" % [prefix, i]))

	return sounds


func _physics_process(_delta: float) -> void:
	for wheel in _vehicle.wheels:
		if wheel.is_grounded and not wheel.detached:
			_bump_mps[wheel] = maxf(_bump_mps.get(wheel, 0.0), wheel.hub_speed())


func _process(delta: float) -> void:
	for loop in LOOPS:
		_wanted[loop] = 0.0

	_pebble_rate = 0.0
	_pebble_mps = 0.0

	var near: float = _nearness()
	var fastest: float = 0.0
	var slipping_most: float = 0.0
	var deepest: float = 0.0

	for wheel in _vehicle.wheels:
		if wheel.detached:
			continue

		deepest = maxf(deepest, wheel.water_depth_m)
		_thump(wheel, delta, near)

		if not wheel.is_grounded:
			continue

		var rim: float = absf(wheel.angular_velocity_rad_s) * wheel.suspension_config.wheel_radius
		var speed: float = maxf(wheel.ground_speed_mps, rim)

		fastest = maxf(fastest, speed)
		slipping_most = maxf(slipping_most, _add_wheel(wheel, speed, rim))

	_add_water()
	_pick_skid()
	_throw_pebbles(delta, near)
	_splash(delta, near)
	_dry_s = 0.0 if deepest > 0.0 else _dry_s + delta

	var settings: AudioMix.Settings = AudioMix.settings
	var volume: float = settings.tire_volume * near

	for loop in LOOPS:
		var target: float = sqrt(_wanted[loop]) * volume
		var time_s: float = RISE_S if target > _levels[loop] else FALL_S
		_levels[loop] = lerpf(_levels[loop], target, 1.0 - exp(-delta / time_s))
		_players[loop].volume_db = linear_to_db(maxf(_levels[loop], SILENT * 0.25))
		_players[loop].stream_paused = _levels[loop] < SILENT and target < SILENT

	_roll_pitch = lerpf(_roll_pitch, lerpf(0.78, 1.18, clampf(fastest / 38.0, 0.0, 1.0)), 0.15)
	_skid_pitch = lerpf(_skid_pitch, lerpf(0.9, 1.12, clampf(slipping_most / 20.0, 0.0, 1.0)), 0.1)

	for loop in LOOPS:
		_players[loop].pitch_scale = _skid_pitch if loop == &"skid" or loop == &"scrub" else _roll_pitch

	_players[&"wade"].pitch_scale = 1.0
	_players[&"water_roll"].pitch_scale = lerpf(0.9, 1.1, clampf(fastest / 25.0, 0.0, 1.0))


func _pick_skid() -> void:
	if _levels[&"skid"] >= SILENT or _wanted[&"skid"] <= 0.0:
		return

	var player: AudioStreamPlayer = _players[&"skid"]
	player.stream = _skids.pick_random()
	player.stream_paused = false
	player.play()


func _add(loop: StringName, db: float, amount: float) -> void:
	var level: float = db_to_linear(db) * amount
	_wanted[loop] += level * level


func _add_wheel(wheel: Wheel, speed: float, rim: float) -> float:
	var surface: SurfaceType = wheel.surface
	var key: String = surface_key(surface)

	var static_n: float = _vehicle.mass * 9.81 / float(_vehicle.wheels.size())
	var load_share: float = sqrt(clampf(wheel.normal_load_n / static_n, 0.0, 2.0))
	var share: float = load_share / sqrt(float(_vehicle.wheels.size()))

	var rolling: float = rolling_amount(key, speed)
	var drowned: float = 1.0 - 0.75 * smoothstep(0.0, DEEP_M, wheel.water_depth_m)
	var layers: Dictionary = ROLL_DB[key]
	for loop: StringName in layers:
		_add(loop, layers[loop], rolling * share * drowned)

	var submerged: bool = wheel.water_depth_m > 0.02

	if surface.is_wet and not submerged:
		_add(&"water_roll", WET_ROAD_DB, rolling * share)

	if not submerged and (key == "gravel" or key == "dirt"):
		var stony: float = 1.0 if key == "gravel" else 0.3
		_pebble_rate += stony * share * 0.5 * clampf(speed / PEBBLE_MPS, 0.0, 1.0)
		_pebble_mps = maxf(_pebble_mps, speed)

	var aside: float = wheel.ground_speed_mps * absf(sin(wheel.slip_angle_rad))
	var forward: float = absf(rim - wheel.ground_speed_mps * absf(cos(wheel.slip_angle_rad)))
	var slip_mps: float = Vector2(aside, forward).length()

	var excess: float = Vector2(
		wheel.slip_ratio / maxf(wheel.kappa_peak(), 0.02),
		wheel.slip_angle_rad / maxf(wheel.alpha_peak(), 0.02),
	).length()

	var power: float = clampf(
		log(maxf(wheel.sliding_power_w, 1.0) / SLIDE_LEAST_W) / log(SLIDE_FULL_W / SLIDE_LEAST_W),
		0.0,
		1.2,
	)

	var sliding: float = smoothstep(SKID_FROM, SKID_TO, excess) * power
	if sliding <= 0.0 or submerged:
		return slip_mps

	if surface.is_wet:
		_add(&"water_roll", WET_SKID_DB, sliding * share * 2.0)
	elif is_hard(surface):
		var squeal: float = smoothstep(0.35, 0.9, sliding)
		_add(&"skid", SKID_DB, sliding * squeal * share * 2.0)
		_add(&"scrub", SCRUB_DB, sliding * (1.0 - 0.6 * squeal) * share * 2.0)
	else:
		for loop: StringName in layers:
			_add(loop, LOOSE_SKID_DB, sliding * share * 2.0)

	return slip_mps


func _add_water() -> void:
	var water: Water = _vehicle.water

	if water.depth_m > DEEP_M:
		_add(&"wade", WADE_DB, LAPPING * smoothstep(DEEP_M, 0.4, water.depth_m))

	if water.churn_w <= 0.0:
		return

	var churn: float = pow(clampf(water.churn_w / FULL_CHURN_W, 0.0, 2.0), 0.35)
	var thrash: float = smoothstep(THRASH_FROM_W, THRASH_TO_W, water.churn_w)

	_add(&"wade", WADE_DB, churn * (1.0 - 0.6 * thrash))
	_add(&"water_roll", SPRAY_DB, churn * thrash)


func _on_water_struck(speed_mps: float, area_m2: float) -> void:
	if speed_mps < STRIKE_LEAST_MPS:
		return

	if _strike_j <= 0.0:
		_gather_s = GATHER_S
		_strike_mps = 0.0
		_from_dry = _dry_s > DRY_S

	_strike_j += 0.5 * Water.DENSITY * pow(area_m2, 1.5) * speed_mps * speed_mps
	_strike_mps = maxf(_strike_mps, speed_mps)


func _splash(delta: float, near: float) -> void:
	_splash_rest_s -= delta
	_step_fallback(delta, near)

	if _strike_j <= 0.0:
		return

	_gather_s -= delta
	if _gather_s > 0.0 or _splash_rest_s > 0.0:
		return

	var energy: float = _strike_j
	_strike_j = 0.0

	if energy < STRIKE_LEAST_J:
		return

	_splash_rest_s = SPLASH_REST_S

	var amount: float = minf(sqrt(energy / FULL_SPLASH_J), 1.2)
	var size: int = 0
	if energy > BIG_SPLASH_J:
		size = 2
	elif energy > MEDIUM_SPLASH_J:
		size = 1

	var pitch: float = clampf(pow(energy / 2000.0, -0.07), 0.8, 1.25) * randf_range(0.95, 1.05)
	var splash: AudioStream = _splashes[size * SPLASHES_PER_SIZE + randi() % SPLASHES_PER_SIZE]
	_play_shot(splash, SPLASH_DB, amount * near, pitch)

	if size > 0:
		var flight_s: float = 2.0 * _strike_mps * SPRAY_UP_SHARE / 9.81
		_falling.append(Vector2(clampf(flight_s, 0.2, 1.4), amount))

	var driving_in: bool = _from_dry and _vehicle.linear_velocity.length() > SURGE_MPS
	if size == 2 and driving_in:
		_play_shot(_surges.pick_random(), SURGE_DB, amount * near, randf_range(0.92, 1.08))
		_from_dry = false


func _step_fallback(delta: float, near: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		_falling[i].x -= delta
		if _falling[i].x > 0.0:
			continue

		_play_shot(_fallbacks.pick_random(), FALLBACK_DB, _falling[i].y * near, randf_range(0.9, 1.1))
		_falling.remove_at(i)


func _thump(wheel: Wheel, delta: float, near: float) -> void:
	var closing: float = _bump_mps.get(wheel, 0.0)
	_bump_mps[wheel] = 0.0
	_bump_rest_s[wheel] = _bump_rest_s.get(wheel, 0.0) - delta

	if closing < THUMP_FROM_MPS or _bump_rest_s[wheel] > 0.0:
		return

	_bump_rest_s[wheel] = THUMP_REST_S

	var amount: float = clampf(
		(closing - THUMP_FROM_MPS) / (THUMP_FULL_MPS - THUMP_FROM_MPS),
		0.0,
		1.0,
	)
	var pitch: float = lerpf(1.15, 0.85, amount) * randf_range(0.93, 1.07)
	var cushion: float = 0.35 if wheel.water_depth_m > 0.0 else 1.0
	_play_shot(_thumps.pick_random(), THUMP_DB, lerpf(0.15, 1.0, amount) * cushion * near, pitch)


func _throw_pebbles(delta: float, near: float) -> void:
	if randf() >= _pebble_rate * PEBBLES_PER_S * delta:
		return

	var hit: float = clampf(_pebble_mps / PEBBLE_MPS, 0.2, 1.3)
	_play_shot(
		_pebbles.pick_random(),
		PEBBLE_DB + randf_range(-7.0, 0.0),
		hit * near,
		randf_range(0.75, 1.25),
	)


func _play_shot(shot: AudioStream, db: float, amount: float, pitch: float) -> void:
	var volume: float = AudioMix.settings.tire_volume * amount
	if volume <= SILENT:
		return

	var playback := _shots.get_stream_playback() as AudioStreamPlaybackPolyphonic
	playback.play_stream(shot, 0.0, db + linear_to_db(volume), pitch)


func _nearness() -> float:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return 1.0

	var gap: float = camera.global_position.distance_to(_vehicle.global_position)

	return minf(HEAR_FULL_M / maxf(gap, 0.1), 1.0)
