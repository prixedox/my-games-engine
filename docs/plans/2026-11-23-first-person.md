# First person, third person kept for co-op

2026-11-23. Users: Hradov '91, Come Up, Outhold (`voidheim/godot`).

The local player sees the world from their own eyes. Everyone else, including co-op partners, still sees a
full mocap body, so every third-person system stays: `BodyMesh`, gait clips, aim and strike poses, puppets.
First person is a view of the same `Player`, not a second controller.

## Decisions

- One camera class. `FollowCamera` gets `first_person()` / `third_person()`; games keep their `FollowCamera`
  type (Hradov's minimap and pause menu take one). First person: arm length 0, eye on the head bone, wider
  pitch range, no speed FOV. Driving stays third person; the game calls `third_person()` on entering a car.
- In first person the body always faces the camera yaw (as aiming does now) and you move relative to it:
  strafing and backpedalling are normal moves, not turns.
- Your own body stays visible (legs and arms when you look down), with the head and hair collapsed so they
  do not fill the view. Shortcut: the head's shadow goes with it.
- Co-op partners see that body strafing and backpedalling, so `BodyMesh` needs directional legs: lower body
  turns toward the move direction up to about 60°, past 110° the gait clip plays backwards.
- Aim and shots come from the camera centre in first person, not the third-person muzzle offset.

## Steps

Status: 1–4 done on 2026-11-23. Step 5 is each game's work.

1. Camera: `first_person()` / `third_person()` on `FollowCamera`, eye anchored on the body's head. Test.
2. Player: `first_person` mode, where the body faces the camera yaw and the head is hidden from its own view. Test.
3. BodyMesh directional legs: the move direction comes from the body's own measured velocity (no `move_angle`
   to send), with hip twist and reverse gait. Test.
4. Aim from the view: `Arsenal` already shoots at the screen centre; in first person it feeds the aim pitch
   every frame, not only while aiming.
5. Hand off to games: subtree pull; Come Up sends aim pitch to puppets; `toggle_view` (V) is bound in
   `InputSetup`, and each game wires it and calls `third_person()` when driving.

## Later, not now

- A weapon viewmodel (gun drawn close to the camera instead of the body's arm).
- A head-shaped shadow while the head is hidden.
