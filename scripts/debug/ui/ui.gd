class_name UI
extends Node

@export var vehicle: Vehicle
@export var telemetry: Telemetry
@export var weight_transfer: WeightTransfer

@export var enabled: bool = true

var _visible: bool = true
var _locked: bool = true
var _reset_layout: bool = false

var _locked_flag: Array = [true]

var _show_vectors: Array = [true]
var _show_garage: Array = [false]

var _fly_camera: Array = [false]
var _time_scale: Array = [1.0]

var _ai_cars: Array = [0]

var _ui_scale: float = 1.0
var _ui_scale_edit: Array = [1.0]

var _display: Vector2 = Vector2.ZERO

var _left_w: float = 0.0
var _right_w: float = 0.0

var _bar_h: float = 0.0

var _camera: GameCamera
var _dashboard: VehiclePanel
var _garage: GaragePanel

var _tabs: Array = []


func _ready() -> void:
	process_priority = 100
	add_to_group("car_followers")

	await get_tree().physics_frame

	_garage = GaragePanel.new(vehicle, telemetry, weight_transfer)
	_build_tabs()


func _process(delta: float) -> void:
	if not enabled or _dashboard == null:
		return

	var real_delta: float = delta / maxf(Engine.time_scale, 0.001)
	_dashboard.update(real_delta)

	for tab in _tabs:
		tab[1].update(real_delta)

	if not _visible:
		return

	ImGui.GetIO().FontGlobalScale = _ui_scale

	DebugDraw3D.enabled = _show_vectors[0]
	Engine.time_scale = _time_scale[0]

	UITheme.push()

	_update_layout()
	_draw_toolbar()
	_draw_dashboard()
	_draw_tuning()
	_draw_garage()

	UITheme.pop()

	_locked = _locked_flag[0]
	_reset_layout = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		_visible = not _visible


func follow_car(car: Vehicle) -> void:
	vehicle = car
	if _dashboard == null:
		return

	_garage.vehicle = car

	for tab in _tabs:
		tab[1].close()

	_build_tabs()


func _build_tabs() -> void:
	UITheme.set_wheels(vehicle.wheels)
	_dashboard = VehiclePanel.new(vehicle, telemetry, weight_transfer)

	_tabs = [
		["Tires", TiresTab.new(vehicle, telemetry, weight_transfer)],
		["Engine", EngineTab.new(vehicle, telemetry, weight_transfer)],
		["Drive", DrivetrainTab.new(vehicle, telemetry, weight_transfer)],
		["Ride", RideTab.new(vehicle, telemetry, weight_transfer)],
		["Chassis", ChassisTab.new(vehicle, telemetry, weight_transfer)],
		["Aero", AeroTab.new(vehicle, telemetry, weight_transfer)],
		["Wind", WindTab.new(vehicle, telemetry, weight_transfer)],
		["Assists", AssistsTab.new(vehicle, telemetry, weight_transfer)],
		["Damage", DamageTab.new(vehicle, telemetry, weight_transfer)],
	]

	if weight_transfer != null:
		_tabs.append(["Balance", BalanceTab.new(vehicle, telemetry, weight_transfer)])


func _update_layout() -> void:
	var unit: float = ImGui.GetFontSize()
	_display = ImGui.GetIO().DisplaySize

	_left_w = clampf(_display.x * 0.175, unit * 22.0, unit * 28.0)
	_right_w = clampf(_display.x * 0.225, unit * 30.0, unit * 34.0)
	_bar_h = unit * 2.9


func _begin_panel(title: String, rect: Rect2, extra_flags: int = 0, open: Array = []) -> bool:
	var flags: int = extra_flags

	if _locked:
		ImGui.SetNextWindowPos(rect.position, ImGui.Cond_Always)
		ImGui.SetNextWindowSize(rect.size, ImGui.Cond_Always)

		flags |= (
			ImGui.WindowFlags_NoMove | ImGui.WindowFlags_NoResize | ImGui.WindowFlags_NoCollapse
			| ImGui.WindowFlags_NoSavedSettings | ImGui.WindowFlags_NoDocking
		)
	else:
		var condition: int = ImGui.Cond_Always if _reset_layout else ImGui.Cond_FirstUseEver
		ImGui.SetNextWindowPos(rect.position, condition)
		ImGui.SetNextWindowSize(rect.size, condition)

	return ImGui.Begin(title, open, flags)


func _draw_toolbar() -> void:
	var width: float = maxf(_display.x - _left_w - _right_w, 100.0)
	var rect := Rect2(_left_w, _display.y - _bar_h, width, _bar_h)

	if _begin_panel("Toolbar", rect, ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoTitleBar):
		var unit: float = ImGui.GetFontSize()

		ImGui.AlignTextToFramePadding()
		ImGui.TextColored(UITheme.ACCENT, "GROUNDED")

		_toolbar_divider()
		ImGui.Checkbox("Force vectors", _show_vectors)
		ImGui.SameLine()
		ImGui.Checkbox("Lock layout", _locked_flag)
		ImGui.SameLine()
		ImGui.Checkbox("Garage", _show_garage)
		ImGui.SameLine()

		_draw_camera_toggle()

		_toolbar_divider()
		ImGui.TextDisabled("Time")
		ImGui.SameLine()
		ImGui.SetNextItemWidth(unit * 5.0)
		ImGui.SliderFloatEx("##time_scale", _time_scale, 0.05, 1.0, "%.2fx", 0)

		_toolbar_divider()
		ImGui.TextDisabled("UI scale")
		ImGui.SameLine()
		ImGui.SetNextItemWidth(unit * 4.0)
		ImGui.SliderFloatEx("##ui_scale", _ui_scale_edit, 0.8, 1.4, "%.2f", 0)
		if ImGui.IsItemDeactivatedAfterEdit():
			_ui_scale = _ui_scale_edit[0]

		ImGui.SameLine()
		if ImGui.Button("Reset layout"):
			_reset_layout = true

	ImGui.End()


func _draw_camera_toggle() -> void:
	if _camera == null:
		_camera = get_tree().get_first_node_in_group("game_camera") as GameCamera
		if _camera == null:
			return

	_fly_camera[0] = _camera.current_mode == GameCamera.CameraMode.FLY
	if ImGui.Checkbox("Debug cam", _fly_camera):
		_camera.set_fly_mode(_fly_camera[0])


func _toolbar_divider() -> void:
	ImGui.SameLineEx(0.0, ImGui.GetFontSize() * 0.6)
	ImGui.AlignTextToFramePadding()
	ImGui.TextDisabled("|")
	ImGui.SameLineEx(0.0, ImGui.GetFontSize() * 0.6)


func _draw_garage() -> void:
	if not _show_garage[0]:
		return

	var unit: float = ImGui.GetFontSize()
	var width: float = unit * 26.0

	var middle: float = (_left_w + _display.x - _right_w) * 0.5
	var rect := Rect2(middle - width * 0.5, unit, width, 0.0)

	if _begin_panel("Garage", rect, 0, _show_garage):
		_garage.draw()
		_draw_traffic()

	ImGui.End()


func _draw_traffic() -> void:
	var traffic := get_tree().get_first_node_in_group("traffic") as Traffic
	if traffic == null:
		return

	ImGui.Separator()
	ImGui.AlignTextToFramePadding()
	ImGui.TextDisabled("AI cars")
	ImGui.SameLine()
	ImGui.SetNextItemWidth(-1.0)
	ImGui.SliderIntEx("##ai_cars", _ai_cars, 0, Traffic.MAX_CARS, "%d", 0)
	if ImGui.IsItemDeactivatedAfterEdit():
		traffic.set_count(_ai_cars[0])
	elif not ImGui.IsItemActive():
		_ai_cars[0] = traffic.car_count


func _draw_dashboard() -> void:
	if _begin_panel("Vehicle", Rect2(0.0, 0.0, _left_w, _display.y)):
		_dashboard.draw()

	ImGui.End()


func _draw_tuning() -> void:
	var rect := Rect2(_display.x - _right_w, 0.0, _right_w, _display.y)

	if _begin_panel("Tuning", rect) and ImGui.BeginTabBar("tuning_tabs"):
		for tab in _tabs:
			if ImGui.BeginTabItem(tab[0]):
				tab[1].draw()
				ImGui.EndTabItem()

		ImGui.EndTabBar()

	ImGui.End()
