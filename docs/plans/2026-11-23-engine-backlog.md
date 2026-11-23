# Engine backlog for Hradov '91, Come Up and Outhold

2026-11-23. Collected from the first-person plan, the engine README's known limits, Come Up's design
docs and Outhold's v9 plan ("Shared engine" notes). Martin's go-ahead to finish the engine for all three
games came on 2026-11-23. Work goes top to bottom. Each item is done when it has a test, is merged to main,
the addon branch is split, and the game sessions have been told.

Status: [ ] open, [x] done.

## Bodies and view

- [ ] 1. First-person weapon view: the held weapon, drawn close to the camera from the body's right hand,
      so a gun is visible in first person without the arm filling the screen.
- [ ] 2. BodyMesh dodge move (a sideways or backwards roll), for Outhold, usable by any game.
- [ ] 3. BodyMesh patching move (hands to the chest, working), for Outhold's suit patch; it is generic:
      bandaging or healing in the other games.

## Foundation modules that hard-code the city (from Outhold's v9 notes)

- [ ] 4. `InputSetup`: a game can add its own actions and keys and drop the ones it doesn't use, while the
      engine's defaults stay as they are.
- [ ] 5. `Sfx` / `SoundBank` / `SoundGen`: a game registers its own sound recipes and footing surfaces.
- [ ] 6. `Settings`: graphics quality, and error reporting that names the value and file that failed.
- [ ] 7. `FollowCamera`: lock-on to a target (Outhold's combat) and a chase view for fast vehicles.
- [ ] 8. `Layers`: engine layers stay the same, but a game can name its own extra bits without editing
      the engine.
- [ ] 9. `TexGen`: a game can register its own texture recipes in the cache.

## Content that is still Hradov's (README "Known limits")

- [ ] 10. `CarSpecs`, `WeaponSpecs`, `EstateLayout.PICKUP_KINDS`: data the game registers. Hradov registers
       the 1991 set, and Come Up gets a modern set from its own repo.
- [ ] 11. `PersonTex` / `BodyMesh` clothing: outfits as data the game registers (1991 and modern).
