class_name CarAudio
extends Node3D

const EFFECTS: String = "res://assets/audio/effects/"

const ENGINE_DB: float = -3.0
const HEAR_FULL_M: float = 6.0

const TURBO_DB: float = -22.0
const BLOW_OFF_DB: float = -15.0
const POP_DB: float = -9.0

const RPM_SMOOTH_S: float = 0.025

const POWER_RISE_S: float = 0.035
const POWER_FALL_S: float = 0.08

const LIMITER_HOLD_S: float = 0.18
const LIMITER_RISE_S: float = 0.015
const LIMITER_FALL_S: float = 0.05

const FADE_IN_S: float = 0.4

const STALLED_RPM: float = 120.0
const RUNNING_RPM: float = 450.0

const PEDAL_DOWN: float = 0.6
const PEDAL_UP: float = 0.15
const PEDAL_MEMORY_PER_S: float = 3.0

const MISFIRE_LEVEL: float = 0.35
const MISFIRE_POP_CHANCE: float = 0.25
const ROUGH_BELOW: float = 0.6

const EXHAUST_BEHIND_M: float = 0.6
const EXHAUST_HEIGHT_M: float = 0.4

const SUBMERGED_HZ: float = 500.0
const UNDERWATER_HZ: float = 700.0

const MUFFLE_S: float = 0.08
const CABIN_S: float = 0.12

const CHARACTER: Dictionary = {
	"honda_civic_fd2": { "crackle": 0.4 },
	"jeep_wrangler": { "seal": 0.15, "firewall": 0.55 },
	"lexus_lc500": { "crackle": 1.0, "shift_pop": 0.5 },
	"mitsubishi_lancer_evo6": { "turbo": 1.0, "spool": [3000.0, 4600.0], "lag": 0.45, "flutter": true, "crackle": 1.0, "shift_pop": 0.5 },
	"nissan_march": { },
	"porsche_930_turbo": { "turbo": 1.0, "spool": [3200.0, 5000.0], "lag": 0.8, "flutter": true, "crackle": 0.7 },
	"subaru_impreza": { "turbo": 0.8, "spool": [2800.0, 4400.0], "lag": 0.45, "crackle": 0.8, "shift_pop": 0.4 },
	"subaru_impreza_wagon": { "turbo": 0.8, "spool": [2600.0, 4200.0], "lag": 0.4, "crackle": 0.4 },
	"volkswagen_golf": { "turbo": 0.55, "spool": [1800.0, 3400.0], "lag": 0.3, "crackle": 0.3, "shift_pop": 0.9 },
}

var _vehicle: Vehicle

var _voice: EngineVoice
var _life: EngineLife

var _turbo: AudioStreamPlayer
var _shots: AudioStreamPlayer

var _pops: Array[AudioStream] = []
var _releases: Array[AudioStream] = []

var _crackle: float = 0.0
var _shift_pop: float = 0.0
var _loud: float = 1.0

var _turbo_size: float = 0.0
var _spool: Array = [3000.0, 4500.0]
var _lag_s: float = 0.4

var _rpm: float = 800.0
var _power: float = 0.0

var _limit: float = 0.0
var _limit_s: float = 0.0

var _boost: float = 0.0
var _age_s: float = 0.0

var _pedal_held: float = 0.0
var _was_shifting: bool = false
var _gear: int = 2

var _pops_left: int = 0
var _pop_wait_s: float = 0.0

var _misfiring: bool = false
var _dip: float = 1.0

var _near: float = 1.0

var _wander_s: float = 0.0

var _pitch_goal: float = 0.0
var _level_goal: float = 0.0

var _pitch_wander: float = 0.0
var _level_wander: float = 0.0

var _muffle_hz: float = AudioMix.OPEN_HZ
var _under_hz: float = AudioMix.OPEN_HZ

var _seal: float = 1.0
var _firewall: float = 1.0
var _inside: float = 0.0


func _init(vehicle: Vehicle) -> void:
	_vehicle = vehicle
	name = "Audio"


func _ready() -> void:
	var body := _vehicle.get_node_or_null(^"Body") as CarBody
	var definition: CarDefinition = body.definition if body != null else null

	var voice: CarDefinition = _vehicle.get_meta(CarBuild.VOICE_META, definition)
	var bank: EngineBank = EngineBank.of(voice)
	if bank == null:
		set_process(false)

		return

	AudioMix.setup()

	var rear: Wheel = _vehicle.rear_wheel()
	var rear_z: float = _vehicle.to_local(rear.global_position).z
	position = Vector3(0.0, EXHAUST_HEIGHT_M, rear_z + EXHAUST_BEHIND_M)

	_voice = EngineVoice.new(bank, AudioMix.ENGINE, false)
	add_child(_voice)

	_life = EngineLife.new(AudioMix.ENGINE)
	_life.popped.connect(func(trim_db: float) -> void: _pop(trim_db + 6.0))
	add_child(_life)

	_read_character(EngineBank.car_id(voice), EngineBank.car_id(definition))
	add_child(RoadAudio.new(_vehicle))
	_rpm = _vehicle.engine_node.current_rpm
	_gear = _vehicle.drivetrain_node.current_gear_index


func _read_character(engine_car: String, body_car: String) -> void:
	var traits: Dictionary = CHARACTER.get(engine_car, { }).duplicate()
	traits.merge(_vehicle.get_meta(CarBuild.SOUND_META, { }), true)
	var cabin: Dictionary = CHARACTER.get(body_car, { })

	_crackle = traits.get("crackle", 0.0)
	_shift_pop = traits.get("shift_pop", 0.0)
	_loud = db_to_linear(traits.get("loud_db", 0.0))
	_turbo_size = traits.get("turbo", 0.0)
	_spool = traits.get("spool", _spool)
	_lag_s = traits.get("lag", _lag_s)
	_seal = cabin.get("seal", 1.0)
	_firewall = cabin.get("firewall", 1.0)

	for i in range(6):
		_pops.append(load(EFFECTS + "pop_%d.wav" % i))

	var kind: String = "flutter" if traits.get("flutter", false) else "blow_off"
	for i in range(2):
		_releases.append(load(EFFECTS + "%s_%d.wav" % [kind, i]))

	var layers := AudioStreamPolyphonic.new()
	layers.polyphony = 8

	_shots = AudioStreamPlayer.new()
	_shots.stream = layers
	_shots.bus = AudioMix.ENGINE
	add_child(_shots)
	_shots.play()

	if _turbo_size <= 0.0:
		return

	_turbo = AudioStreamPlayer.new()
	_turbo.stream = load(EFFECTS + "turbo.wav")
	_turbo.bus = AudioMix.ENGINE
	_turbo.volume_db = EngineVoice.SILENT_DB
	add_child(_turbo)
	_turbo.play()


func _process(delta: float) -> void:
	var engine: VehicleEngine = _vehicle.engine_node
	var drivetrain: Drivetrain = _vehicle.drivetrain_node
	var config: EngineConfig = engine.config

	_age_s += delta

	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		var gap: float = camera.global_position.distance_to(global_position)
		_near = minf(HEAR_FULL_M / maxf(gap, 0.1), 1.0)

	_rpm = lerpf(_rpm, engine.current_rpm, _blend(delta, RPM_SMOOTH_S))

	_life.step(
		delta,
		engine.is_seized,
		_vehicle.mechanical_damage.seized,
		engine.current_rpm,
		config.idle_rpm,
		drivetrain.calculate_target_engine_rpm(drivetrain.get_input_speed_rad_s()),
		AudioMix.settings.engine_volume * _near,
	)
	if _life.active:
		_rpm = _life.rpm

	var rev_share: float = clampf(
		inverse_lerp(config.idle_rpm, config.rev_limiter_rpm, _rpm),
		0.0,
		1.0,
	)

	var full_nm: float = engine.calculate_raw_torque(_rpm) * maxf(engine.power_factor, 0.3)
	var wanted: float = clampf(engine.output_torque_nm / maxf(full_nm, 1.0), 0.0, 1.0)

	if engine.is_rev_limiter_active and _vehicle.throttle_input > 0.5:
		_limit_s = LIMITER_HOLD_S
	else:
		_limit_s -= delta

	if _limit_s > 0.0:
		wanted = 1.0

	if drivetrain.is_shifting or engine.is_seized:
		wanted = 0.0

	var limiting: float = 1.0 if _limit_s > 0.0 and not engine.is_seized else 0.0
	_limit = lerpf(_limit, limiting, _blend(delta, LIMITER_RISE_S if limiting > _limit else LIMITER_FALL_S))
	_power = lerpf(_power, wanted, _blend(delta, POWER_RISE_S if wanted > _power else POWER_FALL_S))

	var health: float = _vehicle.mechanical_damage.engine_health()
	var rough: float = clampf((ROUGH_BELOW - health) / ROUGH_BELOW, 0.0, 1.0)
	var running: float = 1.0 if _life.active else smoothstep(STALLED_RPM, RUNNING_RPM, _rpm)

	_step_wander(delta)
	_step_misfire(delta, running)

	var pitch: float = 1.0 + _pitch_wander * lerpf(0.006, 0.0018, rev_share) * (1.0 + 4.0 * rough)
	var level: float = (
		db_to_linear(ENGINE_DB) * _loud * running * minf(_age_s / FADE_IN_S, 1.0) * _dip
		* (1.0 + _level_wander * (0.045 + 0.15 * rough)) * lerpf(0.8, 1.0, _power)
		* AudioMix.settings.engine_volume * _near * _life.level
	)

	_voice.run(_rpm * pitch, _power, _limit, level)

	_step_turbo(delta, wanted, running)
	_step_events(delta, rev_share, 0.0 if _life.active else running)
	_step_water(delta)
	_step_cabin(delta)


func _blend(delta: float, time_s: float) -> float:
	return 1.0 - exp(-delta / time_s)


func _step_wander(delta: float) -> void:
	_wander_s -= delta
	if _wander_s <= 0.0:
		_wander_s = randf_range(0.05, 0.12)
		_pitch_goal = randf_range(-1.0, 1.0)
		_level_goal = randf_range(-1.0, 1.0)

	_pitch_wander = lerpf(_pitch_wander, _pitch_goal, _blend(delta, 0.04))
	_level_wander = lerpf(_level_wander, _level_goal, _blend(delta, 0.03))


func _step_misfire(delta: float, running: float) -> void:
	var misfiring: bool = _vehicle.mechanical_damage.is_misfiring() and running > 0.5
	if misfiring and not _misfiring and randf() < MISFIRE_POP_CHANCE:
		_pop(-6.0)

	_misfiring = misfiring
	_dip = lerpf(_dip, MISFIRE_LEVEL if misfiring else 1.0, _blend(delta, 0.012))


func _step_turbo(delta: float, wanted: float, running: float) -> void:
	if _turbo == null:
		return

	var target: float = (
		wanted * smoothstep(float(_spool[0]), float(_spool[1]), _rpm)
		* _vehicle.engine_node.boost_factor
	)
	_boost = lerpf(_boost, target, _blend(delta, _lag_s if target > _boost else 0.25))

	var level: float = (
		_boost * _boost * _turbo_size * running * _near
		* AudioMix.settings.turbo_volume * AudioMix.settings.engine_volume
	)
	_turbo.volume_db = TURBO_DB + linear_to_db(maxf(level, 0.0001))
	_turbo.pitch_scale = lerpf(0.7, 1.2, _boost)


func _step_events(delta: float, rev_share: float, running: float) -> void:
	var drivetrain: Drivetrain = _vehicle.drivetrain_node
	var pedal: float = _vehicle.throttle_demand

	var lifted: bool = _pedal_held > PEDAL_DOWN and pedal < PEDAL_UP
	_pedal_held = maxf(pedal, _pedal_held - delta * PEDAL_MEMORY_PER_S)

	var shifted: bool = drivetrain.is_shifting and not _was_shifting
	var upshift: bool = shifted and drivetrain.current_gear_index > _gear and pedal > PEDAL_DOWN
	_was_shifting = drivetrain.is_shifting
	_gear = drivetrain.current_gear_index

	if running < 0.5:
		_pops_left = 0

		return

	if lifted:
		_pedal_held = 0.0
		_release_boost(0.0)

		if rev_share > 0.4 and _crackle > 0.0:
			_pops_left = roundi(randf_range(2.0, 7.0) * _crackle)
			_pop_wait_s = randf_range(0.08, 0.2)

	if upshift:
		_release_boost(-4.0)

		if rev_share > 0.45 and randf() < _shift_pop:
			_pop(-2.0)

	if pedal > PEDAL_UP or rev_share < 0.25:
		_pops_left = 0

	if _pops_left > 0:
		_pop_wait_s -= delta
		if _pop_wait_s <= 0.0:
			_pop(randf_range(-9.0, -1.0))
			_pops_left -= 1
			_pop_wait_s = randf_range(0.05, 0.24)


func _release_boost(trim_db: float) -> void:
	if _turbo == null or _boost < 0.35 or AudioMix.settings.turbo_volume <= 0.0:
		return

	var strength: float = _boost * _turbo_size * AudioMix.settings.turbo_volume
	_shot(_releases.pick_random(), BLOW_OFF_DB + trim_db + linear_to_db(strength), randf_range(0.94, 1.06))
	_boost *= 0.25


func _pop(trim_db: float) -> void:
	if AudioMix.settings.pop_volume <= 0.0:
		return

	var volume: float = POP_DB + trim_db + linear_to_db(AudioMix.settings.pop_volume)
	_shot(_pops.pick_random(), volume, randf_range(0.8, 1.08))


func _shot(sound: AudioStream, volume_db: float, pitch: float) -> void:
	var playback := _shots.get_stream_playback() as AudioStreamPlaybackPolyphonic
	var loudness: float = volume_db + linear_to_db(maxf(AudioMix.settings.engine_volume * _near, 0.0001))

	playback.play_stream(sound, 0.0, loudness, pitch)


func _step_water(delta: float) -> void:
	var exhaust: Vector3 = global_position
	var submerged: bool = WaterArea.level_at(exhaust) > exhaust.y

	var camera: Camera3D = get_viewport().get_camera_3d()
	var diving: bool = false
	if camera != null:
		diving = WaterArea.level_at(camera.global_position) > camera.global_position.y

	var weight: float = _blend(delta, MUFFLE_S)
	_muffle_hz = lerpf(_muffle_hz, SUBMERGED_HZ if submerged else AudioMix.OPEN_HZ, weight)
	_under_hz = lerpf(_under_hz, UNDERWATER_HZ if diving else AudioMix.OPEN_HZ, weight)

	AudioMix.muffle(AudioMix.ENGINE, _muffle_hz)
	AudioMix.muffle(AudioMix.VEHICLES, _under_hz)


func _step_cabin(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() as GameCamera
	var target: float = 1.0 if camera != null and camera.is_inside() else 0.0
	_inside = lerpf(_inside, target, _blend(delta, CABIN_S))
	_enclose(_inside * AudioMix.settings.cabin_muffle)


func _enclose(inside: float) -> void:
	AudioMix.enclose(AudioMix.ENGINE, inside * _firewall)
	for bus: StringName in [AudioMix.TIRES, AudioMix.TRAFFIC, AudioMix.IMPACTS]:
		AudioMix.enclose(bus, inside * _seal)


func _exit_tree() -> void:
	if _voice != null:
		AudioMix.muffle(AudioMix.ENGINE, AudioMix.OPEN_HZ)
		AudioMix.muffle(AudioMix.VEHICLES, AudioMix.OPEN_HZ)
		_enclose(0.0)
