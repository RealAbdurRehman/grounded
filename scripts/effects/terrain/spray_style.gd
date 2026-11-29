class_name SprayStyle
extends RefCounted

enum Shape {
	CLOD,
	STONE,
	TUFT,
	BLADE,
	GRAIN,
}

enum Matter {
	SOIL,
	GRAVEL,
	SAND,
	SNOW,
	GRASS,
}


class Layer extends RefCounted:
	var shape: Shape = Shape.CLOD
	var matter: Matter = Matter.SOIL

	var amount: float = 1.0
	var size_m: float = 0.03

	var color: Color = Color.WHITE
	var other_color: Color = Color.WHITE

	var from_rolling: float = 0.5
	var clump: int = 1

	var drag: float = 0.2
	var bounce: float = 0.15

	var lies_for_s: float = 2.0
	var gloss: float = 0.0


var dust: float = 0.0
var dust_from_rolling: float = 1.0

var dust_color: Color = Color(0.6, 0.5, 0.4)

var dust_size_m: float = 0.5
var dust_growth_m: float = 1.5

var dust_life_s: float = 2.5
var dust_opacity: float = 0.7
var dust_rise_mps: float = 0.1

var layers: Array[Layer] = []


func add_layer(
	shape: Shape,
	matter: Matter,
	amount: float,
	size_m: float,
	color: Color,
	other_color: Color,
) -> Layer:
	var layer := Layer.new()
	layer.shape = shape
	layer.matter = matter

	layer.amount = amount
	layer.size_m = size_m

	layer.color = color
	layer.other_color = other_color

	layers.append(layer)

	return layer


static func gravel() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 0.9
	style.dust_color = Color(0.86, 0.8, 0.71)

	style.dust_size_m = 0.27
	style.dust_growth_m = 0.9
	style.dust_life_s = 1.15
	style.dust_opacity = 0.75
	style.dust_rise_mps = 0.05

	var stones: Layer = style.add_layer(
		Shape.STONE,
		Matter.GRAVEL,
		0.6,
		0.022,
		Color(1.5, 1.4, 1.25),
		Color(0.8, 0.77, 0.72),
	)

	stones.from_rolling = 0.8
	stones.bounce = 0.35
	stones.lies_for_s = 1.4

	var chips: Layer = style.add_layer(
		Shape.STONE,
		Matter.GRAVEL,
		0.9,
		0.012,
		Color(1.4, 1.32, 1.2),
		Color(0.9, 0.85, 0.77),
	)

	chips.from_rolling = 0.6
	chips.bounce = 0.3
	chips.lies_for_s = 0.8

	var grit: Layer = style.add_layer(
		Shape.GRAIN,
		Matter.GRAVEL,
		0.6,
		0.005,
		Color(1.4, 1.3, 1.15),
		Color(1.0, 0.92, 0.8),
	)

	grit.from_rolling = 0.4
	grit.lies_for_s = 0.2

	return style


static func dirt() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 1.0
	style.dust_color = Color(0.81, 0.69, 0.51)

	style.dust_size_m = 0.3
	style.dust_growth_m = 1.15
	style.dust_life_s = 1.4
	style.dust_opacity = 0.9
	style.dust_rise_mps = 0.15

	var clods: Layer = style.add_layer(
		Shape.CLOD,
		Matter.SOIL,
		0.35,
		0.024,
		Color(1.15, 0.95, 0.72),
		Color(0.75, 0.62, 0.48),
	)

	clods.from_rolling = 0.45
	clods.clump = 3
	clods.lies_for_s = 1.3

	var crumbs: Layer = style.add_layer(
		Shape.STONE,
		Matter.SOIL,
		0.8,
		0.01,
		Color(1.2, 1.0, 0.76),
		Color(0.8, 0.66, 0.5),
	)

	crumbs.from_rolling = 0.35
	crumbs.lies_for_s = 0.7

	var grains: Layer = style.add_layer(
		Shape.GRAIN,
		Matter.SOIL,
		0.6,
		0.005,
		Color(1.2, 1.0, 0.76),
		Color(0.85, 0.7, 0.53),
	)

	grains.from_rolling = 0.3
	grains.lies_for_s = 0.2

	return style


static func sand() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 0.95
	style.dust_color = Color(0.9, 0.78, 0.58)

	style.dust_size_m = 0.27
	style.dust_growth_m = 0.9
	style.dust_life_s = 0.95
	style.dust_opacity = 0.95
	style.dust_rise_mps = -0.2

	var grains: Layer = style.add_layer(
		Shape.GRAIN,
		Matter.SAND,
		1.8,
		0.0055,
		Color(2.1, 2.05, 1.9),
		Color(1.6, 1.52, 1.35),
	)

	grains.from_rolling = 0.45
	grains.drag = 0.7
	grains.lies_for_s = 0.12

	var clumps: Layer = style.add_layer(
		Shape.CLOD,
		Matter.SAND,
		0.2,
		0.016,
		Color(1.75, 1.7, 1.55),
		Color(1.35, 1.28, 1.12),
	)

	clumps.from_rolling = 0.2
	clumps.clump = 3
	clumps.bounce = 0.0
	clumps.lies_for_s = 0.5

	return style


static func grass() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 0.75
	style.dust_from_rolling = 0.0
	style.dust_color = Color(0.7, 0.61, 0.45)

	style.dust_size_m = 0.22
	style.dust_growth_m = 0.6
	style.dust_life_s = 0.85
	style.dust_opacity = 0.7
	style.dust_rise_mps = 0.05

	var tufts: Layer = style.add_layer(
		Shape.TUFT,
		Matter.GRASS,
		0.18,
		0.065,
		Color(0.85, 1.1, 0.45),
		Color(1.3, 1.15, 0.55),
	)

	tufts.from_rolling = 0.05
	tufts.drag = 0.5
	tufts.bounce = 0.12
	tufts.lies_for_s = 1.8

	var blades: Layer = style.add_layer(
		Shape.BLADE,
		Matter.GRASS,
		1.4,
		0.06,
		Color(0.85, 1.15, 0.45),
		Color(1.5, 1.3, 0.65),
	)

	blades.from_rolling = 0.35
	blades.clump = 3
	blades.drag = 2.6
	blades.bounce = 0.0
	blades.lies_for_s = 1.4

	var soil: Layer = style.add_layer(
		Shape.CLOD,
		Matter.SOIL,
		0.25,
		0.019,
		Color(1.1, 0.9, 0.66),
		Color(0.75, 0.62, 0.46),
	)

	soil.from_rolling = 0.0
	soil.clump = 3
	soil.lies_for_s = 1.2

	var crumbs: Layer = style.add_layer(
		Shape.STONE,
		Matter.SOIL,
		0.5,
		0.009,
		Color(1.15, 0.94, 0.7),
		Color(0.8, 0.66, 0.5),
	)

	crumbs.from_rolling = 0.05
	crumbs.lies_for_s = 0.7

	return style


static func snow() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 1.0
	style.dust_color = Color(0.96, 0.98, 1.0)

	style.dust_size_m = 0.3
	style.dust_growth_m = 1.1
	style.dust_life_s = 1.2
	style.dust_opacity = 0.95
	style.dust_rise_mps = -0.1

	var lumps: Layer = style.add_layer(
		Shape.CLOD,
		Matter.SNOW,
		0.4,
		0.028,
		Color(2.1, 2.15, 2.2),
		Color(1.7, 1.76, 1.9),
	)

	lumps.from_rolling = 0.4
	lumps.clump = 3
	lumps.drag = 0.5
	lumps.bounce = 0.05
	lumps.lies_for_s = 1.3

	var crumbs: Layer = style.add_layer(
		Shape.STONE,
		Matter.SNOW,
		0.7,
		0.011,
		Color(2.2, 2.25, 2.3),
		Color(1.8, 1.86, 2.0),
	)

	crumbs.from_rolling = 0.45
	crumbs.drag = 0.8
	crumbs.bounce = 0.05
	crumbs.lies_for_s = 0.7

	var flakes: Layer = style.add_layer(
		Shape.GRAIN,
		Matter.SNOW,
		1.0,
		0.0055,
		Color(2.4, 2.45, 2.5),
		Color(2.0, 2.06, 2.2),
	)

	flakes.from_rolling = 0.5
	flakes.drag = 2.2
	flakes.lies_for_s = 0.2

	return style


static func ice() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 0.65
	style.dust_from_rolling = 0.1
	style.dust_color = Color(0.93, 0.97, 1.0)

	style.dust_size_m = 0.17
	style.dust_growth_m = 0.55
	style.dust_life_s = 0.65
	style.dust_opacity = 0.45
	style.dust_rise_mps = 0.0

	var chips: Layer = style.add_layer(
		Shape.STONE,
		Matter.SNOW,
		0.5,
		0.012,
		Color(1.5, 1.85, 2.2),
		Color(1.2, 1.5, 1.9),
	)

	chips.from_rolling = 0.0
	chips.drag = 0.3
	chips.bounce = 0.35
	chips.lies_for_s = 0.7
	chips.gloss = 0.8

	var frost: Layer = style.add_layer(
		Shape.GRAIN,
		Matter.SNOW,
		0.5,
		0.0045,
		Color(2.2, 2.4, 2.6),
		Color(1.8, 2.0, 2.3),
	)

	frost.from_rolling = 0.0
	frost.drag = 1.5
	frost.lies_for_s = 0.2

	return style


static func mud() -> SprayStyle:
	var style := SprayStyle.new()

	style.dust = 0.95
	style.dust_from_rolling = 0.25
	style.dust_color = Color(0.5, 0.37, 0.25)

	style.dust_size_m = 0.22
	style.dust_growth_m = 0.6
	style.dust_life_s = 0.6
	style.dust_opacity = 0.9
	style.dust_rise_mps = -0.8

	var clumps: Layer = style.add_layer(
		Shape.CLOD,
		Matter.SOIL,
		0.7,
		0.042,
		Color(0.75, 0.53, 0.34),
		Color(0.45, 0.32, 0.21),
	)

	clumps.from_rolling = 0.55
	clumps.clump = 3
	clumps.drag = 0.1
	clumps.bounce = 0.0
	clumps.lies_for_s = 1.8
	clumps.gloss = 0.85

	var splats: Layer = style.add_layer(
		Shape.CLOD,
		Matter.SOIL,
		1.1,
		0.02,
		Color(0.77, 0.54, 0.35),
		Color(0.5, 0.35, 0.23),
	)

	splats.from_rolling = 0.5
	splats.bounce = 0.0
	splats.gloss = 0.9
	splats.lies_for_s = 1.2

	var drops: Layer = style.add_layer(
		Shape.GRAIN,
		Matter.SOIL,
		1.3,
		0.01,
		Color(0.6, 0.42, 0.27),
		Color(0.38, 0.27, 0.17),
	)

	drops.from_rolling = 0.5
	drops.lies_for_s = 0.4
	drops.gloss = 0.9

	return style
