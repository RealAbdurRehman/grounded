class_name TrafficAudio
extends Node

const MOST_CARS: int = 5
const HEAR_M: float = 70.0
const KEEP_M: float = 85.0

const SORT_S: float = 0.25

const ENGINE_DB: float = -1.0
const ROLL_DB: float = -14.0
const SKID_DB: float = -6.0

const SKID_FROM_W: float = 5000.0
const SKID_TO_W: float = 35000.0

const RPM_SMOOTH_S: float = 0.07
const POWER_SMOOTH_S: float = 0.08

const SHIFT_CUT_S: float = 0.2
const SHIFT_GAP_S: float = 0.5

const FADE_S: float = 0.35


class Heard extends RefCounted:
	var car: AICar
	var driver: AIDriver

	var voice: EngineVoice
	var roll: AudioStreamPlayer3D
	var skid: AudioStreamPlayer3D

	var surface: String = ""

	var rpm: float = 800.0
	var power: float = 0.0

	var gear: int = 2
	var shift_s: float = 0.0

	var fade: float = 0.0
	var wanted: bool = true


var _traffic: Traffic
var _heard: Array[Heard] = []
var _sort_s: float = 0.0


func _init(traffic: Traffic) -> void:
	_traffic = traffic
	name = "Audio"


func _ready() -> void:
	AudioMix.setup()


func _physics_process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return

	if camera.doppler_tracking == Camera3D.DOPPLER_TRACKING_DISABLED:
		camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP

	_sort_s -= delta
	if _sort_s <= 0.0:
		_sort_s = SORT_S
		_choose(camera.global_position)

	for i in range(_heard.size() - 1, -1, -1):
		var heard: Heard = _heard[i]
		if not is_instance_valid(heard.car):
			heard.voice.queue_free()
			_heard.remove_at(i)

			continue

		heard.fade = move_toward(heard.fade, 1.0 if heard.wanted else 0.0, delta / FADE_S)
		if heard.fade <= 0.0 and not heard.wanted:
			heard.voice.queue_free()
			_heard.remove_at(i)

			continue

		_run(heard, delta)


func _choose(ear: Vector3) -> void:
	var near: Array = []
	var known: Dictionary = { }
	for heard in _heard:
		heard.wanted = false
		if is_instance_valid(heard.car):
			known[heard.car] = heard

	for driver in _traffic.drivers:
		var car: AICar = driver.car
		var gap: float = car.global_position.distance_to(ear)
		if driver.is_broken() or gap > (KEEP_M if known.has(car) else HEAR_M):
			continue

		near.append([gap - (5.0 if known.has(car) else 0.0), driver])

	near.sort_custom(
		func(a: Array, b: Array) -> bool:
			return a[0] < b[0],
	)

	for i in range(mini(near.size(), MOST_CARS)):
		var driver: AIDriver = near[i][1]
		if known.has(driver.car):
			(known[driver.car] as Heard).wanted = true
		else:
			_add(driver)


func _add(driver: AIDriver) -> void:
	var car: AICar = driver.car
	var bank: EngineBank = EngineBank.of(car.model.spec)
	if bank == null:
		return

	var heard := Heard.new()
	heard.car = car
	heard.driver = driver
	heard.gear = _gear_for(car)
	heard.rpm = _engine_rpm(car, heard.gear)

	var voice := EngineVoice.new(bank, AudioMix.TRAFFIC, true)
	voice.position = car.global_position
	add_child(voice)

	heard.voice = voice
	heard.roll = _tire_player(voice)
	heard.skid = _tire_player(voice)
	heard.skid.stream = RoadAudio.stream(&"skid")
	heard.skid.play()
	_heard.append(heard)


func _gear_for(car: AICar) -> int:
	var gear: int = car.model.first_gear
	while gear < car.model.gears.size() - 1 and _road_rpm(car, gear) > car.model.upshift_rpm:
		gear += 1

	return gear


func _road_rpm(car: AICar, gear: int) -> float:
	var model: AICarModel = car.model
	var ratio: float = model.gears[gear] * model.final_drive

	return absf(car.speed_mps / model.corners[0].radius * ratio) * 60.0 / TAU


func _engine_rpm(car: AICar, gear: int) -> float:
	var engine: EngineConfig = car.model.engine
	var rpm: float = _road_rpm(car, 0 if car.reversing else gear)
	var floor_rpm: float = lerpf(engine.idle_rpm, AICar.LAUNCH_RPM, car.throttle)

	return clampf(maxf(rpm, floor_rpm), engine.idle_rpm, engine.rev_limiter_rpm)


func _shift(heard: Heard) -> void:
	var model: AICarModel = heard.car.model
	var rpm: float = _road_rpm(heard.car, heard.gear)
	var step: int = 0

	if rpm > model.upshift_rpm and heard.gear < model.gears.size() - 1:
		step = 1
	elif rpm < model.upshift_rpm * AICar.DOWNSHIFT_SHARE and heard.gear > model.first_gear:
		step = -1

	if step != 0:
		heard.gear += step
		heard.shift_s = SHIFT_CUT_S


func _run(heard: Heard, delta: float) -> void:
	var car: AICar = heard.car

	heard.shift_s -= delta
	if heard.shift_s < SHIFT_CUT_S - SHIFT_GAP_S and not car.reversing:
		_shift(heard)

	var pedal: float = 0.0 if heard.shift_s > 0.0 else clampf(car.throttle, 0.0, 1.0)
	heard.power = lerpf(heard.power, pedal, 1.0 - exp(-delta / POWER_SMOOTH_S))
	heard.rpm = lerpf(heard.rpm, _engine_rpm(car, heard.gear), 1.0 - exp(-delta / RPM_SMOOTH_S))

	var level: float = (
		db_to_linear(ENGINE_DB) * heard.fade * lerpf(0.75, 1.0, heard.power)
		* AudioMix.settings.traffic_volume
	)

	heard.voice.global_position = car.global_position
	heard.voice.run(heard.rpm, heard.power, 0.0, level)
	_run_tires(heard)


func _tire_player(parent: Node3D) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = AudioMix.TRAFFIC
	player.unit_size = EngineVoice.UNIT_M
	player.max_distance = EngineVoice.REACH_M
	player.attenuation_filter_cutoff_hz = EngineVoice.MUFFLE_HZ
	player.attenuation_filter_db = EngineVoice.MUFFLE_DB
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	player.area_mask = 0
	player.volume_db = EngineVoice.SILENT_DB
	parent.add_child(player)

	return player


func _run_tires(heard: Heard) -> void:
	var car: AICar = heard.car
	var surface: String = RoadAudio.surface_key(car.wheels[0].surface)
	if surface != heard.surface:
		heard.surface = surface
		var layers: Dictionary = RoadAudio.ROLL_DB[surface]
		heard.roll.stream = RoadAudio.stream(layers.keys()[0])
		heard.roll.play()

	var speed: float = absf(car.speed_mps)
	var volume: float = heard.fade * AudioMix.settings.traffic_volume * AudioMix.settings.tire_volume

	var rolling: float = RoadAudio.rolling_amount(surface, speed)
	heard.roll.volume_db = ROLL_DB + linear_to_db(maxf(rolling * volume, 0.0001))
	heard.roll.pitch_scale = lerpf(0.78, 1.18, clampf(speed / 38.0, 0.0, 1.0))

	var sliding: float = 0.0
	if not car.on_rails:
		sliding = smoothstep(SKID_FROM_W, SKID_TO_W, car.sliding_w)

	if not RoadAudio.is_hard(car.wheels[0].surface):
		sliding = 0.0

	heard.skid.volume_db = SKID_DB + linear_to_db(maxf(sliding * volume, 0.0001))
