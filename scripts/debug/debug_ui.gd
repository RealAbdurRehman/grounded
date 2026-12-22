class_name DebugUI
extends Node

const ENABLED: bool = false

const PANELS: String = "res://scripts/debug/ui/ui.gd"


func _enter_tree() -> void:
	if not ENABLED:
		for child in get_children():
			child.set_script(null)

		return

	var panels: Node = $UI
	var data: Node = $TelemetryData

	panels.set_script(load(PANELS))
	panels.set(&"vehicle", data.get(&"vehicle"))
	panels.set(&"telemetry", data)
	panels.set(&"weight_transfer", $WeightTransferData)
