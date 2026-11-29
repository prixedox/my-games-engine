# Engine

Shared Godot 4.7 code for the games in `~/projects/my/games` (Hradov '91, Come Up). GDScript, standard build.
Extracted from Hradov '91 at commit `4b46c43` (branch `campaign`); that repo holds the history.

Everything is generated in code: meshes, textures, sound and music. There are no asset files.

## What is in it

`addons/engine/`, one class per file, all `class_name` globals:

| Folder | What |
|---|---|
| `actor/` | People: procedural body mesh, skin, hair, clips, foot motor, player controller, pedestrian AI |
| `vehicle/` | Cars: builder, physics drive, damage, audio, FX, seats, traffic and story drivers |
| `world/` | District layout data (`EstateLayout`), builders for ground, buildings, props, skyline; 256 m cell streaming; lane and walk graphs; population |
| `police/` | Wanted level, crime log, officers, dispatch, police drivers |
| `combat/` | Health, weapons (specs, state, meshes), arsenal, throwables, pickups, wallet |
| `time/` | Game clock, day cycle, weather, rain, wetness, night lights, sky |
| `audio/` | Synth, sound and music generators, buses, SFX pool, ambience |
| `gfx/` | Procedural textures and cache, wind |
| `camera/` | Follow camera |
| `core/` | Input map setup (autoload), physics layers |
| `save/` | Settings file |

Modules take their collaborators through `setup(...)`; none looks up game nodes by path.

## Using it in a game

The game keeps `addons/engine/` as a git subtree of this repo's `addon` branch:

```bash
# here, after committing engine changes
tools/split.sh
# in the game, first time
git subtree add  --prefix=addons/engine ../engine addon --squash
# in the game, later updates
git subtree pull --prefix=addons/engine ../engine addon --squash
```

The game's `project.godot` needs the four physics layer names from this repo's `project.godot`. For the
engine's default controls add the autoload `InputSetup="*res://addons/engine/core/input_setup.gd"`; a game
with its own controls leaves it out and calls `InputBindings.register({...})` instead.

Fix engine bugs here, not in a game's copy. A change made inside a game's `addons/engine/` can be sent back with
`git subtree push`, but that is easy to get wrong; prefer editing here and pulling.

## Known limits

- A game registers its own cars (`CarSpecs.register`), sounds (`SoundBank.register`, `Sfx.register`,
  `Sfx.register_footing`), textures (`TexCache.register`), controls (`InputBindings.register`) and weapons
  (`WeaponSpecs.register`). A new weapon has no mesh, moves or sounds of its own: it borrows a built-in one's
  (`looks`) and joins one of the six number-key slots (`group`). Pickup kinds (`EstateLayout.PICKUP_KINDS`)
  and procedural clothing (`PersonTex`) are still Hradov '91's fixed set; make them registries when a game
  first needs its own.
- Tests here cover only modules that can be tested without a district. Most world, traffic and police tests use
  Hradov's Družba estate and still run in Hradov '91.

## Test

```bash
tools/test.sh
```

## Motion capture

People walk, jog and run from motion-captured step cycles in `addons/engine/actor/clips/`, played by `GaitClip`
and blended by speed in `BodyMesh`; aiming, punches, leaning and head-look are still layered on in code.
`tools/mocap/cmu_clip.gd` converts a CMU take (ASF + AMC from mocap.cs.cmu.edu, subject 07: walk 07_12; subject 16: jog 16_36,
sprint 16_55 at energy 1.1; subject 35: run 35_22 at energy 1.25) to a clip; its header has the command.

Credit, as CMU asks: the data used in this project was obtained from mocap.cs.cmu.edu. The database was created
with funding from NSF EIA-0196217. It may ship inside a game but not be resold as data.

## First person

`camera.first_person(player)` puts the view at the player's eyes: the body turns with the view, its head
is hidden from the camera, and aim pitch follows the view. `camera.third_person()` returns to the orbit
view, so call it before driving. `toggle_view` (V) is bound, and the game decides what it switches.
Everyone else still sees the whole body. `BodyMesh` reads strafing and backpedalling from how it moves,
so network puppets need only position, yaw and aim pitch. A player's feet stand on uneven ground (`BodyMesh.ground_mask`,
set to `Layers.WORLD` for `Player`; 0 for crowds keeps their feet on the flat floor). Plan: `docs/plans/2026-11-23-first-person.md`.

## Hands

Built-in bodies have finger bones after the 17 core ones (`BodyParts.Finger`): the four fingers curl together
from the knuckles and the middle joint, the thumb on its own. `BodyMesh.set_grip(side, amount)` curls a hand;
a body closes its right hand round what it holds and makes fists to fight. A ready-made person without finger
bones keeps open hands.

## Everyday actions

`BodyMesh` plays everyday actions, each timed like `patch(seconds)`:
- `eat(seconds)`: the right hand brings food to the mouth every `BITE_S`.
- `drink(seconds)`: the same with a cup, raised higher and the head tipped back.
- `work(seconds)`: both hands busy in front between waist and chest, as at a bench.
- `kneel(seconds)`: down on the right knee with the right hand at the ground, for planting and harvesting.

`action()` names the one playing, or returns `&""` when none is. Eating, drinking and work move only the arms and head, so they also play while walking or sitting.

`sit()` sits on a seat about 0.45 m high in front of the feet. `lie()` lies on the back on a bed `LIE_HEIGHT` (0.5 m) high, with the hips over the body's position. Both hold until `stand()`. `resting()` says which one is shown. The game keeps the body still meanwhile and puts the seat or bed in place. A fall ends any of them.

## Melee

A tool (`&"bat"`, `&"crowbar"`) swings in a three-step combo: `strike(weapon, step)` with step 0 the swing from
the right shoulder, 1 the back-swing returning across the body, 2 the overhead chop. `strike_contact_s()` says
when the playing strike lands, for dealing the hit. `hold_heavy()` draws the tool up behind the head until
`release_heavy()` chops it down in both hands. `set_guard(on)` holds it across the chest, `deflect()` parries,
`guard_break()` drops the guard and stumbles back for `GUARD_BREAK_S`, and `stagger()` sways dazed for
`STAGGER_S`; both cut a strike or a held blow short, and `is_staggered()` covers either. The game moves the body
and decides what can be done while staggered.

## Traffic lanes

`LaneGraph.from_layout` cuts each road where another road ends on it or crosses it, so T and + crossings
are both junctions, and links every lane end to the lanes it can turn into. A lane that ends with no road
beyond (at the map edge, say) stops `DEAD_END_ROOM` short and turns round into its own reverse lane. Lanes
sit a quarter of the road's width off its centre; a road's `lane_offset` sets that instead. `TrafficDriver`
drives past a parked car whose side stays `PARKED_CLEARANCE` clear of its own (a lane about 2.1 m in from
the middle of kerbside parking, for 1.8 m wide cars), and turns round at a dead end forward and back.

## Townspeople and traffic on a large map

`Population.spawn(..., pedestrians, traffic_count, density)` keeps a fixed pool round the player. It starts round `layout.spawn`. Every `RECYCLE_EVERY_S` (0.25 s) it moves up to `RECYCLE_WALKERS` far walkers and `RECYCLE_CARS` far cars behind the camera. Call `refill_around(xz)` after a teleport to pull the whole pool there at once.

`density` is optional: a `Callable(xz: Vector2) -> float` from 0 to 1. Only that share of the pool is out round the player, and spots are picked with that weight. The rest are parked: hidden, with physics off (`Population.is_parked`, `Car.parked`). Walkers are placed anywhere along walk edges, and spots past `NEAR_WEIGHT` (30 m) are taken in proportion to 1/distance, so a refill crowds the streets round the player instead of spreading thin over the ring. Walk points and lanes are filed in 256 m cells (`CellIndex`), so recycling never scans the whole map.

Actor LOD keeps a big pool cheap, so physics is spent only near the player.

Walkers:
- Beyond 50 m a walker goes light (`Pedestrian.go_light`). It glides along its walk edge at strolling pace, at the walk graph's height, with no `move_and_slide`, collision probes or waiting for others.
- Beyond 120 m, or out of the camera's view, a light walker is not posed at all. Out of view it isn't drawn either.
- It goes back to full physics within 45 m if it overlaps nobody, and within 30 m regardless.
- It also goes back the moment it is hurt, scared, fighting or knocked down.

Traffic:
- Beyond 80 m a car goes light (`TrafficDriver.go_light`). It is frozen static and moved along its lane by its brain. It keeps junction locks and checks four times a second for anything ahead.
- It goes back within 70 m, keeping its speed.

A moving car from outside the pool (the player's, a police chase) brings walkers within 8 m and traffic within 15 m back to full physics first.

`Population.actor_modes()` counts `{walkers_full, walkers_light, cars_full, cars_light}`.

## Terrain

`EstateLayout.terrain` is a `TerrainShape` or null (flat at y = 0, as before). Build one with a seed, add ridges, pads (exactly flat inside, so towns stay at their pad's height) and cuts (a river bed), then `grade(layout.roads)` once: every road gets its own level with at most 8 % grade, flat across the road and a verge, blending into the land over 12 m, or wider so no cutting or embankment bank is steeper than 1 : 1.5. A country road takes `verge: &"grass"`: no kerbs or pavements, and no walkers along it. A road keeps a pad's height exactly where it crosses it and makes its climb between pads; pads too far apart in height for the grade get a push_error naming the road. `height_at(xz)` reads a 4 m grid baked per 256 m cell.

With terrain, `WorldBuilder` adds `TerrainBuilder` chunks (a 4 m mesh, a 16 m one past 300 m and a height-map collider) instead of the flat lawn, and `WorldStreamer` streams them a few rows per step. Roads, pavements, markings, props, buildings, parked cars, pickups, walkers and traffic all stand at `layout.height_at`; `LaneGraph.height_at` and `WalkGraph.height_at` give the height under a graph point. The tram bed and railway stay flat, so keep them on pads.

## Water

`TerrainShape.add_water(points, width, level)` adds a river or canal before `grade`. It carves a channel 2.5 m below `level` along the polyline, under roads and pads too:
- inside a pad, the land keeps the pad's height to the water's edge, and `WaterBuilder` lines it with a stone wall and a paved quay;
- elsewhere, the banks slope down over 10 m.

A road that crosses water becomes a bridge. It is graded at least 2 m above the surface, and `WaterBuilder` gives it a concrete deck with railings and a collider. `layout.height_at` returns the deck on a bridge, so walkers, traffic and the graphs cross it, while `terrain.height_at` keeps the channel bed. `water_at(xz)` and `water_level_at(xz)` answer whether a point is wet.

The surface is one opaque mesh per water. A `WaterArea` per segment floods any car that enters it (`Car.flood()`): the engine dies and the car is heavily damped, so it settles on the bed. `validate` checks that each water has at least two points and a positive width, and lies on the estate. Countryside trees never grow in water.

## Countryside

Three layout lists dress the land between towns:
- `forests`: `{rect, density, seed}`. Density is trees per 100 m², at most 4. The seed sets the mix of broadleaf trees and spruces.
- `fields`: `{rect, crop}`. The crop is one of `&"wheat"`, `&"ploughed"`, `&"rapeseed"` or `&"meadow"`. Fields colour the terrain, so a layout with fields needs a `TerrainShape`.
- `hedges`: `{points, kind}`. The kind is `&"hedge"` for a clipped hedge, or `&"poplars"` for a roadside or field-edge line of poplars.

`validate` checks that they lie on the estate. Nothing grows on hard ground (roads, paths, lots, areas, footprints) or against a street tree; a hedge opens where it crosses a road.

`Countryside` builds them in 64 m chunks, indexed and streamed with their cell like ground detail. Each chunk holds a MultiMesh per kind:
- textured trees within 150 m;
- a plain low-poly crown from 150 to 600 m;
- nothing beyond 600 m.

Each trunk is a cylinder collider and each hedge piece a box collider, so cars crash into them. A full cell of wood at density 1, with a hedge and a line of poplars, costs 96 surfaces and about 60 k triangles, counting near and far instances.

## Buses and motorbikes

`CarSpecs.BUS` is a built-in city bus and `CarSpecs.BIKE` a motorbike; both stay out of `KINDS`, so neither
parks or joins random traffic unless a game puts them there. `TrafficDriver.attach_bus(car, graph, waypoints,
stops, ...)` drives a round of lanes through the waypoints (`LaneRoute.loop`) for ever, halting for 8 s with
the front door by each stop on its right. A spec with `wheels = 2` is a motorbike (see `CarSpecs.BIKE_KEYS`):
it runs on four physics wheels a narrow track apart, held upright by a roll spring, while its frame, lamps and
rider sit on `Car.lean`, which banks into turns. `CarSeat` rides it like a car; a crash sharper than
`CarSeat.THROW_OFF_DV` throws the rider over the bars.

## Ready-made people

A game can swap the built-in low-poly bodies for realistic people made with MakeHuman: call
`BodyMesh.use_people([...])` with their scenes before anyone is built. `tools/people/make_person.py` makes one
in Blender with the MPFB 2 extension (MakeHuman for Blender) from a small JSON spec (body shape, skin, hair,
clothes) and exports it skinned to the engine's 17 bones, so motion capture and every coded pose drive it
unchanged; its header has the command. It needs MPFB installed in Blender and the MakeHuman asset packs
unpacked into one folder. MakeHuman's base mesh, rig weights and the asset packs used are CC0; MPFB's code is
GPL but is only run as a tool and nothing of it ships.

## Today's buildings

Besides the estate's panel blocks and the old town, `EstateLayout.buildings` takes today's city kinds
(`ModernBuilder.KINDS`), each `{kind, rect, front, seed}` with `front` the street side:
`modern_block` (a perimeter block of `floors` 3 to 8 round a courtyard, with shops all round and a gateway in
the front), `office_tower` (a solid downtown tower of `floors` 9 to 20, shops round its foot, at least
16 m each way), `house` and `semi_house` (suburban two-storey houses, a semi a mirrored pair, behind a 5 m
front garden on a plot fenced all round with a gate at each path; at least 11 × 17 m, a semi 16 × 17 m), `motel`, `car_wash`, `workshop` (a car drives in; `ModernBuilder.set_roller_door` shuts it),
`scrapyard` and `car_dealer` (its lot is the layout's own `parking` and parked cars). `ModernBuilder.check`
says what a spec lacks, and `validate` reports it. Courtyards, yards, sheds and forecourts are walkable, so
props, pickups and places can go inside them; pave a courtyard with an `areas` entry.
Street props for it: `modern_lamp` (lit at night like `lamp`) and `bus_stop` (a glass shelter with its sign);
the estate's `bench` and `bin` fit a modern street too. For docks, `shipping_container` (a 40 ft box in five
colours by seed; an optional `tiers` of 1 to 4 stacks it).

## Football ground

`EstateLayout.buildings` takes `{kind = &"stadium", rect, front, seed}`: a 1980s works ground for about 5,000. `front` is the street side; the gate is in the middle of it. The rect is at least 120 × 90 m, measured along the front and then back from it, and 140 × 100 m fits a full 105 × 68 m pitch.

`StadiumBuilder` builds:
- the grass pitch with its markings and goals, inside a 1 m wall that has a gap opposite the gate;
- a covered, seated main stand on the back long side, in the club colour picked by `seed`;
- open concrete terraces with crush barriers on the other three sides;
- four 30 m floodlight masts, which glow at night;
- a brick outer wall, with ticket huts either side of the gate.

People walk in through the gate, round the walkway behind the pitch wall, up the terraces (a slope collider follows the steps) and onto the pitch. Walkers stay on the street outside: the ground counts as a solid footprint. `StadiumBuilder.plan_of(size)` gives the pitch, the terraces and the stand in the ground's own frame, so a game can place a crowd or a match.

The ground stands on one height, so put it on a pad. It costs 8 surfaces and about 1.6 k triangles. It stays drawn to 600 m, so the masts mark it from across town.
