class_name EngineVoice
extends Node3D

const SILENT_DB: float = -80.0
const BLEND_FROM: float = 0.12
const BLEND_TO: float = 0.88

const SYNC_AFTER: int = 4
const COAST_SHARE: float = 0.45

const UNIT_M: float = 8.0
const LOUDEST_DB: float = 6.0
const REACH_M: float = 95.0

const MUFFLE_HZ: float = 3500.0
const MUFFLE_DB: float = -16.0

var bank: EngineBank

var _bus: StringName
var _positional: bool = false

var _players: Array[Node] = []
var _levels: PackedFloat32Array = PackedFloat32Array()
var _shown_db: PackedFloat32Array = PackedFloat32Array()

var _sync_in: int = 0


func _init(engine_bank: EngineBank, bus: StringName, positional: bool) -> void:
	bank = engine_bank
	_bus = bus
	_positional = positional


func _ready() -> void:
	_levels.resize(bank.loops.size())
	_shown_db.resize(bank.loops.size())
	_shown_db.fill(SILENT_DB)

	AudioServer.lock()
	for i in range(bank.loops.size()):
		if _positional and (i == bank.limiter or bank.off_chain.find(i) > 0):
			_players.append(null)

			continue

		var player: Node = _make_player()
		player.set(&"stream", bank.loops[i].stream)
		player.set(&"bus", _bus)
		player.set(&"volume_db", SILENT_DB)
		add_child(player)
		player.call(&"play")
		_players.append(player)

	AudioServer.unlock()
	_sync_in = SYNC_AFTER if _positional else 0


func _make_player() -> Node:
	if not _positional:
		return AudioStreamPlayer.new()

	var player := AudioStreamPlayer3D.new()
	player.unit_size = UNIT_M
	player.max_db = LOUDEST_DB
	player.max_distance = REACH_M
	player.attenuation_filter_cutoff_hz = MUFFLE_HZ
	player.attenuation_filter_db = MUFFLE_DB
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	player.area_mask = 0

	return player


func run(rpm: float, power: float, limiter: float, level: float) -> void:
	var speed: float = maxf(rpm, 100.0)
	_levels.fill(0.0)

	var last: int = bank.on_chain.size() - 1
	var k: int = 0
	while k < last - 1 and speed > bank.loops[bank.on_chain[k + 1]].rpm:
		k += 1

	var low: float = bank.loops[bank.on_chain[k]].rpm
	var high: float = bank.loops[bank.on_chain[k + 1]].rpm

	var between: float = clampf(log(speed / low) / log(high / low), 0.0, 1.0)
	var t: float = smoothstep(BLEND_FROM, BLEND_TO, between)

	var alike: float = lerpf(bank.off_match[k], bank.on_match[k], power)
	var share: float = (1.0 - limiter) / _blend_size(1.0 - t, t, alike)

	_add_step(k, (1.0 - t) * share, power)
	_add_step(k + 1, t * share, power)
	_levels[bank.limiter] += limiter * bank.loops[bank.limiter].gain

	_apply(speed / bank.reference_rpm, level)


func _apply(pitch: float, level: float) -> void:
	AudioServer.lock()

	if _sync_in > 0:
		_sync_in -= 1
		if _sync_in == 0:
			for player in _players:
				if player != null:
					(player.call(&"get_stream_playback") as AudioStreamPlayback).seek(0.0)

	for i in range(_players.size()):
		var player: Node = _players[i]
		if player == null:
			continue

		player.set(&"pitch_scale", pitch)

		var amount: float = 0.0 if _sync_in > 0 else _levels[i] * level
		var db: float = linear_to_db(maxf(amount, 0.0001))
		if absf(db - _shown_db[i]) > 0.05:
			player.set(&"volume_db", db)
			_shown_db[i] = db

	AudioServer.unlock()


func _add_step(step: int, weight: float, power: float) -> void:
	if step == 0:
		var idle: int = bank.on_chain[0]
		_levels[idle] += weight * bank.loops[idle].gain

		return

	var pulling: int = bank.on_chain[step]
	if _positional:
		_levels[pulling] += weight * lerpf(COAST_SHARE, 1.0, power) * bank.loops[pulling].gain

		return

	var coasting: int = bank.off_chain[step]
	var share: float = weight / _blend_size(power, 1.0 - power, bank.load_match[step - 1])

	_levels[pulling] += power * share * bank.loops[pulling].gain
	_levels[coasting] += (1.0 - power) * share * bank.loops[coasting].gain


func _blend_size(a: float, b: float, alike: float) -> float:
	return sqrt(maxf(a * a + b * b + 2.0 * a * b * maxf(alike, 0.0), 0.01))
