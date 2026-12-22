extends Node

const SHORTEST_TARGET_MS: float = 11.0
const START_PIXELS: float = 3.5e6

const LOWEST_SCALE: float = 0.5
const STEP: float = 0.05

const FIXED_MS: float = 5.0

const SLOW_RATIO: float = 1.05
const FAST_RATIO: float = 1.02

const SLOW_HOLD_S: float = 0.5
const RAISE_AFTER_S: float = 8.0

const SETTLE_S: float = 2.5
const RETRY_AFTER_S: float = 60.0

const USEFUL_GAIN_MS: float = 0.6
const AIM_SHARE: float = 0.9

const MIPMAP_BIAS_SHARE: float = 0.5

const SHADOW_DISTANCE_M: float = 70.0

var scale: float = 1.0

var _target_ms: float = 16.7
var _smooth_ms: float = 16.7

var _slow_s: float = 0.0
var _calm_s: float = 0.0
var _settle_s: float = 0.0

var _before_ms: float = 0.0
var _floor: float = LOWEST_SCALE
var _ceiling: float = 1.0

var _retry_s: float = 0.0
var _raised_s: float = INF
var _judge: bool = false


func _ready() -> void:
	add_to_group(GameSettings.GROUP)
	get_tree().node_added.connect(_on_node_added)
	_stop_mouse_viewports.call_deferred()

	if RenderingServer.get_current_rendering_method() == "forward_plus":
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR

	_target_ms = maxf(
		1000.0 / maxf(DisplayServer.screen_get_refresh_rate(), 30.0),
		SHORTEST_TARGET_MS,
	)
	_smooth_ms = _target_ms

	GameSettings.start(get_tree())
	_apply_resolution()


func apply_setting(id: StringName) -> void:
	match id:
		&"resolution":
			_apply_resolution()

		&"shadows":
			for sun in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
				_cast_shadow(sun as DirectionalLight3D)


func _apply_resolution() -> void:
	var fixed: float = GameSettings.resolution()
	set_process(fixed <= 0.0)

	if fixed > 0.0:
		_apply(fixed)
		return

	_floor = LOWEST_SCALE
	_ceiling = 1.0
	_retry_s = 0.0
	_judge = false

	var window: Vector2i = DisplayServer.window_get_size()
	_apply(sqrt(START_PIXELS / maxf(float(window.x) * float(window.y), 1.0)))


func _cast_shadow(sun: DirectionalLight3D) -> void:
	if not sun.has_meta(&"casts"):
		sun.set_meta(&"casts", sun.shadow_enabled)

	sun.shadow_enabled = sun.get_meta(&"casts") and GameSettings.value(&"shadows") == 0


func _apply(target: float) -> void:
	target = snappedf(clampf(target, LOWEST_SCALE, 1.0), 0.01)
	if is_equal_approx(target, scale) and is_equal_approx(get_viewport().scaling_3d_scale, target):
		return

	scale = target
	print(
		"RenderQuality: 3D scale %.2f (smoothed frame %.1f ms, target %.1f ms)"
		% [scale, _smooth_ms, _target_ms]
	)

	var viewport: Viewport = get_viewport()
	viewport.scaling_3d_scale = scale
	viewport.texture_mipmap_bias = log(scale) / log(2.0) * MIPMAP_BIAS_SHARE
	_settle_s = SETTLE_S


func _scale_to_hit_target() -> float:
	var per_scale_squared: float = maxf(_smooth_ms - FIXED_MS, 1.0) / (scale * scale)
	var wanted: float = sqrt(maxf(_target_ms * AIM_SHARE - FIXED_MS, 0.5) / per_scale_squared)

	return minf(wanted, scale - STEP)


func _process(delta: float) -> void:
	_smooth_ms = lerpf(_smooth_ms, delta * 1000.0, 0.05)
	_retry_s = maxf(_retry_s - delta, 0.0)

	if _retry_s <= 0.0:
		_floor = LOWEST_SCALE
		_ceiling = 1.0

	if _settle_s > 0.0:
		_settle_s -= delta
		_slow_s = 0.0
		_calm_s = 0.0

		return

	if _judge:
		_judge = false
		if _smooth_ms > _before_ms - USEFUL_GAIN_MS:
			_floor = minf(scale + STEP, 1.0)
			_retry_s = RETRY_AFTER_S
			_apply(_floor)

			return

	_raised_s += delta

	if _smooth_ms > _target_ms * SLOW_RATIO:
		_slow_s += delta
		_calm_s = 0.0
	else:
		_slow_s = maxf(_slow_s - delta * 0.5, 0.0)
		_calm_s += delta if _smooth_ms < _target_ms * FAST_RATIO else 0.0

	if _slow_s > SLOW_HOLD_S and scale > _floor:
		if _raised_s < RAISE_AFTER_S:
			_ceiling = maxf(scale - STEP, _floor)
			_retry_s = RETRY_AFTER_S

		_before_ms = _smooth_ms
		_judge = true
		_apply(_scale_to_hit_target())
		_slow_s = 0.0
	elif _calm_s > RAISE_AFTER_S and scale < _ceiling and _retry_s <= 0.0:
		_raised_s = 0.0
		_apply(scale + STEP)
		_calm_s = 0.0


func _stop_mouse_viewports() -> void:
	for node in get_tree().root.find_children("MouseViewport", "SubViewport", true, false):
		(node as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_node_added(node: Node) -> void:
	if node.name == &"MouseViewport":
		_stop_mouse_viewports.call_deferred()

	var sun := node as DirectionalLight3D
	if sun == null:
		return

	_cast_shadow(sun)

	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = minf(
		sun.directional_shadow_max_distance,
		SHADOW_DISTANCE_M,
	)
