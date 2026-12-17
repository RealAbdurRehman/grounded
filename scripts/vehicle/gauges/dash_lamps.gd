class_name DashLamps
extends RefCounted

enum Level {
	OFF,
	WARN,
	BAD,
}


class Lamp extends RefCounted:
	var kind: DashIcons.Icon
	var level: Level
	var text: String


	func _init(lamp_kind: DashIcons.Icon, warn: bool, bad: bool, lamp_text: String) -> void:
		kind = lamp_kind
		level = Level.BAD if bad else (Level.WARN if warn else Level.OFF)
		text = lamp_text


static func read(vehicle: Vehicle) -> Array[Lamp]:
	var mechanical: MechanicalDamage = vehicle.mechanical_damage
	if mechanical == null:
		return []

	return [
		_engine(vehicle, mechanical),
		_temperature(mechanical),
		_oil(mechanical),
		_brakes(mechanical),
		_steering(mechanical),
		_gearbox(mechanical),
		_axle(vehicle, mechanical),
		_suspension(vehicle, mechanical),
		_tire(vehicle),
	]


static func _engine(vehicle: Vehicle, mechanical: MechanicalDamage) -> Lamp:
	var health: float = mechanical.engine_health()
	var boost: float = mechanical.boost_factor()

	var text: String = "Engine %.0f%%, boost %.0f%%" % [health * 100.0, boost * 100.0]
	if mechanical.seized:
		text = "Engine seized"

	var drowned: bool = vehicle.water.engine_drowned
	if drowned and not mechanical.seized:
		text = "Engine drowned"

	return Lamp.new(
		DashIcons.Icon.ENGINE,
		health < 0.95 or boost < 0.95,
		health < 0.5 or mechanical.seized or drowned,
		text,
	)


static func _temperature(mechanical: MechanicalDamage) -> Lamp:
	var heat: float = mechanical.coolant_c
	var level: float = mechanical.coolant

	return Lamp.new(
		DashIcons.Icon.TEMPERATURE,
		heat > 103.0 or level < 0.9,
		heat > 113.0 or level < 0.35,
		"Coolant %.0f C, %.0f%% full" % [heat, level * 100.0],
	)


static func _oil(mechanical: MechanicalDamage) -> Lamp:
	var level: float = mechanical.oil
	var pressure: float = mechanical.oil_pressure

	return Lamp.new(
		DashIcons.Icon.OIL,
		level < 0.9,
		pressure < 0.9,
		"Oil %.0f%% full, pressure %.0f%%" % [level * 100.0, pressure * 100.0],
	)


static func _brakes(mechanical: MechanicalDamage) -> Lamp:
	var first: float = mechanical.brake_pressure(0)
	var second: float = mechanical.brake_pressure(1)
	var leak: float = maxf(mechanical.brake_leak[0], mechanical.brake_leak[1])

	return Lamp.new(
		DashIcons.Icon.BRAKES,
		leak > 0.0,
		minf(first, second) < 0.9,
		"Brakes FL+RR %.0f%%, FR+RL %.0f%%" % [first * 100.0, second * 100.0],
	)


static func _steering(mechanical: MechanicalDamage) -> Lamp:
	var assist: float = mechanical.steering_assist()
	var rack: float = mechanical.damage[MechanicalDamage.Part.STEERING_RACK]
	var pull: float = rad_to_deg(mechanical.steer_offset_rad)

	return Lamp.new(
		DashIcons.Icon.STEERING,
		assist < 0.8 or rack > 0.05 or absf(pull) > 0.3,
		assist < 0.3 or rack > 0.6,
		"Power steering %.0f%%, pull %+.1f deg" % [assist * 100.0, pull],
	)


static func _gearbox(mechanical: MechanicalDamage) -> Lamp:
	var worn: float = mechanical.damage[MechanicalDamage.Part.GEARBOX]

	return Lamp.new(
		DashIcons.Icon.GEARBOX,
		worn > 0.05,
		worn > 0.7,
		"Gearbox %.0f%% damaged" % (worn * 100.0),
	)


static func _axle(vehicle: Vehicle, mechanical: MechanicalDamage) -> Lamp:
	var worst: float = mechanical.damage[MechanicalDamage.Part.DRIVESHAFT]
	var text: String = "Driveshaft %.0f%% damaged" % (worst * 100.0)

	for wheel in vehicle.wheels:
		var worn: float = mechanical.damage[mechanical.axle_of(wheel)]
		worst = maxf(worst, worn)
		text += "\n%s axle %.0f%% damaged" % [wheel.label, worn * 100.0]

	return Lamp.new(DashIcons.Icon.AXLE, worst > 0.2, worst >= 1.0, text)


static func _suspension(vehicle: Vehicle, mechanical: MechanicalDamage) -> Lamp:
	var damper: float = 1.0
	var bent: bool = false
	var torn: bool = false

	for wheel in vehicle.wheels:
		damper = minf(damper, mechanical.damper_health(wheel))

	for state in vehicle.wheel_damage.states:
		torn = torn or state.torn
		bent = (
			bent or state.sag_m > 0.005 or absf(state.swing_rad) > 0.01
			or absf(state.lean_rad) > 0.01
		)

	var text: String = "Weakest damper %.0f%%" % (damper * 100.0)
	if torn:
		text += "\nWheel torn off"
	elif bent:
		text += "\nSuspension bent"

	return Lamp.new(DashIcons.Icon.SUSPENSION, damper < 0.9 or bent, damper < 0.5 or torn, text)


static func _tire(vehicle: Vehicle) -> Lamp:
	var warn: bool = false
	var bad: bool = false
	var text: String = "Tire air"

	for state in vehicle.wheel_damage.states:
		warn = warn or state.air < 0.9 or state.leak_per_s > 0.0
		bad = bad or state.air < 0.5 or state.burst or state.torn
		text += "\n%s %.0f%%" % [state.wheel.label, state.air * 100.0]

	return Lamp.new(DashIcons.Icon.TIRE, warn, bad, text)
