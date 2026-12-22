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
const BOOM_HZ: float = 180.0

const CABIN: Dictionary = {
	ENGINE: { "hz": 1600.0, "boom": 1.2, "db": -4.0 },
	TIRES: { "hz": 1000.0, "boom": 1.2, "db": -5.0 },
	TRAFFIC: { "hz": 800.0, "boom": 1.0, "db": -8.0 },
	IMPACTS: { "hz": 2800.0, "boom": 1.2, "db": -2.0 },
}


class Settings extends RefCounted:
	var engine_volume: float = 1.0
	var traffic_volume: float = 1.0

	var turbo_volume: float = 1.0
	var pop_volume: float = 1.0

	var tire_volume: float = 1.0
	var impact_volume: float = 1.0

	var cabin_muffle: float = 1.0


static var settings: Settings = Settings.new()

static var _levels: Dictionary = { }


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
	_add_cabin(engine)

	var traffic: int = _add_bus(TRAFFIC, VEHICLES)
	AudioServer.set_bus_volume_db(traffic, CARS_DB)
	_add_cabin(traffic)

	_add_cabin(_add_bus(TIRES, VEHICLES))
	_add_cabin(_add_bus(IMPACTS, VEHICLES))


static func set_level(bus: StringName, share: float) -> void:
	setup()

	var index: int = AudioServer.get_bus_index(bus)
	var db: float = linear_to_db(maxf(share * share, 0.0001))
	var others_db: float = AudioServer.get_bus_volume_db(index) - float(_levels.get(bus, 0.0))

	AudioServer.set_bus_volume_db(index, others_db + db)
	AudioServer.set_bus_mute(index, share <= 0.0)
	_levels[bus] = db


static func muffle(bus: StringName, cutoff_hz: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
	var needed: bool = cutoff_hz < OPEN_HZ * 0.9

	if needed:
		filter.cutoff_hz = cutoff_hz

	AudioServer.set_bus_effect_enabled(index, 0, needed)


static func enclose(bus: StringName, amount: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	var first: int = AudioServer.get_bus_effect_count(index) - 2

	var filter := AudioServer.get_bus_effect(index, first) as AudioEffectLowPassFilter
	var boom := AudioServer.get_bus_effect(index, first + 1) as AudioEffectLowShelfFilter

	var cabin: Dictionary = CABIN[bus]
	var inside: bool = amount > 0.001

	if inside:
		filter.cutoff_hz = OPEN_HZ * pow(float(cabin["hz"]) / OPEN_HZ, amount)
		boom.gain = lerpf(1.0, cabin["boom"], amount)

	AudioServer.set_bus_effect_enabled(index, first, inside)
	AudioServer.set_bus_effect_enabled(index, first + 1, inside)

	var open_db: float = CARS_DB if bus == ENGINE or bus == TRAFFIC else 0.0
	var level_db: float = _levels.get(bus, 0.0)
	AudioServer.set_bus_volume_db(index, open_db + float(cabin["db"]) * amount + level_db)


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


static func _add_cabin(index: int) -> void:
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = OPEN_HZ
	filter.db = AudioEffectFilter.FILTER_6DB

	var boom := AudioEffectLowShelfFilter.new()
	boom.cutoff_hz = BOOM_HZ

	for effect in [filter, boom]:
		AudioServer.add_bus_effect(index, effect)
		AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)
