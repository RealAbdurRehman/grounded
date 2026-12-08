class_name EngineBank
extends RefCounted

const ROOT: String = "res://assets/audio/engines/"


class Loop extends RefCounted:
	var stream: AudioStream
	var rpm: float = 0.0
	var gain: float = 1.0


var loops: Array[Loop] = []

var on_chain: PackedInt32Array = PackedInt32Array()
var off_chain: PackedInt32Array = PackedInt32Array()
var limiter: int = 0

var on_match: PackedFloat32Array = PackedFloat32Array()
var off_match: PackedFloat32Array = PackedFloat32Array()
var load_match: PackedFloat32Array = PackedFloat32Array()

var reference_rpm: float = 2000.0

static var _loaded: Dictionary[String, EngineBank] = { }


static func car_id(definition: CarDefinition) -> String:
	return definition.resource_path.get_file().get_basename()


static func of(definition: CarDefinition) -> EngineBank:
	if definition == null:
		return null

	var car: String = car_id(definition)
	if not _loaded.has(car):
		_loaded[car] = _read(ROOT + car + "/")

	return _loaded[car]


static func _read(folder: String) -> EngineBank:
	if not ResourceLoader.exists(folder + "bank.json"):
		push_warning("No engine sounds in " + folder)

		return null

	var data: Dictionary = (load(folder + "bank.json") as JSON).data
	var bank := EngineBank.new()
	bank.reference_rpm = float(data["rate"]) * 120.0 / float(data["cycle_samples"])

	var idle: int = bank._add(folder, data["idle"])
	bank.on_chain.append(idle)
	bank.off_chain.append(idle)

	for entry: Dictionary in data["on"]:
		bank.on_chain.append(bank._add(folder, entry))

	for entry: Dictionary in data["off"]:
		bank.off_chain.append(bank._add(folder, entry))

	bank.limiter = bank._add(folder, data["limiter"])

	bank.on_match = PackedFloat32Array(data["on_match"])
	bank.off_match = PackedFloat32Array(data["off_match"])
	bank.load_match = PackedFloat32Array(data["load_match"])

	return bank


func _add(folder: String, entry: Dictionary) -> int:
	var loop := Loop.new()
	loop.stream = load(folder + str(entry["file"]))
	loop.rpm = float(entry["rpm"])
	loop.gain = db_to_linear(float(entry["gain_db"]))
	loops.append(loop)

	return loops.size() - 1
