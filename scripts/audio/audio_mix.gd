class_name AudioMix
extends RefCounted

const VEHICLES: StringName = &"Vehicles"
const ENGINE: StringName = &"Engine"
const TRAFFIC: StringName = &"Traffic"
const TIRES: StringName = &"Tires"
const IMPACTS: StringName = &"Impacts"

const OPEN_HZ: float = 20000.0
const CEILING_DB: float = -1.0
const CARS_DB: float = -7.0


class Settings extends RefCounted:
	var engine_volume: float = 1.0
	var traffic_volume: float = 1.0
	var turbo_volume: float = 1.0
	var pop_volume: float = 1.0
	var tire_volume: float = 1.0
	var impact_volume: float = 1.0


static var settings: Settings = Settings.new()


static func setup() -> void:
	if AudioServer.get_bus_index(VEHICLES) >= 0:
		return

	var vehicles: int = _add_bus(VEHICLES, &"Master")
	_add_filter(vehicles)

	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING_DB
	AudioServer.add_bus_effect(vehicles, limiter)

	var engine: int = _add_bus(ENGINE, VEHICLES)
	_add_filter(engine)
	AudioServer.set_bus_volume_db(engine, CARS_DB)
	AudioServer.set_bus_volume_db(_add_bus(TRAFFIC, VEHICLES), CARS_DB)
	_add_bus(TIRES, VEHICLES)
	_add_bus(IMPACTS, VEHICLES)


static func muffle(bus: StringName, cutoff_hz: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
	var needed: bool = cutoff_hz < OPEN_HZ * 0.9

	if needed:
		filter.cutoff_hz = cutoff_hz

	AudioServer.set_bus_effect_enabled(index, 0, needed)


static func _add_bus(bus: StringName, send: StringName) -> int:
	AudioServer.add_bus()

	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, send)

	return index


static func _add_filter(index: int) -> void:
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = OPEN_HZ

	AudioServer.add_bus_effect(index, filter)
	AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)
