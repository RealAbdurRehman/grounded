class_name CrashAudio
extends Node3D

const FOLDER: String = "res://assets/audio/impacts/"

const HIT_FROM_MPS: float = 0.5
const LIGHT_TO_MPS: float = 3.0
const MEDIUM_TO_MPS: float = 9.0
const FULL_MPS: float = 24.0

const LEAST_DB: float = -18.0
const MIN_GAP_S: float = 0.08

const HIT_DB: float = -18.0
const TAIL_DB: float = -16.0
const TAIL_LAG_S: float = 0.12

const GLASS_DB: float = -14.0
const GLASS_LAG_S: float = 0.03

const GLASS_FROM_MPS: float = 7.0
const BIG_GLASS_MPS: float = 12.0

const VOICES: int = 8

const UNIT_M: float = 14.0
const REACH_M: float = 260.0

const MUFFLE_HZ: float = 9000.0
const MUFFLE_DB: float = -18.0

const SCRAPE_DB: float = -17.0
const SCRAPE_LAYERS: Array[StringName] = [&"scrape_grind", &"scrape_high"]

const SCRAPE_FROM_W: float = 400.0
const SCRAPE_FULL_W: float = 60000.0

const SCRAPE_HIGH_FROM_MPS: float = 9.0
const SCRAPE_HIGH_TO_MPS: float = 22.0

const SCRAPE_SLOW_MPS: float = 2.0
const SCRAPE_MOVING_FROM_MPS: float = 0.8
const SCRAPE_MOVING_TO_MPS: float = 3.0
const SCRAPE_FAST_MPS: float = 25.0

const SCRAPE_SMOOTH_S: float = 0.07
const SCRAPE_STOP_S: float = 0.6
const SCRAPE_SILENT_DB: float = -80.0

const HEAR_M: float = 150.0

const SIZES: Dictionary = {
	"hit_light": 3,
	"hit_medium": 3,
	"hit_heavy": 3,
	"tail": 2,
}

const GLASS_FILES: Dictionary = {
	"glass_small": [0, 1],
	"glass_big": [2, 3],
}

static var _streams: Dictionary = { }

var _car: RoadCar

var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice: int = 0

var _last_pick: Dictionary = { }
var _gap_s: float = 0.0

var _layers: Array[AudioStreamPlayer3D] = []
var _levels: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _quiet_s: float = 0.0


func _init(car: RoadCar) -> void:
	_car = car
	name = "CrashAudio"


func _ready() -> void:
	AudioMix.setup()
	_load_streams()
	_car.deformer.crashed.connect(_on_crash)


func _process(delta: float) -> void:
	_gap_s = maxf(_gap_s - delta, 0.0)

	if _car.scraping == null:
		return

	var power: float = _car.scraping.rub_power_w
	var speed: float = _car.scraping.rub_speed_mps

	if power < SCRAPE_FROM_W and _layers.is_empty():
		return

	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(_car.global_position) > HEAR_M:
		power = 0.0

	_run_scrape(power, speed, delta)


func _load_streams() -> void:
	for group: String in SIZES:
		for i in range(SIZES[group]):
			stream("%s_%d" % [group, i])

	for files: Array in GLASS_FILES.values():
		for i: int in files:
			stream("glass_%d" % i)

	for file in SCRAPE_LAYERS:
		stream(String(file))


func stream(file: String) -> AudioStream:
	if not _streams.has(file):
		_streams[file] = load(FOLDER + file + ".wav")

	return _streams[file]


func _on_crash(points: PackedVector3Array, _push: Vector3, delta_v: float) -> void:
	var volume: float = AudioMix.settings.impact_volume
	if delta_v < HIT_FROM_MPS or volume <= 0.0 or _gap_s > 0.0 or points.is_empty():
		return

	_gap_s = MIN_GAP_S

	var at: Vector3 = Vector3.ZERO
	for point in points:
		at += point

	at /= float(points.size())

	var size: String = "light"
	if delta_v >= MEDIUM_TO_MPS:
		size = "heavy"
	elif delta_v >= LIGHT_TO_MPS:
		size = "medium"

	var level_db: float = clampf(20.0 * log(delta_v / FULL_MPS) / log(10.0), LEAST_DB, 0.0)
	level_db += linear_to_db(volume)

	var heavy: float = clampf(pow(1400.0 / maxf(_car.mass, 400.0), 0.15), 0.9, 1.1)
	var pitch: float = randf_range(0.94, 1.06) * heavy

	_shoot(_pick("hit_" + size), at, level_db + HIT_DB, pitch)

	if size != "light":
		var tail_db: float = level_db + TAIL_DB + (3.0 if size == "heavy" else 0.0)
		_later(TAIL_LAG_S, _pick("tail"), at, tail_db, randf_range(0.9, 1.05) * heavy)

	if delta_v >= GLASS_FROM_MPS and GameSettings.body_damage():
		var chance: float = clampf(inverse_lerp(GLASS_FROM_MPS, FULL_MPS, delta_v), 0.3, 1.0)
		if randf() < chance:
			var kind: String = "glass_big" if delta_v >= BIG_GLASS_MPS else "glass_small"
			var file: String = "glass_%d" % GLASS_FILES[kind].pick_random()
			_later(GLASS_LAG_S, file, at, level_db + GLASS_DB, randf_range(0.92, 1.08))


func _pick(group: String) -> String:
	var count: int = SIZES[group]
	var index: int = randi() % count
	if count > 1 and index == _last_pick.get(group, -1):
		index = (index + 1) % count

	_last_pick[group] = index

	return "%s_%d" % [group, index]


func _later(lag_s: float, file: String, at: Vector3, db: float, pitch: float) -> void:
	get_tree().create_timer(lag_s).timeout.connect(_shoot.bind(file, at, db, pitch))


func _shoot(file: String, at: Vector3, db: float, pitch: float) -> void:
	if _voices.size() < VOICES:
		_voices.append(_make_player())

	var player: AudioStreamPlayer3D = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES

	player.stream = stream(file)
	player.position = at
	player.volume_db = db
	player.pitch_scale = pitch
	player.play()


func _make_player() -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = AudioMix.IMPACTS
	player.unit_size = UNIT_M
	player.max_distance = REACH_M
	player.attenuation_filter_cutoff_hz = MUFFLE_HZ
	player.attenuation_filter_db = MUFFLE_DB
	player.area_mask = 0
	add_child(player)

	return player


func _run_scrape(power: float, speed: float, delta: float) -> void:
	var amount: float = 0.0
	if power > SCRAPE_FROM_W:
		amount = clampf(
			(log(power) - log(SCRAPE_FROM_W)) / (log(SCRAPE_FULL_W) - log(SCRAPE_FROM_W)),
			0.0,
			1.0,
		)

	amount *= smoothstep(SCRAPE_MOVING_FROM_MPS, SCRAPE_MOVING_TO_MPS, speed)
	amount *= AudioMix.settings.impact_volume

	var pace: float = clampf(inverse_lerp(SCRAPE_SLOW_MPS, SCRAPE_FAST_MPS, speed), 0.0, 1.0)

	var wanted := PackedFloat32Array(
		[
			amount * smoothstep(0.03, 0.4, amount),
			amount * amount * smoothstep(SCRAPE_HIGH_FROM_MPS, SCRAPE_HIGH_TO_MPS, speed),
		],
	)

	if _layers.is_empty():
		for file in SCRAPE_LAYERS:
			var player: AudioStreamPlayer3D = _make_player()
			player.stream = stream(String(file))
			player.volume_db = SCRAPE_SILENT_DB
			player.play(randf() * 0.5)
			_layers.append(player)

	var blend: float = 1.0 - exp(-delta / SCRAPE_SMOOTH_S)
	var heard: float = 0.0

	for i in range(_layers.size()):
		_levels[i] = lerpf(_levels[i], wanted[i], blend)
		heard = maxf(heard, _levels[i])

		var player: AudioStreamPlayer3D = _layers[i]
		player.volume_db = (
			SCRAPE_DB + linear_to_db(_levels[i]) if _levels[i] > 0.001 else SCRAPE_SILENT_DB
		)
		player.pitch_scale = lerpf(0.93, 1.1, pace)

	if heard > 0.001:
		_quiet_s = 0.0
	else:
		_quiet_s += delta
		if _quiet_s > SCRAPE_STOP_S:
			for player in _layers:
				player.queue_free()

			_layers.clear()
