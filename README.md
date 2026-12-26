<p align="center">
  <img src="./media/logo.svg" width="220" alt="Grounded" />
</p>

<p align="center">
  <i>A physics based driving sim built in Godot, where every force on the car comes from simulated tires, suspension, and a full drivetrain.</i>
</p>

<p align="center">
  <img src="./media/demo.gif" alt="Demo">
  <br>
  <a href="https://realabdurrehman.itch.io/grounded">Live demo</a>
</p>

> [!NOTE]
> The web build is only a preview, with lower detail, performance, and long loading times. Grounded is meant to be played on desktop, so download it for the full experience.

## About

A physics based driving sim built in Godot, with simulated tires, suspension and drivetrain. Crashes deform the body, and damage to car parts affect how the car drives. Terrain and other factors affect handling too. You can race against AI cars or drive around freely, and pick a car and tune it with lots of customization options.

I have always been fascinated by car games, and after reading a blog post on vehicle physics, I finally had the motivation to make my own. It started almost on a whim, but I'm really happy with how it turned out. It's pretty realistic, since it even accounts for things like wind and ambient temperature.

The deformation and damage still aren't that good, but I'd like to improve them, maybe with a soft body approach. That might end up being its own project, though.

## Features

- Simulated tires (they also visually compress with the load!), suspension and drivetrain
- Crash damage with deformation and detachable parts
- Mechanical damage to the engine, radiator, gearbox and more
- Multiple tunable cars
- Multiple maps with different types of terrain
- AI traffic
- Races with multiple difficulty levels
- Automatic or manual transmission
- Assists like ABS, traction control and stability control
- Tire temperature and wear
- Adjustable wind and weather
- Effects like skid marks, tire smoke, ruts, dust and water ripples
- Dynamic engine, tire and crash audio

## Screenshots

<p align="center">
  <img src="./media/preview1.jpg" width="49%" alt="Cockpit view of a car driving.">
  <img src="./media/preview2.jpg" width="49%" alt="Car driving on a dirt road.">
  <img src="./media/preview3.jpg" width="49%" alt="Car driving on a mud road.">
  <img src="./media/preview4.jpg" width="49%" alt="Car driving on the highway.">
  <img src="./media/preview5.jpg" width="49%" alt="Car wading through water.">
  <img src="./media/preview6.jpg" width="49%" alt="Two cars crashing.">
</p>

## Controls

| Key             | Action                 |
| --------------- | ---------------------- |
| `W` / `S`       | Throttle / brake       |
| `A` / `D`       | Steer                  |
| `Space`         | Handbrake              |
| `P`             | Parking brake          |
| `E` / `Q`       | Gear up / down         |
| `M`             | Switch transmission    |
| `T` / `Y` / `U` | Toggle ABS / TCS / ESC |
| `C`             | Change camera          |
| `R`             | Repair car             |
| `F`             | Unflip car             |
| `Tab`           | Tire panel             |
| `Enter`         | Race menu              |
| `Esc`           | Pause                  |

_Additional controls are listed in the in-game controls menu._

## Technology

- Godot
- GDScript
- GDShader
- Jolt Physics

## Development Notes

- **Tire and grip model.** This was pretty much the hardest part to get right since the tires are what dictate how a car drives and feels in the end more than anything else. I had to do a ton of tuning and bug fixing to make things feel realistic.
- **Damage.** Adding damage and deformation was fun but needed to be optimized a lot and it took a long time making it look somewhat convincing and good looking.
- **Performance.** As always, performance was a really big issue. The AI cars, and all the other effects added up and optimizing them was difficult and time consuming.
- **Web export.** The browser export needed even more optimization, plus extra work to get things like the extensions running.

## Running Locally

Clone the repository:

```bash
git clone https://github.com/RealAbdurRehman/grounded.git
```

Open Godot 4.7, click **Import**, and select the `project.godot` file in the cloned folder. Then press `F5` to run the game.

## Sources

- Wassim, [Programming Vehicles in Games](https://wassimulator.com/blog/programming/programming_vehicles_in_games.html)
- Punyawee Srisuchat, _Development of a Car Physics Engine for Games_
- Neha Dike, _Physics Simulation for an Automotive Simulator_
- Samuel K. Clark (ed.), _Mechanics of Pneumatic Tires_

## Credits

**Cars** by [vecarz](https://sketchfab.com/heynic) (modified):

- CC BY 4.0: [Civic](https://sketchfab.com/3d-models/honda-civic-typer-98-gen6-wwwvecarzcom-1f0d3d471bee42908e336b11da6b5e61), [Lancer](https://sketchfab.com/3d-models/mitsubishi-lancer-evolution-6-wwwvecarzcom-c3d5dcd8ff724bc88c46760d92fc5188), [WRX Wagon](https://sketchfab.com/3d-models/subaru-wrx-wagon-gg-589f5dc710844ee191e1a96809c67a62)
- CC BY-NC 4.0: [LC 500](https://sketchfab.com/3d-models/lexus-lc-500-wald-sports-line-wwwvecarzcom-120879ad2666438b86d080dcf26621fa), [March](https://sketchfab.com/3d-models/nissan-march-12sr-wwwvecarzcom-084ab1ae1f0a441089ebe41aa1e35806), [Golf](https://sketchfab.com/3d-models/none-60c87f48ba28491c9748a083371fd8ce)
- CC BY-NC-SA 4.0: [Wrangler](https://sketchfab.com/3d-models/jeep-wrangler-adventure-rubicon-wwwvecarzcom-aae5b65c544d40a4b8eaf95d907e67cd), [911 Turbo](https://sketchfab.com/3d-models/porsche-911930-turbo-1975-wwwvecarzcom-1b576d8b56e445fe8595e1b3fc07bcfe), [Impreza](https://sketchfab.com/3d-models/subaru-impreza-coupe-wrx-type-r-sti-757ef77568f54339aa524d3b03437890)

**Engines** (CC BY 4.0, modified): [Mantas Macidulskas](https://sketchfab.com/3d-models/car-engine-8738c3efc1364a438f1cce8ae4e7629b), [Scuderia Morello](https://sketchfab.com/3d-models/f6-boxer-engine-5700259eeb494b8f8a0b8f63486c59cc), [gamers_universe](https://sketchfab.com/3d-models/low-poly-car-engine-7bd4187a0ec7478eb60ceff5813005d0), [DRIVER-FIRE](https://sketchfab.com/3d-models/subaru-22b-rally-engine-19b4f03c77544a2084e2600e210e809b)

**Road props** (modified): [danimow](https://sketchfab.com/3d-models/guardrail-road-76e85683d30c4e6ba35da370467b7aa6), [FrodoUndead](https://sketchfab.com/3d-models/road-signs-c39bf97110494b5db3de84165211f592), [Solarliu](https://sketchfab.com/3d-models/road-traffic-sign-13eeb2da01c046a1a0fc8ce8a7e262ab) (CC BY 4.0), [JoTrain](https://sketchfab.com/3d-models/road-signs-asset-pack-australian-american-39f78cfba0e7469c8e4251a0b2c5d583) ([Sketchfab Standard](https://sketchfab.com/licenses))

**Sounds:** [Halleck](https://freesound.org/people/Halleck/) via [Stunt Rally](https://github.com/stuntrally/stuntrally) (CC BY-SA 3.0, modified), CC0 clips from [Freesound](https://freesound.org)

**Other:** [Poly Haven](https://polyhaven.com), [ambientCG](https://ambientcg.com), [CosmoTreeGen](https://github.com/FrogCosmonaut/cosmo_tree_gen), [Terrain3D](https://github.com/TokisanGames/Terrain3D), [Road Generator](https://github.com/TheDuckCow/godot-road-generator), [imgui-godot](https://github.com/pkdawson/imgui-godot), [Roboto](https://github.com/googlefonts/roboto-classic), [engine-sim](https://github.com/ange-yaghi/engine-sim)

## AI Disclosure

I made the car physics myself, using AI to help explain the car physics from my sources so I could turn them into code, and to help refactor and optimize it. Beyond that, I mostly used AI for shaders, effects like ruts and ripples, visuals for stuff like terrain, and a lot of optimizing and tuning. I also used it for things I had no idea how to make, like the AI cars and opponents.
