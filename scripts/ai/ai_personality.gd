class_name AIPersonality
extends RefCounted

enum Style { CAREFUL, CALM, HURRIED, RECKLESS, DISTRACTED, RACER, RACING }

enum Temper { STOPS, CARRIES_ON, FLEES, CHASES }

const SPREAD: float = 0.08

const RACING_ACCEL: float = 6.0
const RACING_HEADWAY_S: float = 0.5

var style: Style = Style.CALM
var temper: Temper = Temper.STOPS

var pace: float = 1.0
var bend_pace: float = 1.0

var accel: float = 2.2
var brake: float = 2.6

var headway_s: float = 1.4
var gap_m: float = 2.0

var reaction_s: float = 0.4
var patience_s: float = 8.0
var yield_s: float = 3.5
var stops_at_junctions: bool = false

var weave: float = 0.3
var boldness: float = 0.0
var overtake_below: float = 0.5
var uses_oncoming_lane: bool = false
var keeps_to: int = 0

var dodges: bool = true
var zones_out: bool = false

var has_abs: bool = true
var launches: bool = false
var slides: bool = false
var parks: bool = false
var gawks: bool = false
var pushes: bool = false
var brake_checks: bool = false


static func roll(shares: Array[float]) -> AIPersonality:
	var total: float = 0.0
	for share in shares:
		total += share

	var left: float = randf() * total
	var chosen: int = Style.CALM

	for i in range(shares.size()):
		left -= shares[i]
		if left <= 0.0 and shares[i] > 0.0:
			chosen = i

			break

	return make(chosen as Style)


static func make(kind: Style) -> AIPersonality:
	var who := AIPersonality.new()
	who.style = kind

	match kind:
		Style.CAREFUL:
			who._set_driving(0.72, 0.75, 1.4, 1.9, 2.3, 3.2)
			who._set_manners(0.7, 14.0, 5.0, 0.35, 0.0, 1)
			who.stops_at_junctions = true
			who.temper = Temper.STOPS
			who.parks = true
			who.gawks = true
		Style.CALM:
			who._set_driving(0.94, 0.95, 2.2, 2.6, 1.5, 2.2)
			who._set_manners(0.45, 8.0, 3.5, 0.5, 0.45, 1)
			who.boldness = 0.15
			who.temper = _pick([Temper.STOPS, Temper.CARRIES_ON, Temper.FLEES], [0.6, 0.3, 0.1])
			who.parks = true
			who.gawks = randf() < 0.6
		Style.HURRIED:
			who._set_driving(1.18, 1.05, 3.0, 3.4, 0.95, 1.6)
			who._set_manners(0.25, 5.0, 2.8, 0.45, 0.88, -1)
			who.boldness = 0.65
			who.uses_oncoming_lane = randf() < 0.7
			who.temper = _pick([Temper.CARRIES_ON, Temper.FLEES, Temper.STOPS], [0.5, 0.3, 0.2])
			who.pushes = true
		Style.RECKLESS:
			who._set_driving(1.4, 1.06, 4.2, 5.0, 0.6, 1.1)
			who._set_manners(0.12, 3.0, 1.6, 0.6, 0.97, -1)
			who.boldness = 1.0
			who.uses_oncoming_lane = true
			who.temper = _pick([Temper.CHASES, Temper.FLEES, Temper.CARRIES_ON], [0.55, 0.35, 0.1])
			who.has_abs = false
			who.pushes = true
			who.brake_checks = true
		Style.DISTRACTED:
			who._set_driving(0.88, 0.9, 1.8, 2.6, 1.7, 2.6)
			who._set_manners(1.4, 10.0, 3.5, 0.85, 0.0, 0)
			who.dodges = false
			who.zones_out = true
			who.has_abs = false
			who.gawks = true
			who.temper = _pick([Temper.STOPS, Temper.CARRIES_ON], [0.8, 0.2])
		Style.RACER:
			who._set_driving(1.42, 1.08, 4.6, 5.5, 0.7, 1.4)
			who._set_manners(0.08, 3.0, 1.8, 0.35, 0.97, -1)
			who.boldness = 1.0
			who.uses_oncoming_lane = true
			who.temper = _pick([Temper.FLEES, Temper.CHASES, Temper.CARRIES_ON], [0.45, 0.35, 0.2])
			who.has_abs = false
			who.launches = true
			who.slides = true
			who.pushes = true
		Style.RACING:
			who._set_driving(1.0, 1.0, RACING_ACCEL, 5.0, RACING_HEADWAY_S, 2.0)
			who._set_manners(0.1, 4.0, 1.0, 0.0, 1.0, 0)
			who.boldness = 1.0
			who.temper = Temper.CARRIES_ON
			who.launches = true

	return who


static func racing(skill: float, grip: float) -> AIPersonality:
	var who := make(Style.RACING)
	who.pace = 1.0
	who.bend_pace = skill * grip
	who.accel = RACING_ACCEL
	who.headway_s = RACING_HEADWAY_S

	return who


func _set_driving(
		speed: float,
		bends: float,
		speeding_up: float,
		slowing: float,
		headway: float,
		gap: float,
) -> void:
	pace = speed * randf_range(1.0 - SPREAD, 1.0 + SPREAD)
	bend_pace = bends * randf_range(1.0 - SPREAD * 0.5, 1.0 + SPREAD * 0.5)
	accel = speeding_up * randf_range(1.0 - SPREAD * 2.0, 1.0 + SPREAD * 2.0)
	brake = slowing
	headway_s = headway * randf_range(1.0 - SPREAD * 2.0, 1.0 + SPREAD * 2.0)
	gap_m = gap


func _set_manners(
		reaction: float,
		patience: float,
		give_way: float,
		drifting: float,
		overtaking: float,
		lane: int,
) -> void:
	reaction_s = reaction * randf_range(0.7, 1.3)
	patience_s = patience * randf_range(0.75, 1.25)
	yield_s = give_way
	weave = drifting * randf_range(0.7, 1.3)
	overtake_below = overtaking
	keeps_to = lane


static func _pick(options: Array, shares: Array) -> Temper:
	var left: float = randf()

	for i in range(options.size()):
		left -= shares[i]
		if left <= 0.0:
			return options[i]

	return options[-1]
