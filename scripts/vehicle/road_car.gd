class_name RoadCar
extends RigidBody3D

var wheels: Array[Wheel] = []
var axles: Array[Array] = []

var damage: CarDamage
var deformer: CarDeformer

var panel_damage: PanelDamage
var wheel_damage: WheelDamage

var impacts: ImpactResponse

var scraping: CarScraping
var crash_effects: CrashEffects

var tire_smoke: TireSmoke
var tire_marks: TireMarks

var terrain_spray: TerrainSpray
var tire_rut: TireRut


static func velocity_at(body: RigidBody3D, point: Vector3) -> Vector3:
	var com: Vector3 = body.to_global(body.center_of_mass)

	return body.linear_velocity + body.angular_velocity.cross(point - com)


func front_axle() -> Array[Wheel]:
	var result: Array[Wheel] = []
	result.assign(axles[0])

	return result


func rear_axle() -> Array[Wheel]:
	var result: Array[Wheel] = []
	result.assign(axles[-1])

	return result


static func step_tires(
		delta: float,
		smoke: TireSmoke,
		marks: TireMarks,
		spray: TerrainSpray,
		rut: TireRut,
) -> void:
	smoke.step(delta)
	marks.step(delta, smoke.sources)
	spray.step(delta)
	rut.step(delta)


func fit_damage(
		definition: CarDefinition,
		panel_root: Node3D,
		panel_list: Array[CarPanel],
		host: Node,
		shared_shards: CrashShards = null,
		shared_sparks: ScrapeSparks = null,
		paint: Color = Color.TRANSPARENT,
) -> void:
	wheel_damage = WheelDamage.new(self, wheels, deformer)
	if definition != null:
		wheel_damage.use_definition(definition)

	deformer.crashed.connect(wheel_damage.on_crash)

	crash_effects = CrashEffects.new(self, shared_shards)
	if paint.a > 0.0:
		crash_effects.use_paint(paint)

	host.add_child(crash_effects)
	deformer.crashed.connect(crash_effects.on_crash)

	if definition != null:
		panel_damage = PanelDamage.new(self, panel_root, panel_list)
		deformer.crashed.connect(panel_damage.on_crash)

	scraping = CarScraping.new(self, shared_sparks)
	impacts = ImpactResponse.new(self)

	add_child(CrashAudio.new(self))


func remember_motion(velocity: Vector3) -> void:
	wheel_damage.remember(velocity)
	panel_damage.remember(velocity)
	crash_effects.remember(velocity)


func drop_damage() -> void:
	deformer = null
	wheel_damage = null
	panel_damage = null
	crash_effects = null
	scraping = null
	impacts = null
