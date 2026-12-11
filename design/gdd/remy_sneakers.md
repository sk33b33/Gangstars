# Remy's sneakers

## Overview
Remy wears a pair of black high-top sneakers (the supplied "sneakers" model, CC BY, abazibiz). Code: `scripts/characters/remy_sneakers.gd` (`RemySneakers`),
called from `RemyPlayerModel._ready`. Model: `assets/models/props/sneakers.glb`, built by `tools/godot/build_sneakers.gd` from `art/source/sneakers.glb`.
His Mixamo shoes are hidden (`RemyModel.hidden_slots`), so an outfit change can't bring them back.

## Player Fantasy
Remy looks like a person with his own shoes, not the stock avatar's.

## Detailed Rules
- Each shoe is a child of a `BoneAttachment3D` on the foot bone (`mixamorig_LeftFoot` / `RightFoot`), so it follows every animation, the sitting pose and the fall.
- The shoe file holds `sneaker_L` and `sneaker_R`, each 1 m long, toes along +Z, sole at y = 0, centred on x and z. The game scales a shoe to the foot.
- Only the player's model (`RemyPlayerModel`) wears them; NPCs keep their Mixamo shoes.

## Formulas
- `length = |ankle to toe tip, flat| + HEEL_BEHIND (0.065 m) + TOE_ROOM (0.02 m)`. Remy: 0.2165 + 0.085 = 0.30 m.
- `centre = ankle + forward * (length / 2 - HEEL_BEHIND)`, `centre.y = floor` (the sole on the floor in the rest pose).
- shoe transform on the bone = `bone_rest^-1 * Transform(Basis(up x forward, up, forward) * length, centre)`.
- Worked example: ankle (1, 0.12, 2), toe tip 1.2 m along -Z: length 1.285, heel end 0.065 behind the ankle.

## Edge Cases
- File or bones missing: `wear` returns `[]` and Remy keeps his Mixamo shoes.
- The toe bone points up in this skeleton, so the foot direction comes from the flat ankle-to-toe-tip line, not from a bone axis.

## Dependencies
Depends on `RemyModel` (skeleton, `hidden_slots`, `set_part_visible`). `RemyPlayerModel` depends on it. Credits: `scripts/core/credits.gd`, `docs/THIRD_PARTY.md`.

## Tuning Knobs
`HEEL_BEHIND` (0.04 to 0.09 m: how far the heel sits behind the ankle), `TOE_ROOM` (0 to 0.04 m: room beyond the toe). Both in `remy_sneakers.gd`.

## Acceptance Criteria
`_test_remy_sneakers_units` (the fit, the bone transform, the shoe file) and `_test_remy_player` (two shoes worn, old shoes stay hidden, shoes follow the feet while running).
