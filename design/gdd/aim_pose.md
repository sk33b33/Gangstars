# Aim stance

Code: `scripts/characters/aim_pose.gd` (the maths, no scene), `aim_pose_modifier.gd` (applies it after the animation),
`remy_model.gd` (owns the modifier, `aim_pitch`, `aim_weight()`), `remy_player_model.gd` (turns the held gun),
`scripts/player/player.gd` (passes the camera pitch). Tests: `_test_aim_pose_units`, `_test_aim_pose` in `tests/run_tests.gd`
(`-- --rails-only` or `-- --remy-only`).

## The problem
The Mixamo `Pistol_Aim` clip stands the gun arm across the chest: the right arm points about 40 degrees to Remy's left of the
way his body faces, and the hand about 37 degrees, while the gun was turned in the hand to point straight ahead. So the arms, hands
and the crosshair pointed three different ways, and the camera's pitch never reached the arms at all.

## What happens now
While aiming (blend `RemyModel.aim_weight()`, 0 to 1):
1. **Twist.** After the animation, `AimPoseModifier` measures the heading of the right arm (shoulder to hand) and twists
   the three spine bones together by that angle (up to 75 degrees) so the arm points the way the model faces. The head gives back
   80 % of the twist so he still looks ahead. Both arms turn with the torso, so the left hand keeps its hold.
2. **Tilt.** The camera's pitch (`aim_pitch`, from `Player`) tilts the spine (60 % of it, up to 40 degrees), and the head gives
   most of that back.
3. **Gun.** `RemyPlayerModel` turns the held weapon so its barrel points along the facing, tilted by the full camera pitch, and turns its
   grip offset with it so the grip stays in the palm. It eases in and out with the same blend.
Not aiming: nothing changes (weight 0), and the gun goes back to its normal place in the hand.

## Tuning
Exported on `AimPoseModifier`: `max_twist_degrees` (75), `max_pitch_degrees` (40), `head_keeps_looking` (0.8), `pitch_follow` (1.0, so the arms rise with the gun).
`RemyPlayerModel.PISTOL_IN_HAND` is where the pistol's centre sits from the palm.

## Known limits
- The pitch comes from the camera, not from the line to the point under the crosshair, so a close target far below eye level
  is aimed a little high. Shots themselves still go from the muzzle to that point.
- The pose is the clip's single held frame, so the stance is the same for every weapon (long guns use the same arm pose).

## Remy's pistol

Remy's pistol is the supplied "Sci-fi pistol" (Eugen Vahrushin, CC BY 4.0), built by `tools/godot/build_remy_pistol.gd` into `assets/models/weapons/remy_pistol.glb`: about 0.03 x 0.13 x 0.22 m, grip at the origin, muzzle along +Z so it points along his arms. `WeaponLibrary.mesh("pistol", "remy")` returns it; NPCs and every other weapon keep the old meshes. Tuning: `GRIP` / `GRIP_AT` in the builder, `PISTOL_IN_HAND` in `RemyPlayerModel` (0.045, -0.02, 0.07: 4.5 cm toward the left hand so it sits between both, up and 7 cm forward of the wrist so the handle lies in the palm and the fingers wrap it; the mesh is built 20% over true size because Remy's hands are big; checked in side, top and front renders). Check: playground `-- --wm=pistol`.
