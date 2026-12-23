class_name TuneCatalog
extends RefCounted

const TABS: Array[Dictionary] = [
	{
		"name": "Engine",
		"groups": {
			"Engine": {
				&"swap": "Engine swap",
				&"torque": "Torque",
				&"low_torque": "Low-end torque",
				&"peak_rpm": "Torque peak",
				&"limiter": "Rev limiter",
			},
			"Add-ons": { &"turbo_kit": "Turbo", &"boost": "Boost pressure", &"exhaust": "Exhaust" },
			"Feel": {
				&"flywheel": "Flywheel weight",
				&"engine_braking": "Engine braking",
				&"launch": "Launch RPM",
				&"throttle": "Throttle response",
			},
		},
	},
	{
		"name": "Gearbox",
		"groups": {
			"Gear ratios": { &"gears": "" },
			"Transmission": {
				&"final_drive": "Final drive",
				&"shift_time": "Shift time",
				&"shift_rpm": "Upshift RPM",
				&"down_rpm": "Downshift RPM",
			},
		},
	},
	{
		"name": "Drivetrain",
		"groups": {
			"Power": {
				&"layout": "Drive layout",
				&"front_share": "Front torque split",
				&"center_diff": "Center diff",
				&"center_lock": "Center lock",
			},
			"Front differential": {
				&"front_diff": "Type",
				&"front_power": "Power lock",
				&"front_coast": "Coast lock",
				&"front_preload": "Preload",
			},
			"Rear differential": {
				&"rear_diff": "Type",
				&"rear_power": "Power lock",
				&"rear_coast": "Coast lock",
				&"rear_preload": "Preload",
			},
		},
	},
	{
		"name": "Suspension",
		"groups": {
			"Front": {
				&"ride_f": "Ride height",
				&"spring_f": "Spring rate",
				&"arb_f": "Anti-roll bar",
				&"camber_f": "Camber",
				&"toe_f": "Toe",
				&"caster": "Caster",
			},
			"Rear": {
				&"ride_r": "Ride height",
				&"spring_r": "Spring rate",
				&"arb_r": "Anti-roll bar",
				&"camber_r": "Camber",
				&"toe_r": "Toe",
			},
		},
	},
	{
		"name": "Dampers",
		"groups": {
			"Front": {
				&"bump_f": "Bump damping",
				&"rebound_f": "Rebound damping",
				&"impact_f": "High-speed damping",
				&"cushion_f": "Bump stops",
			},
			"Rear": {
				&"bump_r": "Bump damping",
				&"rebound_r": "Rebound damping",
				&"impact_r": "High-speed damping",
				&"cushion_r": "Bump stops",
			},
		},
	},
	{
		"name": "Tires",
		"groups": {
			"Front": { &"compound_f": "Compound", &"pressure_f": "Tire pressure" },
			"Rear": { &"compound_r": "Compound", &"pressure_r": "Tire pressure" },
		},
	},
	{
		"name": "Wheels",
		"groups": {
			"Front": {
				&"size_f": "Tire diameter",
				&"width_f": "Tire width",
				&"rim_f": "Rim size",
				&"spacer_f": "Wheel spacers",
			},
			"Rear": {
				&"size_r": "Tire diameter",
				&"width_r": "Tire width",
				&"rim_r": "Rim size",
				&"spacer_r": "Wheel spacers",
			},
			"All wheels": { &"wheel_weight": "Wheel weight" },
		},
	},
	{
		"name": "Brakes",
		"groups": {
			"Brakes": {
				&"brake_power": "Brake force",
				&"brake_bias": "Brake bias",
				&"handbrake": "Handbrake force",
			},
		},
	},
	{
		"name": "Body",
		"groups": {
			"Aero": { &"downforce": "Downforce", &"aero_balance": "Aero balance" },
			"Weight": { &"weight": "Car weight", &"balance": "Weight distribution" },
			"Steering": {
				&"steer_lock": "Steering lock",
				&"ackermann": "Ackermann",
				&"steer_speed": "Steering speed",
				&"steer_calm": "Speed sensitivity",
			},
		},
	},
]

const HINTS: Dictionary = {
	&"swap": "Drop in another car's engine.",
	&"torque": "More pull everywhere.",
	&"low_torque": "More pull at low revs.",
	&"peak_rpm": "The revs where it pulls hardest.",
	&"limiter": "How high the engine can rev.",
	&"flywheel": "Lighter revs up faster.",
	&"engine_braking": "How much it slows when you lift off.",
	&"launch": "The revs used to pull away.",
	&"turbo_kit": "Big pulls much harder, but later.",
	&"boost": "More boost, more power.",
	&"exhaust": "Louder, with more bangs and a bit more power.",
	&"throttle": "How fast the gas comes on.",
	&"final_drive": "Higher for pickup, lower for top speed.",
	&"shift_time": "How long a gear change takes.",
	&"shift_rpm": "When the auto shifts up.",
	&"down_rpm": "When the auto shifts down.",
	&"layout": "Which wheels get the power.",
	&"front_share": "More front is safe, more rear slides.",
	&"center_diff": "How front and rear share the power.",
	&"center_lock": "How tightly front and rear are joined.",
	&"front_diff": "Limited slip stops one wheel spinning.",
	&"rear_diff": "Locked is great for drifting.",
	&"front_power": "How much it locks on the gas.",
	&"front_coast": "How much it locks when you lift off.",
	&"front_preload": "A bit of lock all the time.",
	&"rear_power": "How much it locks on the gas.",
	&"rear_coast": "How much it locks when you lift off.",
	&"rear_preload": "A bit of lock all the time.",
	&"ride_f": "Lower grips better but hits bumps.",
	&"ride_r": "Lower grips better but hits bumps.",
	&"spring_f": "Stiff leans less. Soft soaks up bumps.",
	&"spring_r": "Stiff leans less. Soft soaks up bumps.",
	&"arb_f": "Less lean, but too much pushes wide.",
	&"arb_r": "Less lean, but too much slides the rear.",
	&"camber_f": "Minus gives more grip in corners.",
	&"camber_r": "Minus gives more grip in corners.",
	&"toe_f": "Minus turns sharper. Plus feels steadier.",
	&"toe_r": "Plus keeps the rear calm.",
	&"caster": "More makes the wheel heavier.",
	&"bump_f": "How firm it feels over bumps.",
	&"bump_r": "How firm it feels over bumps.",
	&"rebound_f": "Stops the car bouncing.",
	&"rebound_r": "Stops the car bouncing.",
	&"impact_f": "How firm it is on big hits.",
	&"impact_r": "How firm it is on big hits.",
	&"cushion_f": "Stops it bottoming out on jumps.",
	&"cushion_r": "Stops it bottoming out on jumps.",
	&"compound_f": "Grip for road or dirt.",
	&"compound_r": "Grip for road or dirt.",
	&"pressure_f": "Too low feels mushy. Too high slips.",
	&"pressure_r": "Too low feels mushy. Too high slips.",
	&"size_f": "Small is quicker. Big is faster.",
	&"size_r": "Small is quicker. Big is faster.",
	&"width_f": "Wider grips more.",
	&"width_r": "Wider grips more.",
	&"rim_f": "Bigger is sharper but bumpier.",
	&"rim_r": "Bigger is sharper but bumpier.",
	&"spacer_f": "Wider stance, less lean.",
	&"spacer_r": "Wider stance, less lean.",
	&"wheel_weight": "Lighter is quicker.",
	&"brake_power": "Stops harder, until the tires slide.",
	&"brake_bias": "Front is safer. Rear turns in more.",
	&"handbrake": "How hard it grabs.",
	&"downforce": "More grip at speed, less top speed.",
	&"aero_balance": "Which end gets pushed down more.",
	&"weight": "Lighter is better everywhere.",
	&"balance": "Front is steady. Rear turns in more.",
	&"steer_lock": "How far the front wheels turn.",
	&"ackermann": "Higher turns the inside wheel more.",
	&"steer_speed": "How fast the wheels turn.",
	&"steer_calm": "Less steering when you're going fast.",
}

const ENGINES: Dictionary = {
	"honda_civic_fd2": "Civic 2.0",
	"jeep_wrangler": "Wrangler V6",
	"lexus_lc500": "LC 500 V8",
	"mitsubishi_lancer_evo6": "Evo 2.0T",
	"nissan_march": "March 1.2",
	"porsche_930_turbo": "930 flat-six",
	"subaru_impreza": "22B 2.2T",
	"subaru_impreza_wagon": "WRX 2.0T",
	"volkswagen_golf": "GTI 2.0T",
}

const COMPOUNDS: Array[Array] = [
	["Stock", 1.0, 1.0, 0.0, 1.0, 1.0],
	["Sport", 1.07, 0.93, 8.0, 0.9, 1.5],
	["Semi-slick", 1.14, 0.8, 16.0, 0.8, 2.5],
	["Slick", 1.22, 0.65, 24.0, 0.7, 4.0],
	["All-terrain", 0.94, 1.18, -5.0, 1.2, 0.7],
	["Rally", 0.9, 1.3, -5.0, 1.2, 1.0],
	["Drift", 0.85, 0.9, 10.0, 1.2, 3.0],
]

const TURBOS: Array[Array] = [
	["Stock", 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, false],
	["Small", 0.18, 0.12, 0.32, 1.0, 0.7, 0.25, false],
	["Big", 0.45, 0.38, 0.62, 0.94, 1.1, 0.7, true],
]

const EXHAUSTS: Array[Array] = [
	["Stock", 1.0, 0.0, 0.0, 0.0, 0.0],
	["Sport", 1.03, 8.0, 1.5, 0.6, 0.25],
	["Straight pipe", 1.06, 18.0, 3.5, 1.2, 0.6],
]

const FACTORY_BOOST_GAIN: float = 0.4

const DIFFS: Array[String] = ["Open", "Limited slip", "Locked"]
const LAYOUTS: Array[String] = ["FWD", "RWD", "AWD"]
