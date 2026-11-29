# Next session: resume prompt

Paste this to start the next engine session.

---

Continue engine work in ~/projects/my/games/engine. Hradov '91, Come Up and Outhold (voidheim) use the engine, and so do their peer sessions "hradov", "come up" and "voidheim".

State on 2026-11-29: main has three commits that are not yet published to the `addon` branch:
- fa4006e: water. `TerrainShape.add_water`, `WaterBuilder`, `WaterArea`, `Car.flood`. The water commit itself is already on the addon branch, at c2b7fc8.
- e47d505: the stadium, building kind `stadium`, built by `StadiumBuilder`.
- cec0989: everyday body actions. `BodyMesh.eat`, `drink`, `work`, `kneel`, `sit`, `lie`, `stand`, `action`, `resting`.

The engine suite passed 413/413 at cec0989.

Steps:
1. Check Hradov against the new addon in scratch copies, old and new side by side:
   - rsync the game's working tree to each copy.
   - In the new copy, replace `addons/engine` with `git archive HEAD addons/engine`, then run `godot --headless --import`.
   - Unit tests passed 134/134 on both addons.
   - The integration suite timed out as a whole (1500 s). Run it one file at a time and skip `test_soak`. The script was `hw_files.sh` in the session scratchpad; write it again if the scratchpad has been cleared.
   - Compare the per-file pass counts between old and new.
2. Publish with `tools/split.sh`.
3. Message the peers:
   - hradov: water is ready (`add_water` can replace the `add_cut` river in `scripts/world/region.gd`). The stadium is ready too: README "Football ground".
   - voidheim: the pilot poses are ready to pull: README "Everyday actions". voidheim asked for them for Outhold v11 P2.
4. Then pick up the next item on the backlog (`docs/plans/2026-11-23-engine-backlog.md`), or whatever the peers ask for.

Rules to keep:
- Commit on main with no attribution lines.
- Kill only your own processes: never `pkill -f` or `pgrep` by pattern, because the peers run the same tests.
- `test_terrain_world`'s 12 ms step check fails under heavy parallel load. Before you blame a change, rerun it alone and compare against the previous commit.
