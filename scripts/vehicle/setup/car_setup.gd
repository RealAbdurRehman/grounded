class_name CarSetup
extends RefCounted

const PATH: String = "user://tunes.cfg"

const DIFF_TYPES: Array[DifferentialConfig.Type] = [
	DifferentialConfig.Type.OPEN,
	DifferentialConfig.Type.LIMITED_SLIP,
	DifferentialConfig.Type.LOCKED,
]

const CHOICE_IDS: Array[StringName] = [
	&"swap",
	&"layout",
	&"center_diff",
	&"front_diff",
	&"rear_diff",
	&"compound_f",
	&"compound_r",
	&"turbo_kit",
	&"exhaust",
]

const PERCENTS: Array[StringName] = [
	&"torque",
	&"low_torque",
	&"flywheel",
	&"engine_braking",
	&"brake_power",
	&"handbrake",
	&"wheel_weight",
	&"weight",
	&"boost",
	&"throttle",
	&"steer_speed",
	&"cushion_f",
	&"cushion_r",
]

const GEAR: String = "gear_"

const SWAP_CENTER_LOCK: float = 45.0
const SWAP_CENTER_PRELOAD_NM: float = 120.0
const SWAP_FRONT_SHARE: float = 40.0

const COAST_PER_POWER: float = 0.45

const INCH_M: float = 0.0254

const BUMP_ROOM_M: float = 0.02
const SIDEWALL_M: float = 0.03

const BALANCE_SWING: float = 8.0
const DOWNSHIFT_TOP_SHARE: float = 0.7

const WIDTH_GRIP_POWER: float = 0.7
const PROFILE_STIFFNESS_POWER: float = 0.5
const PROFILE_SHARPNESS_POWER: float = 0.3

static var _made: Dictionary = { }

var path: String = ""
var car_id: String = ""

var values: Dictionary = { }
var stock: CarBuild

var _definition: CarDefinition
var _donors: Array[String] = []
var _automatic: bool = false


static func of(car_path: String) -> CarSetup:
	if not _made.has(car_path):
		_made[car_path] = CarSetup.new(car_path)

	return _made[car_path]


func _init(car_path: String) -> void:
	path = car_path
	_read()

	_donors = [car_path]
	for other in Garage.CARS:
		if other != car_path:
			_donors.append(other)

	var file := ConfigFile.new()
	if file.load(PATH) != OK or not file.has_section(car_id):
		return

	for key in file.get_section_keys(car_id):
		values[StringName(key)] = float(file.get_value(car_id, key))


func save() -> void:
	var file := ConfigFile.new()
	file.load(PATH)

	if file.has_section(car_id):
		file.erase_section(car_id)

	for id: StringName in values:
		file.set_value(car_id, String(id), values[id])

	file.save(PATH)


func title() -> String:
	return _definition.car_name.get_slice(" (", 0)


func groups(tab: int) -> Array:
	var found: Array = []

	for header: String in TuneCatalog.TABS[tab]["groups"]:
		var rows: Array = []
		var listed: Dictionary = TuneCatalog.TABS[tab]["groups"][header]

		for id: StringName in listed:
			if id != &"gears":
				rows.append([id, listed[id]])
				continue

			for i in range(1, stock.drivetrain.gear_ratios.size() - 1):
				rows.append([StringName(GEAR + str(i)), _ordinal(i) + " gear"])

		found.append([header, rows])

	return found


func ids(tab: int) -> Array[StringName]:
	var found: Array[StringName] = []
	for group in groups(tab):
		for row in group[1]:
			found.append(row[0])

	return found


func is_choice(id: StringName) -> bool:
	return CHOICE_IDS.has(id)


func hint(id: StringName) -> String:
	if String(id).begins_with(GEAR):
		return "Higher pulls harder. Lower goes faster."

	return TuneCatalog.HINTS.get(id, "")


func options(id: StringName) -> Array[String]:
	match id:
		&"swap":
			var names: Array[String] = ["Stock"]
			for i in range(1, _donors.size()):
				names.append(TuneCatalog.ENGINES[of(_donors[i]).car_id])

			return names

		&"layout":
			return TuneCatalog.LAYOUTS

		&"compound_f", &"compound_r":
			return _names(TuneCatalog.COMPOUNDS)

		&"turbo_kit":
			return _names(TuneCatalog.TURBOS)

		&"exhaust":
			return _names(TuneCatalog.EXHAUSTS)

	return TuneCatalog.DIFFS


func usable(id: StringName) -> bool:
	var layout: int = int(value(&"layout"))
	var front: bool = layout != 1
	var rear: bool = layout != 0

	match id:
		&"boost":
			return int(value(&"turbo_kit")) > 0 or _factory_turbo() > 0.0

		&"front_share", &"center_diff":
			return front and rear

		&"center_lock":
			return front and rear and int(value(&"center_diff")) == 1

		&"front_diff":
			return front

		&"rear_diff":
			return rear

		&"front_power", &"front_coast", &"front_preload":
			return front and int(value(&"front_diff")) == 1

		&"rear_power", &"rear_coast", &"rear_preload":
			return rear and int(value(&"rear_diff")) == 1

	var span: Array = limits(id)

	return is_choice(id) or span[1] > span[0]


func value(id: StringName) -> float:
	if not values.has(id):
		return stock_value(id)

	if is_choice(id):
		return clampf(values[id], 0.0, options(id).size() - 1)

	var span: Array = limits(id)

	return clampf(values[id], span[0], maxf(span[0], span[1]))


func changed(id: StringName) -> bool:
	return usable(id) and not is_equal_approx(value(id), stock_value(id))


func is_tuned() -> bool:
	return not values.is_empty()


func set_value(id: StringName, to: float) -> void:
	var span: Array = limits(id) if not is_choice(id) else [0.0, options(id).size() - 1, 1.0, 1.0]
	to = clampf(snappedf(to, span[3]), span[0], maxf(span[0], span[1]))

	if is_equal_approx(to, stock_value(id)):
		values.erase(id)
	else:
		values[id] = to


func step(id: StringName, by: int) -> void:
	if is_choice(id):
		set_value(id, posmod(int(value(id)) + by, options(id).size()))
		return

	set_value(id, value(id) + by * limits(id)[2])


func share(id: StringName, of_value: float) -> float:
	var span: Array = limits(id)

	return clampf(inverse_lerp(span[0], span[1], of_value), 0.0, 1.0) if span[1] > span[0] else 0.0


func set_share(id: StringName, to: float) -> void:
	var span: Array = limits(id)
	set_value(id, lerpf(span[0], span[1], to))


func reset(id: StringName) -> void:
	values.erase(id)


func reset_all() -> void:
	values.clear()


func stock_value(id: StringName) -> float:
	var key: String = String(id)
	if key.begins_with(GEAR):
		return stock.drivetrain.gear_ratios[_gear_at(id)]

	var end: int = 1 if key.ends_with("_r") else 0

	var suspension: SuspensionConfig = stock.suspension[end]
	var drivetrain: DrivetrainConfig = stock.drivetrain
	var chassis: ChassisConfig = stock.chassis

	if id in PERCENTS:
		return 100.0

	match id:
		&"launch":
			var engine: EngineConfig = _engine_source().engine
			if _is_automatic():
				engine = stock.engine

			return snappedf(maxf(engine.converter_stall_rpm, engine.idle_rpm), 1.0)

		&"final_drive":
			return drivetrain.final_drive_ratio

		&"shift_time":
			return drivetrain.shift_delay_seconds

		&"impact_f", &"impact_r":
			return roundf(suspension.damper_knee_ratio * 100.0)

		&"balance":
			return roundf(stock.front_weight * 100.0)

		&"steer_calm":
			return roundf(chassis.steer_speed_sensitivity * 100.0)

		&"ackermann":
			return roundf(chassis.ackermann_factor * 100.0)

		&"layout":
			if not stock.driven[0]:
				return 1.0

			return 2.0 if stock.driven[1] else 0.0

		&"front_share":
			if _is_all_wheel():
				return roundf(drivetrain.center_front_torque_share * 100.0)

			return SWAP_FRONT_SHARE

		&"center_diff":
			return _diff_index(drivetrain.center_differential) if _is_all_wheel() else 1.0

		&"center_lock":
			if _is_all_wheel():
				return roundf(drivetrain.center_differential.power_lock * 100.0)

			return SWAP_CENTER_LOCK

		&"front_diff":
			return _diff_index(drivetrain.front_differential)

		&"rear_diff":
			return _diff_index(drivetrain.rear_differential)

		&"front_power":
			return roundf(drivetrain.front_differential.power_lock * 100.0)

		&"front_coast":
			return roundf(drivetrain.front_differential.coast_lock * 100.0)

		&"front_preload":
			return drivetrain.front_differential.preload_nm

		&"rear_power":
			return roundf(drivetrain.rear_differential.power_lock * 100.0)

		&"rear_coast":
			return roundf(drivetrain.rear_differential.coast_lock * 100.0)

		&"rear_preload":
			return drivetrain.rear_differential.preload_nm

		&"spring_f", &"spring_r":
			return suspension.spring_stiffness / 1000.0

		&"arb_f":
			return chassis.front_arb_stiffness / 1000.0

		&"arb_r":
			return chassis.rear_arb_stiffness / 1000.0

		&"camber_f", &"camber_r":
			return suspension.static_camber_deg

		&"toe_f", &"toe_r":
			return suspension.static_toe_deg

		&"caster":
			return suspension.caster_deg

		&"bump_f", &"bump_r":
			return suspension.damper_bump

		&"rebound_f", &"rebound_r":
			return suspension.damper_rebound

		&"pressure_f", &"pressure_r":
			return stock.tires[end].cold_pressure_kpa

		&"width_f", &"width_r":
			return roundf(suspension.wheel_width * 1000.0)

		&"brake_bias":
			var front: float = chassis.front_brakes.max_torque_nm
			return roundf(100.0 * front / (front + chassis.rear_brakes.max_torque_nm))

		&"downforce":
			return stock.aero.downforce_coefficient

		&"aero_balance":
			return roundf(stock.aero.front_share * 100.0)

		&"steer_lock":
			return chassis.max_steer_angle_deg

	return 0.0


func limits(id: StringName) -> Array:
	var key: String = String(id)
	if key.begins_with(GEAR):
		return _gear_limits(id)

	var held: float = stock_value(id)
	var engine: EngineConfig = _engine_source().engine
	var end: int = 1 if key.ends_with("_r") else 0

	match id:
		&"torque":
			return [80.0, 150.0, 5.0, 1.0]

		&"low_torque":
			return [60.0, 140.0, 5.0, 1.0]

		&"peak_rpm":
			return [
				maxf(-1500.0, snappedf(1100.0 - engine.cam_peak_rpm, 100.0)),
				1500.0,
				100.0,
				100.0,
			]

		&"limiter":
			var lowest: float = snappedf(engine.idle_rpm + 3000.0 - engine.rev_limiter_rpm, 100.0)
			return [maxf(-1500.0, lowest), 1500.0, 100.0, 100.0]

		&"flywheel", &"engine_braking":
			return [50.0, 200.0, 10.0, 1.0]

		&"launch":
			var most: float = engine.rev_limiter_rpm + value(&"limiter") - 1000.0
			return [minf(1000.0, held), maxf(most, held), 100.0, 1.0]

		&"boost":
			return [50.0, 150.0, 5.0, 1.0]

		&"throttle":
			return [40.0, 200.0, 10.0, 1.0]

		&"down_rpm":
			var down: float = _engine_source().drivetrain.auto_downshift_rpm
			var floor_rpm: float = snappedf(engine.idle_rpm + 200.0 - down, 100.0)

			return [clampf(floor_rpm, -500.0, 0.0), 1000.0, 100.0, 100.0]

		&"impact_f", &"impact_r":
			return [20.0, 100.0, 5.0, 1.0]

		&"cushion_f", &"cushion_r":
			return [50.0, 200.0, 10.0, 1.0]

		&"spacer_f", &"spacer_r":
			return [0.0, 50.0, 5.0, 5.0]

		&"balance":
			return [maxf(held - BALANCE_SWING, 30.0), minf(held + BALANCE_SWING, 70.0), 1.0, 1.0]

		&"steer_speed":
			return [50.0, 200.0, 10.0, 1.0]

		&"steer_calm":
			return [0.0, 100.0, 5.0, 1.0]

		&"ackermann":
			return [-100.0, 100.0, 5.0, 1.0]

		&"final_drive":
			return [snappedf(held * 0.7, 0.05), snappedf(held * 1.4, 0.05), 0.05, 0.001]

		&"shift_time":
			return [0.05, 0.4, 0.01, 0.01]

		&"shift_rpm":
			var up: float = _engine_source().drivetrain.auto_upshift_rpm
			var low: float = snappedf(engine.idle_rpm + 2000.0 - up, 100.0)
			var high: float = engine.rev_limiter_rpm + value(&"limiter") - 100.0 - up

			return [low, floorf(high / 100.0) * 100.0, 100.0, 100.0]

		&"front_share":
			return [10.0, 90.0, 5.0, 1.0]

		&"center_lock", &"front_power", &"front_coast", &"rear_power", &"rear_coast":
			return [0.0, 100.0, 5.0, 1.0]

		&"front_preload", &"rear_preload":
			return [0.0, 200.0, 10.0, 1.0]

		&"ride_f", &"ride_r":
			var lowest: float = -floorf(_room_mm(end) / 5.0) * 5.0

			return [clampf(lowest, -60.0, 0.0), 80.0, 5.0, 5.0]

		&"spring_f", &"spring_r":
			var by: float = maxf(roundf(held * 0.05), 1.0)
			return [roundf(held * 0.5), roundf(held * 2.0), by, 0.1]

		&"arb_f", &"arb_r":
			return [0.0, maxf(roundf(held * 2.0), 10.0), 0.5, 0.1]

		&"camber_f", &"camber_r":
			return [-5.0, 1.0, 0.25, 0.05]

		&"toe_f", &"toe_r":
			return [-1.0, 1.0, 0.05, 0.01]

		&"caster":
			return [0.0, 10.0, 0.5, 0.1]

		&"bump_f", &"bump_r", &"rebound_f", &"rebound_r":
			return [snappedf(held * 0.4, 100.0), snappedf(held * 2.0, 100.0), 100.0, 10.0]

		&"pressure_f", &"pressure_r":
			return [150.0, 320.0, 5.0, 1.0]

		&"size_f", &"size_r":
			var ride: float = value(&"ride_r" if end == 1 else &"ride_f")
			var most: float = floorf((_room_mm(end) + ride) * 2.0 / 10.0) * 10.0

			return [-60.0, clampf(most, 0.0, 100.0), 10.0, 10.0]

		&"width_f", &"width_r":
			return [maxf(held - 60.0, 145.0), held + 100.0, 10.0, 1.0]

		&"rim_f", &"rim_r":
			var suspension: SuspensionConfig = stock.suspension[end]
			var radius: float = suspension.wheel_radius + value(
				&"size_r" if end == 1 else &"size_f"
			) / 2000.0
			var most: float = (radius - SIDEWALL_M - suspension.rim_radius) * 2.0 / INCH_M

			return [-3.0, clampf(floorf(most * 2.0) / 2.0, 0.0, 3.0), 0.5, 0.5]

		&"wheel_weight":
			return [70.0, 130.0, 5.0, 1.0]

		&"brake_power":
			return [60.0, 160.0, 5.0, 1.0]

		&"brake_bias":
			return [45.0, 85.0, 1.0, 1.0]

		&"handbrake":
			return [0.0, 200.0, 10.0, 1.0]

		&"downforce":
			return [-0.2, 2.0, 0.05, 0.01]

		&"aero_balance":
			return [0.0, 100.0, 5.0, 1.0]

		&"weight":
			return [75.0, 125.0, 1.0, 1.0]

		&"steer_lock":
			return [20.0, 60.0, 1.0, 1.0]

	return [0.0, 0.0, 1.0, 1.0]


func text(id: StringName) -> String:
	if not usable(id):
		return "-"

	if is_choice(id):
		return options(id)[int(value(id))]

	var now: float = value(id)
	var key: String = String(id)

	if key.begins_with(GEAR) or id == &"final_drive":
		return "%.2f" % now

	var engine: EngineConfig = _engine_source().engine

	match id:
		&"peak_rpm":
			return "%d rpm" % roundi(engine.cam_peak_rpm + now)

		&"limiter":
			return "%d rpm" % roundi(engine.rev_limiter_rpm + now)

		&"launch":
			return "%d rpm" % roundi(now)

		&"shift_time":
			return "%d ms" % roundi(now * 1000.0)

		&"shift_rpm":
			return "%d rpm" % roundi(_engine_source().drivetrain.auto_upshift_rpm + now)

		&"down_rpm":
			return "%d rpm" % roundi(_engine_source().drivetrain.auto_downshift_rpm + now)

		&"spacer_f", &"spacer_r":
			return "None" if is_zero_approx(now) else "+%d mm" % roundi(now)

		&"front_preload", &"rear_preload":
			return "%d Nm" % roundi(now)

		&"ride_f", &"ride_r":
			return "Stock" if is_zero_approx(now) else "%+d mm" % roundi(now)

		&"spring_f", &"spring_r":
			return "%d N/mm" % roundi(now)

		&"arb_f", &"arb_r":
			return "%.1f kN/m" % now

		&"camber_f", &"camber_r":
			return "%.2f°" % now

		&"toe_f", &"toe_r":
			return "%+.2f°" % now

		&"caster":
			return "%.1f°" % now

		&"bump_f", &"bump_r", &"rebound_f", &"rebound_r":
			return "%d Ns/m" % roundi(now)

		&"pressure_f", &"pressure_r":
			return "%d kPa" % roundi(now)

		&"size_f", &"size_r":
			var radius: float = stock.suspension[1 if key.ends_with("_r") else 0].wheel_radius
			return "%d mm" % roundi(radius * 2000.0 + now)

		&"width_f", &"width_r":
			return "%d mm" % roundi(now)

		&"rim_f", &"rim_r":
			return "Stock" if is_zero_approx(now) else "%+.1f in" % now

		&"brake_bias", &"aero_balance", &"balance":
			return "%d%% front" % roundi(now)

		&"downforce":
			return "%.2f" % now

		&"weight":
			var saved: float = TuneCatalog.EXHAUSTS[int(value(&"exhaust"))][2]
			return "%d kg" % roundi(stock.chassis.vehicle_mass * now / 100.0 - saved)

		&"steer_lock":
			return "%d°" % roundi(now)

	return "%d%%" % roundi(now)


func build() -> CarBuild:
	var made := CarBuild.new()
	made.front_weight = stock.front_weight
	made.wheelbase_m = stock.wheelbase_m
	made.track_m = stock.track_m
	var exhaust: Array = TuneCatalog.EXHAUSTS[int(value(&"exhaust"))]
	made.mass_share = value(&"weight") / 100.0 - exhaust[2] / stock.chassis.vehicle_mass

	if changed(&"balance"):
		made.front_weight = value(&"balance") / 100.0
		made.weight_shift_m = (made.front_weight - stock.front_weight) * stock.wheelbase_m

	made.spacer_m = [value(&"spacer_f") / 1000.0, value(&"spacer_r") / 1000.0]
	made.track_m += made.spacer_m[0] + made.spacer_m[1]

	var source: CarSetup = _engine_setup()
	made.voice = source._definition if source != self else null

	_build_engine(made, source.stock)
	_build_add_ons(made, source)
	_build_drivetrain(made, source.stock)
	_build_chassis(made)

	for end in 2:
		_build_end(made, end)

	made.cg_height_m = stock.cg_height_m - (made.drop_m[0] + made.drop_m[1]) * 0.5

	return made


func _build_engine(made: CarBuild, source: CarBuild) -> void:
	var engine := source.engine.duplicate() as EngineConfig
	var torque: float = value(&"torque") / 100.0

	engine.boost *= torque
	engine.displacement = minf(
		engine.displacement * torque * value(&"low_torque") / 100.0,
		engine.boost,
	)

	engine.cam_peak_rpm += value(&"peak_rpm")
	if engine.peak_end_rpm > 0.0:
		engine.peak_end_rpm += value(&"peak_rpm")

	engine.rev_limiter_rpm += value(&"limiter")
	engine.max_rpm = maxf(engine.max_rpm, engine.rev_limiter_rpm + 200.0)

	engine.flywheel_inertia *= value(&"flywheel") / 100.0
	engine.engine_braking_factor *= value(&"engine_braking") / 100.0

	engine.converter_torque_ratio = stock.engine.converter_torque_ratio
	if _is_automatic():
		engine.converter_stall_rpm = stock.engine.converter_stall_rpm

	if changed(&"launch"):
		engine.converter_stall_rpm = value(&"launch")

	made.engine = engine


func _build_add_ons(made: CarBuild, source: CarSetup) -> void:
	var engine: EngineConfig = made.engine

	var kit: Array = TuneCatalog.TURBOS[int(value(&"turbo_kit"))]
	var exhaust: Array = TuneCatalog.EXHAUSTS[int(value(&"exhaust"))]

	var factory: Dictionary = CarAudio.CHARACTER.get(source.car_id, { })
	var factory_turbo: float = factory.get("turbo", 0.0)
	var boost: float = value(&"boost") / 100.0 if usable(&"boost") else 1.0

	engine.boost *= exhaust[1]

	if int(value(&"turbo_kit")) > 0:
		var span: float = engine.rev_limiter_rpm - engine.idle_rpm

		engine.turbo_from_rpm = engine.idle_rpm + span * kit[2]
		engine.turbo_full_rpm = engine.idle_rpm + span * kit[3]
		engine.turbo_gain = kit[1] * boost

		engine.boost *= kit[4]
		engine.displacement *= kit[4]

		made.sound = {
			"turbo": kit[5] * lerpf(1.0, boost, 0.5),
			"spool": [engine.turbo_from_rpm, engine.turbo_full_rpm],
			"lag": kit[6],
			"flutter": kit[7],
		}
	elif factory_turbo > 0.0 and changed(&"boost"):
		var spool: Array = factory["spool"]

		engine.turbo_from_rpm = spool[0]
		engine.turbo_full_rpm = spool[1]
		engine.turbo_gain = TuneCatalog.FACTORY_BOOST_GAIN * (boost - 1.0)

		made.sound = { "turbo": factory_turbo * lerpf(1.0, boost, 0.5) }

	if changed(&"exhaust"):
		made.sound["loud_db"] = exhaust[3]
		made.sound["crackle"] = maxf(factory.get("crackle", 0.0), exhaust[4])
		made.sound["shift_pop"] = maxf(factory.get("shift_pop", 0.0), exhaust[5])


func _build_drivetrain(made: CarBuild, source: CarBuild) -> void:
	var drivetrain := stock.drivetrain.duplicate() as DrivetrainConfig
	var ratios: Array[float] = stock.drivetrain.gear_ratios.duplicate()

	for i in range(1, ratios.size() - 1):
		ratios[i + 1] = value(StringName(GEAR + str(i)))

	drivetrain.gear_ratios = ratios
	drivetrain.final_drive_ratio = value(&"final_drive")
	drivetrain.shift_delay_seconds = value(&"shift_time")

	var shifts: DrivetrainConfig = source.drivetrain
	var up: float = shifts.auto_upshift_rpm + value(&"shift_rpm")
	up = minf(up, made.engine.rev_limiter_rpm - 100.0)
	var scale: float = up / shifts.auto_upshift_rpm

	drivetrain.auto_upshift_rpm = up
	drivetrain.auto_light_upshift_rpm = shifts.auto_light_upshift_rpm * scale
	drivetrain.auto_kickdown_rpm = shifts.auto_kickdown_rpm * scale
	drivetrain.auto_downshift_rpm = shifts.auto_downshift_rpm

	if changed(&"down_rpm"):
		var most: float = up * DOWNSHIFT_TOP_SHARE
		var down: float = value(&"down_rpm")

		drivetrain.auto_downshift_rpm = minf(shifts.auto_downshift_rpm + down, most)
		drivetrain.auto_kickdown_rpm = minf(shifts.auto_kickdown_rpm * scale + down, most)

	var layout: int = int(value(&"layout"))
	made.driven = [layout != 1, layout != 0]

	drivetrain.front_differential = _build_diff(drivetrain.front_differential, "front")
	drivetrain.rear_differential = _build_diff(drivetrain.rear_differential, "rear")

	var center := drivetrain.center_differential.duplicate() as DifferentialConfig
	if layout == 2:
		drivetrain.center_front_torque_share = value(&"front_share") / 100.0
		center.type = DIFF_TYPES[int(value(&"center_diff"))]

		if changed(&"center_lock") or not _is_all_wheel():
			center.power_lock = value(&"center_lock") / 100.0
			center.coast_lock = center.power_lock * COAST_PER_POWER

		if not _is_all_wheel():
			center.preload_nm = SWAP_CENTER_PRELOAD_NM

	drivetrain.center_differential = center
	made.drivetrain = drivetrain


func _build_diff(from: DifferentialConfig, end: String) -> DifferentialConfig:
	var diff := from.duplicate() as DifferentialConfig
	diff.type = DIFF_TYPES[int(value(StringName(end + "_diff")))]
	diff.power_lock = value(StringName(end + "_power")) / 100.0
	diff.coast_lock = value(StringName(end + "_coast")) / 100.0
	diff.preload_nm = value(StringName(end + "_preload"))

	return diff


func _build_chassis(made: CarBuild) -> void:
	var chassis := stock.chassis.duplicate() as ChassisConfig
	chassis.vehicle_mass *= made.mass_share
	chassis.front_arb_stiffness = value(&"arb_f") * 1000.0
	chassis.rear_arb_stiffness = value(&"arb_r") * 1000.0
	chassis.max_steer_angle_deg = value(&"steer_lock")
	chassis.ackermann_factor = value(&"ackermann") / 100.0
	chassis.steer_rate_deg_s *= value(&"steer_speed") / 100.0
	chassis.steer_speed_sensitivity = value(&"steer_calm") / 100.0
	chassis.throttle_ramp_speed *= value(&"throttle") / 100.0

	var front := chassis.front_brakes.duplicate() as BrakeConfig
	var rear := chassis.rear_brakes.duplicate() as BrakeConfig
	var power: float = value(&"brake_power") / 100.0

	front.max_torque_nm *= power
	rear.max_torque_nm *= power

	if changed(&"brake_bias"):
		var both: float = front.max_torque_nm + rear.max_torque_nm
		front.max_torque_nm = both * value(&"brake_bias") / 100.0
		rear.max_torque_nm = both - front.max_torque_nm

	front.handbrake_torque_nm *= value(&"handbrake") / 100.0
	rear.handbrake_torque_nm *= value(&"handbrake") / 100.0

	chassis.front_brakes = front
	chassis.rear_brakes = rear
	made.chassis = chassis

	var aero := stock.aero.duplicate() as AeroConfig
	aero.downforce_coefficient = value(&"downforce")
	aero.front_share = value(&"aero_balance") / 100.0
	made.aero = aero


func _build_end(made: CarBuild, end: int) -> void:
	var side: String = "_r" if end == 1 else "_f"
	var from: SuspensionConfig = stock.suspension[end]
	var suspension := from.duplicate() as SuspensionConfig

	suspension.spring_stiffness = value(StringName("spring" + side)) * 1000.0
	suspension.static_camber_deg = value(StringName("camber" + side))
	suspension.static_toe_deg = value(StringName("toe" + side))
	suspension.damper_bump = value(StringName("bump" + side))
	suspension.damper_rebound = value(StringName("rebound" + side))
	suspension.damper_knee_ratio = value(StringName("impact" + side)) / 100.0
	suspension.bump_stop_stiffness *= value(StringName("cushion" + side)) / 100.0

	if end == 0:
		suspension.caster_deg = value(&"caster")

	var grown: float = value(StringName("size" + side)) / 2000.0
	suspension.wheel_radius += grown
	suspension.rim_radius += value(StringName("rim" + side)) * INCH_M * 0.5

	var width: float = value(StringName("width" + side)) / 1000.0
	var widened: float = width / from.wheel_width if changed(StringName("width" + side)) else 1.0
	suspension.wheel_width = from.wheel_width * widened

	var bigger: float = suspension.wheel_radius / from.wheel_radius
	var rimmed: float = suspension.rim_radius / from.rim_radius
	var heft: float = value(&"wheel_weight") / 100.0

	suspension.wheel_inertia *= heft * bigger * bigger * sqrt(widened) * (0.5 + 0.5 * rimmed)
	suspension.unsprung_mass *= heft * bigger * pow(widened, 0.3) * (0.7 + 0.3 * rimmed)

	var profile: float = from.sidewall_m() / maxf(suspension.sidewall_m(), 0.02)
	suspension.tire_stiffness *= pow(profile, PROFILE_STIFFNESS_POWER)

	var sag: float = from.alignment_compression
	var carried: float = made.front_weight / stock.front_weight
	if end == 1:
		carried = (1.0 - made.front_weight) / (1.0 - stock.front_weight)

	var load_share: float = made.mass_share * carried
	var settled: float = sag * from.wheel_rate() / suspension.wheel_rate() * load_share

	var drop: float = -value(StringName("ride" + side)) / 1000.0
	var moved: float = settled - sag - drop

	suspension.alignment_compression = settled
	suspension.suspension_rest_length += moved
	suspension.max_compression_m = maxf(from.travel_m() + moved - grown, settled + BUMP_ROOM_M)

	made.drop_m[end] = drop
	made.rim_scale[end] = rimmed
	made.suspension.append(suspension)

	made.tires.append(_build_tire(end, side, widened, profile))


func _build_tire(end: int, side: String, widened: float, profile: float) -> Tire:
	var tire := stock.tires[end].duplicate() as Tire
	var compound: Array = TuneCatalog.COMPOUNDS[int(value(StringName("compound" + side)))]

	tire.long_D *= compound[1]
	tire.lat_D *= compound[1]
	tire.loose_grip = compound[2] / compound[1]
	tire.optimal_temp_c += compound[3]
	tire.grip_window_c *= compound[4]
	tire.wear_rate_scale *= compound[5]

	tire.cold_pressure_kpa = value(StringName("pressure" + side))
	tire.reference_load_n *= pow(widened, WIDTH_GRIP_POWER)
	tire.lat_B *= pow(profile, PROFILE_SHARPNESS_POWER)

	return tire


func _read() -> void:
	var car := (load(path) as PackedScene).instantiate() as Node3D
	var made := CarBuild.new()

	made.chassis = car.get(&"config")
	made.aero = car.get(&"aero_config")
	made.engine = car.get_node(^"Engine").get(&"config")
	var gearbox: Node = car.get_node(^"Drivetrain")
	made.drivetrain = gearbox.get(&"config")
	_automatic = gearbox.get(&"transmission_type") == Drivetrain.TransmissionType.AUTOMATIC

	for wheel_name: String in ["WheelFL", "WheelRL"]:
		var wheel: Node3D = car.get_node("Wheels/" + wheel_name)
		made.suspension.append(wheel.get(&"suspension_config"))
		made.tires.append(wheel.get(&"tire_model"))
		made.driven.append(wheel.get(&"is_driven"))

	var front: Vector3 = (car.get_node(^"Wheels/WheelFL") as Node3D).position
	var rear: Vector3 = (car.get_node(^"Wheels/WheelRL") as Node3D).position
	var center: Vector3 = (car.find_child("CenterOfMass", true, false) as Node3D).position

	var suspension: SuspensionConfig = made.suspension[0]

	made.wheelbase_m = rear.z - front.z
	made.track_m = absf(front.x) * 2.0
	made.front_weight = clampf((rear.z - center.z) / made.wheelbase_m, 0.2, 0.8)
	made.cg_height_m = center.y - front.y + suspension.suspension_rest_length \
			- suspension.alignment_compression + suspension.wheel_radius

	stock = made
	_definition = car.get_node(^"Body").get(&"definition")
	car_id = EngineBank.car_id(_definition)

	car.free()


func _engine_setup() -> CarSetup:
	var at: int = int(values.get(&"swap", 0.0))

	return self if at <= 0 or at >= _donors.size() else of(_donors[at])


func _engine_source() -> CarBuild:
	return _engine_setup().stock


func _is_automatic() -> bool:
	return _automatic


func _is_all_wheel() -> bool:
	return stock.driven[0] and stock.driven[1]


func _factory_turbo() -> float:
	return CarAudio.CHARACTER.get(_engine_setup().car_id, { }).get("turbo", 0.0)


static func _names(table: Array[Array]) -> Array[String]:
	var names: Array[String] = []
	for row in table:
		names.append(row[0])

	return names


func _diff_index(diff: DifferentialConfig) -> float:
	return float(maxi(DIFF_TYPES.find(diff.type), 0))


func _room_mm(end: int) -> float:
	var suspension: SuspensionConfig = stock.suspension[end]
	var room: float = suspension.travel_m() - suspension.alignment_compression - BUMP_ROOM_M

	return maxf(room * 1000.0, 0.0)


func _gear_at(id: StringName) -> int:
	return String(id).trim_prefix(GEAR).to_int() + 1


func _gear_limits(id: StringName) -> Array:
	var at: int = _gear_at(id)
	var ratios: Array[float] = stock.drivetrain.gear_ratios
	var held: float = ratios[at]

	var low: float = held * 0.6
	var high: float = held * 1.5

	if at > 2:
		var below: StringName = StringName(GEAR + str(at - 2))
		high = minf(high, values.get(below, ratios[at - 1]) - 0.02)

	if at < ratios.size() - 1:
		var above: StringName = StringName(GEAR + str(at))
		low = maxf(low, values.get(above, ratios[at + 1]) + 0.02)

	return [snappedf(low, 0.001), snappedf(high, 0.001), 0.05, 0.001]


static func _ordinal(number: int) -> String:
	match number:
		1:
			return "1st"

		2:
			return "2nd"

		3:
			return "3rd"

	return "%dth" % number
