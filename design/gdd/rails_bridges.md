# Railways, road bridges and footbridges

Code: `scripts/world/real/real_rails.gd`, `real_ground.gd`, `real_bridges.gd`, `real_district_data.gd`
(loading, per-chunk pieces, nav obstacles), `real_chunk_builder.gd` (draws track and platforms), `real_world.gd`
(builds the ground and the bridges). Data: `data/world/westridge/rails.json`, made by `tools/osm/rails.py` from the
OpenStreetMap tiles. Checks: `_test_rails_units` in `tests/run_tests.gd`.

## 1. Overview

Mitchells Plain has train lines with road bridges over them and footbridges at the stations. The map now has the
real lines (from OpenStreetMap), station platforms, the 7 road bridges over the tracks inside the map
(Wespoort Drive, Morgenster Road, Highlands Drive, Spine Road, Swartklip Road and the Cape Flats Freeway twice) and
5 footbridges. All streets stay flat at ground height; a road bridge is built by putting the rails in a cutting
that dips under the road, so traffic, people, markings, lamps and navigation all keep working unchanged.
Footbridges are the other way round: a raised walkway with stairs the player climbs.

## 2. Player fantasy

You drive over the real bridge on Wespoort Drive and look down at the tracks where they should be. At a station you
see the platform, the rails, and climb the footbridge over them. Nobody walks into the cutting; cars never fall
into it.

## 3. Detailed rules

- **Track on the ground**: ballast bed, sleepers every 0.7 m, two rails 1.435 m apart, drawn per chunk below every
  street surface, so a rail crossing a street shows the street. Platforms are low slabs with a yellow edge line.
- **Road bridge** = deck + cutting + hole:
  - *Deck*: concrete slab under the road, 0.9 m thick, top 2 cm under the ground; solid for people and cars.
    Parapets (1.15 m, solid) run along both edges of the deck where it crosses the cutting.
  - *Cutting*: a rectangle round the rails (4.5 m beyond the outer rail each side). The floor is flat at 5.2 m depth
    under the deck and rises 1 m per 11 m to ground level at each end. Walls are concrete. The track lies on the floor.
  - *Hole*: the ground has no surface or collision over the cutting (RealGround).
  - *Fence*: a 1.8 m palisade 0.6 m outside the cutting all the way round, except where the deck crosses. Solid.
  - *People*: the cutting minus the deck is a nav obstacle, so no walker or resident path enters it.
- **Nothing in the air**: street props and lamps over a cutting but not on a deck are not built (`RealBridges.hanging`).
- **Footbridge**: a deck 5 m up (less if the way is short), a stair at each end 1.85 m of run per metre of rise (about
  28 degrees). Stairs are drawn as steps and are solid wedges the player walks up (the wedge's slope is what the
  player's feet follow). Both sides have a 1.3 m rail (solid). Walkers on the nav mesh stay at street level and go
  round the stairs (nav obstacles); the player can use the bridge.
- A rail crossing a street without a bridge is a level crossing: the street is drawn over it.

## 4. Formulas

- `depth(p) = D` if `t <= flat`, else `max(0, D - (t - flat) / R)`, where `t` = distance of `p` along the cutting's
  axis from its centre (m), `flat` = half length of the flat floor (deck footprint + 2 m), `D` = 5.2 m, `R` = 11
  (m of ramp per m of depth). Range 0 to D. Example: the end of the ramp is at `t = flat + 5.2 * 11 = flat + 57.2`,
  depth 0.
- Footbridge height `h(t) = min(H, H * (hl - t) / run)`, `t` = distance from the bridge centre, `hl` = half length,
  `run = min(H * 1.85, hl - 1)`, `H` = 5.0 (m); when `run` is limited, `H` becomes `run / 1.85`. Example: `hl = 25`:
  `run = 9.25`, flat part 15.75 m each side of the centre... at `t = 20`: `h = 5 * 5 / 9.25 = 2.7 m`.
- Ground hole: each 200 m square with a hole = the square minus the hole rectangle (4 convex pieces).
  Example: a 200 x 200 square minus 30 x 10 leaves 40000 - 300 = 39700 m2.
- Nav obstacle area = cutting area - area of (cutting intersected with the deck).

## 5. Edge cases

- A map without `rails.json` loads with no track, bridges or holes (the old map still works).
- A footbridge shorter than 2 x 9.25 m + 2 m gets a lower deck (rise = run / 1.85), never steeper stairs.
- A track meets the cutting at ground level at its ramp ends, so the two tracks join without a step.
- A street that is not part of a bridge but crosses a cutting's ramp stays drawn at ground height over the hole
  (tools/osm/rails.py prints these; today only footpaths, none of them roads).
- The scrub, animals and street trees keep off the railway: `tools/osm/open_ground.py` leaves 7 m round track, 3 m
  round platforms and 4 m round cuttings clear of `wild` ground, and the chunk builder drops props over a cutting.
- A footbridge is sized from the rails it spans (3 m clear beyond the outer rails, then a stair each end) and slid up to 30 m along the line to a place where neither stair lands on a building or a main road; if there is none it is not built (the Mandalay one and three at the Mitchells Plain station were dropped this way).
- Bridges and footbridges outside the map's regions (Mew Way, Stock Road, New Eisleben Road) are not built.
- Both bridges and holes are built once, with the ground, so they never pop in or out when chunks stream.

## 6. Dependencies

- Needs: `RealWorld` (calls `RealGround.build` and `RealBridges.build`), `RealDistrictData` (loads `rails.json`,
  hands out pieces, holes and obstacles), `RealChunkBuilder` (draws track and platforms, skips hanging props and
  lamps), `RealNav` (consumes the obstacles via `RealDistrictData.obstacles`), `tools/osm/open_ground.py`.
- Used by: nothing else calls these classes. `RealChunkBuilder.lamp_points` asks `RealBridges.hanging`, so the street
  light pool also skips those lamps.
- Design docs: `real_world.md` (data, chunks, nav), `fauna_flora.md` (scrub and animals stay off the railway).

## 7. Tuning knobs

All in `rails.json` `tuning` (written by `tools/osm/rails.py`): `depth` (5.0 to 6.0 m: more is deeper, longer
ramps), `ramp` (8 to 14: lower is steeper), `foot_height` (4.2 to 6 m), `way_up`. Rebuild with
`python3 tools/osm/rails.py <osm_dir>` then `python3 tools/osm/open_ground.py`. Constants no designer tunes sit at
the top of `real_bridges.gd` (parapet and fence height, stair slope).

## 8. Acceptance criteria

| Criterion | Check (`_test_rails_units`) |
|---|---|
| The railway is in the data | "the map has its railway from OpenStreetMap" |
| Ground has a hole of the right size | "ground square minus a 30 x 10 m hole keeps 39700 m2" |
| The built ground has no box over the hole | "the built ground has no box over the hole" |
| Decks cross the whole cutting | "every bridge deck reaches across the deep part of its cutting" |
| Nothing hangs over a cutting | "a bridge deck is not 'in the air'..." and "no street light stands in the air" |
| Walkers keep out of cuttings, deck is open | "walkers may not enter a cutting except on its deck" |
| Rails are 5.2 m down and come up | "the rails are 5.2 m down under the deck..." |
| No ground track inside a cutting | "ground track is never drawn inside a cutting" |
| Footbridges are climbable | "each footbridge climbs at a walkable slope" |
| Everything is built | "the bridges are built" |
| The navigation bake agrees | "the baked navigation has nothing in the ... cutting" |
| The player can drive over, walk over and climb | in-game checks "a car crosses...", "the player climbs..." (`_test_rails_in_game`) |
