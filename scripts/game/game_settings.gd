class_name GameSettings
extends RefCounted

const PATH: String = "user://settings.cfg"
const SECTION: String = "settings"

const GROUP: StringName = &"settings"

const CHOICES: Dictionary = {
	&"gearbox": ["Factory", "Automatic", "Manual"],
	&"abs": ["Factory", "On", "Off"],
	&"tcs": ["Factory", "On", "Off"],
	&"esc": ["Factory", "On", "Off"],
	&"units": ["km/h", "mph"],
	&"tire_wear": ["Off", "Realistic", "5x", "20x"],
	&"tire_heat": ["On", "Off"],
	&"wind": ["Off", "Breezy", "Windy", "Stormy"],
	&"weather": ["Cold", "Mild", "Hot"],
	&"damage": ["Full", "Visual only", "Off"],
	&"resolution": ["Auto", "100%", "75%", "50%"],
	&"shadows": ["On", "Off"],
	&"fullscreen": ["On", "Off"],
}

const BUSES: Dictionary = {
	&"master": [&"Master"],
	&"engine": [AudioMix.ENGINE, AudioMix.TRAFFIC],
	&"tires": [AudioMix.TIRES],
	&"crashes": [AudioMix.IMPACTS],
}

const DEFAULTS: Dictionary = { &"tire_wear": 1, &"wind": 1, &"weather": 1 }

const WEAR_RATES: Array[float] = [0.0, 1.0, 5.0, 20.0]
const WIND_SCALES: Array[float] = [0.0, 1.0, 1.8, 3.0]

const AIR_SHIFTS_C: Array[float] = [-15.0, 0.0, 15.0]
const ROAD_SHIFTS_C: Array[float] = [0.0, 0.0, 15.0]

const VOLUME_STEPS: int = 10

const RESOLUTIONS: Array[float] = [0.0, 1.0, 0.75, 0.5]
const WINDOW_SHARE: float = 0.75

const BOOT_WAIT_S: float = 0.8
const BOOT_TRIES: int = 3

const KMH_PER_MPS: float = 3.6
const MPH_PER_MPS: float = 2.236936

static var _values: Dictionary = { }
static var _loaded: bool = false

static var _stock_air: AirConfig


static func start(tree: SceneTree) -> void:
	_load()

	for id: StringName in BUSES:
		_apply_volume(id)

	_apply_air()

	if not OS.has_feature("web"):
		_start_window(tree)


static func is_volume(id: StringName) -> bool:
	return BUSES.has(id)


static func has(id: StringName) -> bool:
	return CHOICES.has(id) or BUSES.has(id)


static func value(id: StringName) -> int:
	if id == &"fullscreen":
		return 0 if _is_fullscreen() else 1

	return _stored(id)


static func most(id: StringName) -> int:
	return VOLUME_STEPS if is_volume(id) else CHOICES[id].size() - 1


static func text(id: StringName) -> String:
	if is_volume(id):
		return "%d%%" % roundi(100.0 * value(id) / VOLUME_STEPS)

	return CHOICES[id][value(id)]


static func change(id: StringName, to: int, tree: SceneTree) -> void:
	to = clampi(to, 0, most(id))
	if to == value(id):
		return

	remember(id, to)

	if is_volume(id):
		_apply_volume(id)
	elif id == &"fullscreen":
		_apply_window()
	elif id == &"wind" or id == &"weather":
		_apply_air()

	tree.call_group(GROUP, &"apply_setting", id)


static func remember(id: StringName, to: int) -> void:
	_load()
	_values[id] = to

	var file := ConfigFile.new()
	for key: StringName in _values:
		file.set_value(SECTION, String(key), _values[key])

	file.save(PATH)


static func pick(id: StringName, factory: bool) -> bool:
	var choice: int = value(id)

	return factory if choice == 0 else choice == 1


static func state(on: bool) -> int:
	return 1 if on else 2


static func resolution() -> float:
	return RESOLUTIONS[value(&"resolution")]


static func speed_per_mps() -> float:
	return KMH_PER_MPS if value(&"units") == 0 else MPH_PER_MPS


static func speed_unit() -> String:
	return text(&"units")


static func tire_wear_rate() -> float:
	return WEAR_RATES[value(&"tire_wear")]


static func tire_heat() -> bool:
	return value(&"tire_heat") == 0


static func body_damage() -> bool:
	return value(&"damage") != 2


static func part_damage() -> bool:
	return value(&"damage") == 0


static func _stored(id: StringName) -> int:
	_load()

	return _values.get(id, VOLUME_STEPS if is_volume(id) else DEFAULTS.get(id, 0))


static func _load() -> void:
	if _loaded:
		return

	_loaded = true

	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return

	for id: StringName in CHOICES.keys() + BUSES.keys():
		if file.has_section_key(SECTION, String(id)):
			_values[id] = clampi(int(file.get_value(SECTION, String(id))), 0, most(id))


static func _apply_volume(id: StringName) -> void:
	for bus: StringName in BUSES[id]:
		AudioMix.set_level(bus, float(_stored(id)) / VOLUME_STEPS)


static func _apply_air() -> void:
	var air: AirConfig = Atmosphere.config
	if _stock_air == null:
		_stock_air = air.duplicate() as AirConfig

	var wind: float = WIND_SCALES[value(&"wind")]
	air.wind_speed_mps = _stock_air.wind_speed_mps * wind
	air.turbulence_mps = _stock_air.turbulence_mps * wind
	air.gust_peak_mps = _stock_air.gust_peak_mps * wind

	var weather: int = value(&"weather")
	air.air_temperature_c = _stock_air.air_temperature_c + AIR_SHIFTS_C[weather]
	air.road_above_air_c = _stock_air.road_above_air_c + ROAD_SHIFTS_C[weather]


static func _is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN


static func _start_window(tree: SceneTree) -> void:
	for i in BOOT_TRIES:
		await tree.create_timer(BOOT_WAIT_S, true, false, true).timeout
		_apply_window()


static func _apply_window() -> void:
	var full: bool = _stored(&"fullscreen") == 0
	if full == _is_fullscreen():
		return

	if full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return

	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	if OS.has_feature("web"):
		return

	var room: Rect2i = DisplayServer.screen_get_usable_rect()
	var size := Vector2i(Vector2(room.size) * WINDOW_SHARE)

	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(room.position + Vector2i(Vector2(room.size - size) * 0.5))
