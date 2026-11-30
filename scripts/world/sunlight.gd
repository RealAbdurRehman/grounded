extends DirectionalLight3D

const COMPATIBILITY_COLOR: Color = Color.WHITE
const COMPATIBILITY_ENERGY: float = 1.0


func _ready() -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return

	light_color = COMPATIBILITY_COLOR
	light_energy = COMPATIBILITY_ENERGY
