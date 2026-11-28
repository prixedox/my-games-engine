# Engine backlog for Hradov '91, Come Up and Outhold

2026-11-23. Collected from the first-person plan, the engine README's known limits, Come Up's design
docs and Outhold's v9 plan ("Shared engine" notes). Martin's go-ahead to finish the engine for all three
games came on 2026-11-23. Work goes top to bottom. Each item is done when it has a test, is merged to main,
the addon branch is split, and the game sessions have been told.

Status: [ ] open, [x] done.

## Bodies and view

- [x] 1. First-person weapon view: the held weapon, drawn close to the camera from the body's right hand,
      so a gun is visible in first person without the arm filling the screen.
- [x] 2. BodyMesh dodge move (a sideways or backwards roll), for Outhold, usable by any game.
- [x] 3. BodyMesh patching move (hands to the chest, working), for Outhold's suit patch; it is generic:
      bandaging or healing in the other games.

## Foundation modules that hard-code the city (from Outhold's v9 notes)

- [x] 4. `InputSetup`: a game can add its own actions and keys and drop the ones it doesn't use, while the
      engine's defaults stay as they are.
- [x] 5. `Sfx` / `SoundBank` / `SoundGen`: a game registers its own sound recipes and footing surfaces.
- [x] 6. `Settings`: graphics quality, and error reporting that names the value and file that failed.
- [x] 7. `FollowCamera`: lock-on to a target (Outhold's combat) and a chase view for fast vehicles.
- [x] 8. `Layers`: engine layers stay the same, but a game can name its own extra bits without editing (no code needed: documented in `Layers`)
      the engine.
- [x] 9. `TexGen`: a game can register its own texture recipes in the cache.

## Content that is still Hradov's (README "Known limits")

- [x] 10. `CarSpecs`: a car's whole look (shape, style, engine sound) is in its spec, and `CarSpecs.register`
       adds a game's own cars. The 1991 cars stay built in (`KINDS`), and `kinds()` lists all of them.
       Come Up registers its modern cars from its own repo.
- Not needed yet, per Come Up (2026-11-23): `WeaponSpecs` and `PICKUP_KINDS` registries (Come Up has no
  weapons or pickups at launch) and clothing as data (Come Up's people are MakeHuman scenes via
  `BodyMesh.use_people`). Build them when a game first needs its own.

## Outhold's specs (from the voidheim session, 2026-11-23)

- Dodge: Outhold's is a suit-thruster skid: 4.5 m in 0.4 s, 8 directions (backwards from a stand), guarded for
  the first 0.3 s, works in the air. Pose: a low sidestep or lunge leaning into the travel, not a roll (hard
  suit). API: `dodge(world_dir, seconds)`, timed by the game.
- Patch: 1.5 s at half walking speed. Both hands go to the left forearm (right hand sealing over a patch kit),
  head down. API: `patch(seconds)`.
- Actions: WASD, jump Space, sprint Shift, walk Alt, use LMB, block RMB, dodge C, lock_on Q+MMB, interact E,
  eat F, patch H, inventory Tab, build B, remove X, rotate R, production P, ship_build G, system_map M. Wants
  `InputSetup.register(actions)` so the game owns its list, with nothing city-specific defined unasked.
- Sound: recipes are code (`VoidSynth.make(name)` renders noise and envelope functions; loops listed apart).
  Footing surfaces: dust/regolith, rock, snow/ice, metal, shallow water, as a per-surface step bank with
  pitch jitter.
- Quality low/medium/high: render scale 0.7/0.85/1.0; shadows off/90 m/140 m; grass share 0.45/0.7/1.0 and
  radius 45/60/75 m; tree radius 110/140/170 m; SSAO off/on/on; glow, SSIL, soft shadows and volumetric fog
  only on high. Low must hold frame rate on an Intel UHD 620.
- Lock-on: yaw only, soft (yaw eases toward the target at 8/s), pitch stays free, the mouse's yaw is ignored
  while locked, and the body faces the target and strafes. Picking and breaking the lock stay in the game.
  Ship chase: 16 m arm, pivot one block above the ship, yaw eases to the ship's heading at 4/s, the mouse
  steers the ship, and the arm ignores the ship's body.
- Layers: 1 WORLD (terrain, buildings, rocks, ships, pilot capsule), 2 NODES (ore, also on 1), 4 CREATURES.

## Later requests

- [x] 12. Modern car look, for Come Up (asked 2026-11-23, not urgent), in order of value: (1) body-colour
      bumpers (`bumper = &"body"`); (2) slim, wide headlamps (`head = &"slim"`); (3) a sloped bonnet instead
      of one box step at the nose; (4) a paint palette a game can register in place of the 1991 colours;
      (5) larger wheels with thinner tyres per spec.
- [x] 13. Hands on the first-person weapon (Martin, 2026-11-23): a second copy of the player's body under
      the camera, posed by two-bone IK onto the grip and fore-end, with fists up in a guard. The hands stay
      open, because the skeleton has no finger bones.
- [x] 14. Finger bones so hands grip (Martin, 2026-11-23): 3 a hand after the 17 core bones (fingers, their
      tips, thumb), `BodyMesh.set_grip`, auto grip on held weapons and fists, first-person arms grip the
      weapon. Ready-made people from `tools/people/make_person.py` still export 17 bones and keep open hands.
- Deferred, per Come Up (2026-11-23): finger bones in `tools/people/make_person.py` for MakeHuman people.
  Come Up will ask when something needs it; the first use would be gripping a steering wheel.
- Deferred, per Come Up (2026-11-23), to raise in its perf pass (milestone 4.8) or when needed:
  physics LOD for far pedestrians (move_and_slide and StepUp are what is left, about 35 us each per walker),
  painted kerbside parking bays, and a neutral or per-game set of old-town shop signs in place of the Czech
  TOWN_SIGNS. Street props are done (addon 0017892: `modern_lamp`, `bus_stop`; bins and benches reuse the
  estate's).
- Noted by Outhold (2026-11-24), not asked for: FollowCamera had no snap on a teleport (done in addon
  3312efe; Outhold dropped its own), and shake() adds trauma where Outhold used the larger
  of the two, so a blast plus its impact now stack to the 1.0 cap.
- [x] 15. Traffic on Come Up's grid (asked 2026-11-28, for milestone 4.9): LaneGraph cuts roads where they
      cross, a dead-end lane turns back into its own reverse lane, and `lane_offset` per road. TrafficDriver
      drives past parked cars beside its lane, turns round at a dead end forward and back, asks for a junction
      within its braking distance, gives up an overtake when a car comes the other way, and the one of two cars
      stuck nose to nose that strayed from its lane backs off. A 3-minute soak of 14 cars on Come Up's district
      with every kerb slot filled ends with no car still for over 7 s; a car turning right into a 9 m street
      can still swing wide enough to bump the car waiting at the stop line.
- Tried and dropped (2026-11-24): stepping calm far pedestrians at 30 Hz. All 32 at 30 Hz took Come Up's
  crowd from 5.4 to 4.5 ms a frame, so the far ones alone would save about 0.5 ms; reverted. What is left
  is mostly the physics server's own step for 32 character bodies, not our queries.
