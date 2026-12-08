# Destructible scenery

Code: `scripts/world/real/real_scenery.gd` (rules and the node), `street_lamp_mesh.gd`, `real_chunk_builder.gd`
(lists the items, draws street lights as a MultiMesh), `real_world.gd` (owns the node, registers map pieces),
`light_pool.gd` (`remove_lamp`), `audio_bank.gd` (the "crash" sound), `game_session.gd` (saves). Data:
`data/world/scenery.json`. Checks: `_test_scenery_units`, `_test_scenery_in_game` in `tests/run_tests.gd`.

## 1. Overview

When the player drives a car into a street tree, a street light, a bollard, a bin, a bench or a shrub, it can
break. Fast enough and it goes down: the item falls over (or tumbles away), the car loses speed and gets a dent,
a crash sounds, and a knocked-down street light goes dark for good. Too slow and the item holds: the car bounces
off, stops and is pushed clear. Broken items stay broken when the map piece is rebuilt and in saved games.
(Before this, cars drove straight through trees and lamp posts as if they were not there.)

## 2. Player fantasy

Ploughing through the verge in a stolen bakkie flattens the shrubs and the bins; a tree stops a slow car dead but
a fast one snaps it; taking out a street light makes the corner dark. Leaving a mess behind that is still there
when you come back.

## 3. Detailed rules

- The car the player drives is checked fully (smash or thud). Street traffic cars are checked too (`check_traffic`): they break the trees, shrubs, bins
  and benches they touch, at any speed (they crawl, so there is no thud) and lose a little speed. They spare lamps, poles and posts
  (`traffic_spares` in `scenery.json`): AI cars clip the kerb now and then and would otherwise put the streets' lights out. Parked cars do not move, so they break nothing.
- Items are MultiMesh instances in each map piece, not physics bodies: no extra collision cost. The check runs in
  the physics step, only while the player drives, against items in the 3 x 3 grid cells (8 m) round the car.
- An item touches the car when its circle (the item's radius at its position) overlaps the car's rectangle
  (2.1 m half length, 0.95 m half width, from `scenery.json`).
- Speed matters (km/h, either direction): below 1.44 km/h (0.4 m/s) nothing happens. At or above the item's
  `smash_kmh` the item **breaks**; below it the item **holds** (a thud).
- **Break**: the instance is hidden at once; a copy of its mesh falls away from the car (trees, poles and posts tip
  over in 0.75 s; bins, benches and chairs tumble 3 m away; shrubs squash flat), a puff of leaves or dust, and the
  debris is removed after 10 s (at most 24 at a time, the oldest goes first). The car's speed is multiplied by the
  item's `slow`, the car gets `dent` damage (the same dents as any collision), and the crash sound plays.
- **Hold**: the car is pushed out of the item along the shortest way, its speed becomes 0, it gets 0.5 damage and a
  quiet crash sounds.
- Items have stable ids (`prop@x,z` to the decimetre). Broken ids are remembered for the session, written to the
  save file (`scenery`), and hide the item whenever its piece is built again.
- Street lights: a knocked-down light's real light and its glow on the ground go out (LightPool).
- Not included: wooden power poles and their wires, fences and walls, and houses (they stay solid or untouched as before).

## 4. Formulas

- Contact: car at `c` facing unit `f`, side `s = perp(f)`; item at `p`, radius `r`. Local `lf = (p-c).f`,
  `ls = (p-c).s`; nearest point on the car `(clamp(lf, -hl, hl), clamp(ls, -hw, hw))`; `dist` = distance from
  `(lf, ls)` to it; contact if `dist < r`; push `= -(direction to the item) * (r - dist)`. If the item's centre is
  inside the car the push is along the nearest side: `side gap + r`.
  Worked example: car at the origin facing +x (hl 2.1, hw 0.95), tree r 0.3 at (2.3, 0): `lf = 2.3`, nearest point
  `(2.1, 0)`, `dist = 0.2 < 0.3`, push `(-0.1, 0)`. A tree at (5, 0) gives no push.
- Speed after a break: `v' = v * slow`, `slow` 0.5 to 0.95 (a tree 0.55, a bin 0.9). A tree (`tree_a`, 30 km/h)
  hit at 43 km/h (12 m/s) leaves the car at 6.6 m/s.

## 5. Edge cases

- A car that is stopped (under 0.4 m/s) touching an item does nothing, so a car parked next to a tree is not stuck.
- A car that starts moving while overlapping an item breaks it (fast) or is pushed clear (slow); it never stays stuck.
- Two items hit in the same step are each handled; items in a cell are visited back to front so removal is safe.
- A prop not in `scenery.json` is not tracked and cannot be hit (its `Hit` is NONE).
- An item over a railway cutting is not built at all (see `rails_bridges.md`).
- Rebuilding a map piece: ids in `destroyed` are hidden at build time and never enter the lookup grid.
- Loading a save before a piece is built: the ids wait in `destroyed` and apply when the piece is built; a saved
  `street_lamp@x,z` id switches its light off at once.
- More than 24 pieces of debris: the oldest is removed early, so a rampage never builds up nodes.

## 6. Dependencies

- Needs: `RealChunkBuilder` (the `scenery` list in its stats, and `Props_*` MultiMeshes), `DrivableCar` (`speed`,
  `global_position`, `global_basis`, `body`), `VehicleLibrary.hit` (dents), `Player` (`is_driving`, `vehicle`),
  `AudioDirector.play_at` and `AudioBank` ("crash"), `LightPool.remove_lamp`, `GameSession` (save and load).
- Used by: `RealWorld` (creates the node, registers and unregisters map pieces), `District` (links the player and
  the light pool), `GameSession` (audio and saves).
- Design docs: `real_world.md` (chunks), `rails_bridges.md` (props over cuttings), `fauna_flora.md` (the trees and
  shrubs are the same props).

## 7. Tuning knobs

`data/world/scenery.json`: per prop `smash_kmh` (4 to 45: lower breaks easier), `slow` (0.4 to 0.95: lower stops the
car more), `dent` (0.2 to 2.0), `radius` (0.1 to 1.0: the contact circle), `kind` (tree, pole, post, small, shrub:
sets the fall animation); `car` half sizes (1.8 to 3.0 long, 0.8 to 1.2 wide); `debris`: `seconds` (3 to 30), `max`
(8 to 48), `fall_seconds` (0.4 to 1.5). Code constants no designer tunes: lookup `CELL` 8 m, `MIN_SPEED` 0.4 m/s.

## 8. Acceptance criteria

| Criterion | Check |
|---|---|
| Every item has the numbers it needs and a mesh | "every knock-down item has a size, a smash speed..." |
| Contact geometry is right | "a tree 0.1 m into the nose is pushed back 0.1 m..." |
| Smash, thud and nothing by speed | "a tree breaks at 30 km/h or more..." |
| Ids are stable | "an item's id is its prop name and its place to the decimetre..." |
| Saved lamp ids switch lights off | "loading a saved list switches the knocked-down lamp's light off..." |
| Map pieces list items and draw lamps as a MultiMesh | "a map piece draws its N street lights as one MultiMesh..." |
| In play: a fast car breaks a tree | "a car at 43 km/h breaks a tree..." |
| In play: a slow car bounces | "a car at 14 km/h bounces off a tree..." |
| In play: a lamp goes dark | "a car at 50 km/h knocks down a street light..." |
| Broken stays broken after a rebuild | "after its map piece is unloaded and built again the broken tree is still gone..." |

## Addendum: power poles and wires, traffic

- Wooden power poles are MultiMesh props (`power_pole`, or `power_pole_poster_<x>` for the ones with a poster stapled on),
  from `power_pole_mesh.gd`. Each span of wire between two poles is an instance of `wire_span` (a unit-long mesh scaled to the
  span) and a sneaker hanging from a wire is `wire_sneaker`. Both are `passive` in `scenery.json`: nothing hits them.
- Smashing a pole hides every wire span that starts or ends within 0.5 m of it (`WIRE_TOUCH`) and the sneaker on those spans,
  so no wire is left in the air. The poles' ids are saved as for any item; a rebuilt piece severs the wires again.
- A pole breaks at 45 km/h or more (the strongest item), slows the car to 0.45 of its speed and dents it by 1.8.
- Checks: "every knock-down item has a size...", "a map piece has N power poles and M wire spans...", "a traffic car that is
  stopped touches nothing...".
