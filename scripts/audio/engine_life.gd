class_name EngineLife
extends Node

signal popped(trim_db: float)

enum Phase { RUNNING, DYING, DEAD, CRANK, CATCH }

const WATER_DIE_S: float = 1.2
const HARD_DIE_S: float = 0.28
const DIE_CURVE: float = 1.7

const FLOOR_RPM: float = 70.0
const LEAST_DYING_RPM: float = 300.0

const CHOP_FROM_S: float = 0.04
const CHOP_TO_S: float = 0.11

const CHOP_SMOOTH_S: float = 0.012
const CHOP_DIP: float = 0.12

const PRE_CRANK_S: float = 0.3
const CRANK_S: float = 1.3

const CRANK_RPM: Vector2 = Vector2(150.0, 235.0)
const CRANK_LEVEL: float = 0.7

const CHUG_HZ: float = 3.4
const CHUG_DEPTH: float = 0.18

const CATCH_S: float = 1.0
const CATCH_FLARE: float = 1.6

const ROLLING_RPM: float = 1800.0
const ROLLING_S: float = 0.5

const CATCH_LEVEL_FROM: float = 0.55

const STARTER_DB: float = -8.0
const LOUDER: float = 1.7

const STARTER_PITCH: Vector2 = Vector2(0.75, 1.05)

const STARTER_RATE: int = 22050
const STARTER_HZ: int = 88
const STARTER_WHINE_HZ: int = 1056

static var _starter_stream: AudioStreamWAV

var phase: Phase = Phase.RUNNING
var active: bool = false

var rpm: float = 0.0
var level: float = 1.0

var _starter: AudioStreamPlayer

var _t: float = 0.0
var _from: float = 0.0
var _die_s: float = WATER_DIE_S

var _hard: bool = false
var _last_rpm: float = 0.0

var _chop: float = 1.0
var _chop_shown: float = 1.0
var _chop_s: float = 0.0

var _pop_times: Array[float] = []
var _flare_popped: bool = false

var _rolling: bool = false


func _init(bus: StringName = &"Master") -> void:
	name = "EngineLife"

	_starter = AudioStreamPlayer.new()
	_starter.stream = _make_starter()
	_starter.bus = bus
	_starter.volume_db = -80.0


func _ready() -> void:
	add_child(_starter)


func step(
	delta: float,
	stopped: bool,
	hard: bool,
	engine_rpm: float,
	idle_rpm: float,
	wheel_rpm: float,
	loudness: float,
) -> void:
	var starter: float = 0.0
	var pitch: float = STARTER_PITCH.x

	match phase:
		Phase.RUNNING:
			active = false
			level = 1.0
			rpm = engine_rpm

			if stopped:
				_begin_dying(hard)
			else:
				_last_rpm = engine_rpm
		Phase.DYING:
			_step_dying(delta)
		Phase.DEAD:
			level = 0.0
			rpm = FLOOR_RPM

			if not stopped:
				_begin_crank(wheel_rpm)
		Phase.CRANK:
			if stopped:
				_begin_dying(false)
			else:
				starter = _step_crank(delta)
				pitch = lerpf(STARTER_PITCH.x, STARTER_PITCH.y, clampf(_t / (PRE_CRANK_S + CRANK_S), 0.0, 1.0))
		Phase.CATCH:
			if stopped:
				_begin_dying(false)
			else:
				starter = _step_catch(delta, idle_rpm, engine_rpm)
				pitch = STARTER_PITCH.y

	_run_starter(starter, pitch, loudness)


func _begin_dying(hard: bool) -> void:
	_from = _last_rpm if phase == Phase.RUNNING else rpm
	if _from < LEAST_DYING_RPM:
		phase = Phase.DEAD
		active = true
		level = 0.0

		return

	phase = Phase.DYING
	active = true
	_hard = hard
	_die_s = HARD_DIE_S if hard else WATER_DIE_S

	_t = 0.0
	_chop_s = 0.0
	_chop = 1.0
	_chop_shown = 1.0
	_pop_times.clear()

	if hard:
		popped.emit(-2.0)

		return

	for i in range(randi_range(2, 4)):
		_pop_times.append(randf_range(0.12, 0.85) * _die_s)

	_pop_times.sort()


func _step_dying(delta: float) -> void:
	_t += delta

	var k: float = clampf(_t / _die_s, 0.0, 1.0)
	var envelope: float = pow(1.0 - k, 0.6)

	rpm = maxf(_from * pow(1.0 - k, DIE_CURVE), FLOOR_RPM)

	if _hard:
		level = envelope * lerpf(1.0, LOUDER, smoothstep(0.0, 0.15, k))
	else:
		rpm *= 1.0 + 0.04 * sin(_t * 23.0)

		_chop_s -= delta
		if _chop_s <= 0.0:
			_chop_s = randf_range(CHOP_FROM_S, CHOP_TO_S)
			_chop = CHOP_DIP if randf() < 0.3 + 0.5 * k else randf_range(0.6, 1.0)

		_chop_shown = lerpf(_chop_shown, _chop, 1.0 - exp(-delta / CHOP_SMOOTH_S))
		level = envelope * _chop_shown * lerpf(1.0, LOUDER, smoothstep(0.0, 0.15, k))

		while not _pop_times.is_empty() and _pop_times[0] <= _t:
			_pop_times.remove_at(0)
			popped.emit(randf_range(-10.0, -4.0))

	if k >= 1.0:
		phase = Phase.DEAD
		level = 0.0


func _begin_crank(wheel_rpm: float) -> void:
	active = true
	_t = 0.0
	level = 0.0
	_flare_popped = false
	_rolling = wheel_rpm > ROLLING_RPM

	if _rolling:
		phase = Phase.CATCH
		rpm = wheel_rpm
		popped.emit(-6.0)

		return

	phase = Phase.CRANK
	rpm = CRANK_RPM.x


func _step_crank(delta: float) -> float:
	_t += delta

	if _t < PRE_CRANK_S:
		level = 0.0
		rpm = CRANK_RPM.x

		return 0.0

	var u: float = clampf((_t - PRE_CRANK_S) / CRANK_S, 0.0, 1.0)
	var spin: float = 1.0 - (1.0 - u) * (1.0 - u)

	rpm = lerpf(CRANK_RPM.x, CRANK_RPM.y, spin) * (1.0 + CHUG_DEPTH * sin(TAU * CHUG_HZ * _t))
	level = CRANK_LEVEL * LOUDER * smoothstep(0.0, 0.1, u)

	if u >= 1.0:
		phase = Phase.CATCH
		_t = 0.0
		_flare_popped = false

	return 1.0


func _step_catch(delta: float, idle_rpm: float, engine_rpm: float) -> float:
	_t += delta

	if _rolling:
		var along: float = clampf(_t / ROLLING_S, 0.0, 1.0)
		rpm = engine_rpm
		level = lerpf(0.4, 1.0, smoothstep(0.0, 1.0, along))

		if along >= 1.0:
			phase = Phase.RUNNING
			active = false
			level = 1.0

		return 0.0

	var u: float = clampf(_t / CATCH_S, 0.0, 1.0)
	var flare: float = idle_rpm * CATCH_FLARE

	if u < 0.25:
		rpm = lerpf(CRANK_RPM.y * 1.3, flare, smoothstep(0.0, 0.25, u))
	else:
		rpm = lerpf(flare, idle_rpm, smoothstep(0.25, 1.0, u))

	var dip: float = 0.5 if (u > 0.12 and u < 0.2) or (u > 0.32 and u < 0.4) else 1.0
	level = lerpf(CATCH_LEVEL_FROM * LOUDER, 1.0, smoothstep(0.0, 1.0, u)) * dip

	if u > 0.1 and not _flare_popped:
		_flare_popped = true
		popped.emit(-10.0)

	if u >= 1.0:
		phase = Phase.RUNNING
		active = false
		level = 1.0

	return 1.0 - smoothstep(0.0, 0.12, u)


func _run_starter(amount: float, pitch: float, loudness: float) -> void:
	if amount <= 0.0:
		if _starter.playing:
			_starter.stop()

		return

	if not _starter.playing:
		_starter.play()

	_starter.pitch_scale = pitch
	_starter.volume_db = STARTER_DB + linear_to_db(maxf(amount * loudness, 0.0001))


static func _make_starter() -> AudioStreamWAV:
	if _starter_stream != null:
		return _starter_stream

	var bytes := PackedByteArray()
	bytes.resize(STARTER_RATE * 2)

	var noise := RandomNumberGenerator.new()
	noise.seed = 11

	for i in range(STARTER_RATE):
		var t: float = float(i) / float(STARTER_RATE)
		var buzz: float = 0.0
		for h in range(1, 9):
			buzz += sin(TAU * STARTER_HZ * h * t) / float(h)

		var whine: float = 0.22 * sin(TAU * STARTER_WHINE_HZ * t)
		var flutter: float = 1.0 + 0.22 * sin(TAU * 11.0 * t)
		var sample: float = (buzz * 0.45 + whine + noise.randf_range(-0.04, 0.04)) * flutter * 0.5

		bytes.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = STARTER_RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = STARTER_RATE
	stream.data = bytes

	_starter_stream = stream

	return stream
