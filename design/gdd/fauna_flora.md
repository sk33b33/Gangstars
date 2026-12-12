# Fauna and flora of Mitchells Plain

Status: done (2026-12-08); phone behaviour to check on a device. Code: `scripts/world/real/fauna_plan.gd`, `fauna_animal.gd`, `real_fauna.gd` (animals);
`real_park_decor.gd`, `real_street_decor.gd`, `real_home_decor.gd` (plants). Data: `data/world/fauna.json`.
Models: `tools/blender/build_fauna.py` (animals), `tools/blender/build_props.py` (plants). Ground kinds and open ground: `tools/osm/build_westridge.py`, `tools/osm/open_ground.py`.

## 1. Overview

The map is full of buildings and people, but the ground between them was bare. This adds **life that belongs to the place**: the
plants of the Cape Flats (dune fynbos, rooikrans, milkwood, reeds in the vleis, bougainvillea and aloes in yards) and the animals
you actually see in Mitchells Plain (pigeons, sparrows, gulls, Egyptian geese, hadedas, backyard hens and roosters, cats, and the
horses that graze on the open veld). It covers the whole map, not just the starter suburb.

## 2. Player Fantasy

You walk across a park and a flock of pigeons lifts off. Geese stand at the edge of the vlei. A cat watches from a wall. In the
morning a rooster sounds from a yard. Walk from Westridge to Tafelsig and the ground changes from lawn and shade trees to
reeds, scrub and horses on grass.

## 3. Detailed Rules

### Flora
- **New ground kinds** (from OpenStreetMap tags in the build tool): `wet` (wetland, marsh, reedbed), `veld` (grassland, meadow,
  farmland, brownfield), `wood` (forest, wood). They are added at the end of the `AREA` table, so no existing id changes. Inside the
  outline the map has only eight `veld` patches (the wetlands and woods lie outside it), so most wild ground comes from the next rule.
- **Open ground** (`tools/osm/open_ground.py`): land inside the outline that is at least 6 m from every building, off every street and
  pavement (plus 2.5 m) and not a park, school, pitch, car park, shop ground or the like is found on a 4 m grid and stored per piece as
  rectangles `wild: [[x0, z0, x1, z1], ...]` (each at least 8 m across; 5.2 km2 over the map). The game plants it in 60 m patches of one
  mood each: *scrub* (dry and pale grass, fynbos, vygie, agave, prickly pear), *thicket* (rooikrans, wild olive, fynbos, the odd gum)
  or *meadow* (green grass, flowers, wild olive, reeds), with grass tufts between. Open ground is also habitat `veld` for animals.
- **Plants by ground:** wet: reeds, wild olive, grass; veld: dry and pale grass, vygies, prickly pear, fynbos, now and then a rooikrans;
  dunes: rooikrans, fynbos, dune grass, vygies, agave; wood: gum trees, rooikrans, wild olive; parks: more tree species, strelitzia,
  bougainvillea; verges: milkwood, wild olive, palm, gum, bougainvillea against walls; yards: aloe, bougainvillea, strelitzia, lemon.
- Placement stays off roads, pavements and buildings (existing `_clear` rules); heavier on the dunes and the vleis, lighter in town.
- New props are Blender-built (`build_props.py`): rooikrans, gum_tree, reeds, strelitzia, prickly_pear, dune_grass, vygie, bougainvillea,
  fynbos, wild_olive.

### Fauna
- **Plan:** each map piece gets a deterministic plan (`FaunaPlan.plan`): animals per 1000 m2 of each ground kind
  (`data/world/fauna.json` `habitats`), plus cats, hens, roosters and pigeons round houses with a street address. A spot is never inside a building or on a road.
- **Spawn:** only animals within 90 m of the player exist as nodes (cap 48 on desktop, 14 on the phone, half density on the phone);
  they are removed beyond 125 m and come back at their home spot.
- **Behaviour** (`FaunaAnimal`): idle, peck, wander a few metres on walks that stay clear; when the player comes within the species'
  flee distance, birds that fly take off in an arc and land on clear ground away from the player, walkers (hens, cats, horses) run.
  After a scare they ignore the player for 2.5 s. Roosting birds (pigeon, sparrow, gull, goose, hadeda) are gone at night; cats roam; hens and horses stay.
- **Cost:** no physics, no collision. Animals farther than 35 m update every third frame. Hidden animals do nothing.

## 4. Formulas

- **Animals in an area** `n = min(cap, floor(x) + (1 if r < x - floor(x) else 0))`, where `x = area / 1000 * per_1000 * density`.
  `area` m2 of the ground polygon; `per_1000` from `habitats` (0.03 to 1.6); `density` 1.0 desktop, 0.5 phone; `cap` = `max_per_area` (7);
  `r` a seeded random 0..1. Example: a 2500 m2 park, pigeons at 0.9: x = 2.25, so 2 pigeons, plus a third when r < 0.25.
- **Flee target:** a point `p = at + d * L`, where `d` is the direction away from the threat turned by up to +-(0.5 + 0.12 * try) rad
  (try 0..7) and `L` is 9 to 16 m for flyers or 5 to 9 m for runners. It is accepted when `p` is clear, a runner's straight walk is clear,
  and `p` is farther from the threat than the animal is. Example: a pigeon at (0,0) with the player at (-2,0) lands about 12 m to the east.
- **Flight:** the animal moves from its start to the landing point at 5.5 m/s along the ground and is `5.5 * sin(pi * t)` m up, where `t` runs
  0 to 1 over the flight (range 0 to 5.5 m).
- **Plants on open ground:** at most `WILD_MAX` shrubs (300; phone 90) and `WILD_FILL_MAX` tufts (420; phone 140) per piece: spacing is
  `max(5, sqrt(area * 0.55 / cap))` for shrubs and `max(2.4, sqrt(area * 0.8 / fill_cap))` for tufts, where `area` is the piece's open ground in m2.
  Example: 6000 m2 of open ground on a desktop gives shrub spacing max(5, sqrt(6000 * 0.55 / 300) = 3.3) = 5 m (about 132 shrubs) and tuft spacing
  max(2.4, sqrt(6000 * 0.8 / 420) = 3.4) = 3.4 m (about 420 tufts).

## 5. Edge Cases

- No clear flee spot: the animal stays where it is and ignores the player for 2.5 s (`SETTLE_TIME`), so it never flickers between states.
- No clear wander spot after 6 tries: the animal idles for 2 to 5 s and tries again.
- A piece unloading frees its animals at once; reloading it rebuilds the same plan with the same ids, and its animals reappear at their home spots.
- A piece whose neighbours are not on the map (the map edge): the ground only knows the buildings and streets that exist; animals can stand near the edge.
- Night (`night_amount()` above 0.55): roosting species are hidden and do nothing; at dawn they come back where they were.
- The model file missing or a part missing: the animal exists without that part and nothing crashes.
- More animals planned than the cap: the nearest to the scan order spawn first; the rest wait until some leave. The cap is never exceeded.
- Animals do not react to cars, dogs or other residents, only to the player.

## 6. Dependencies

Uses: `RealWorld` (`chunk_loaded`, `chunk_unloaded`, `loaded`, `data`), `RealDistrictData` (`load_chunk`, `outlines`, `road_strips`),
`DayNight.night_amount()`, `District.is_phone()`, the map data (`areas`, `buildings`, `roads`, `wild`), `PropLibrary`, `ContactShadows.RADIUS`.
Used by: `District` creates `RealFauna` and gives it the player; the chunk builder calls `RealParkDecor.draw_wild`;
street, park and home decor choose the new plants. `design/gdd/real_world.md` (the map data), the soak and phone checks (frame budget and memory).

## 7. Tuning Knobs

All in `data/world/fauna.json` unless noted.
| Knob | Safe range | Affects |
|---|---|---|
| `spawn_radius` | 50 to 120 m | how far the player sees animals; also cost. Keep below `despawn_radius` by at least 20 m |
| `despawn_radius` | spawn + 20 to 200 m | when animals leave |
| `active_cap` desktop / phone | 20 to 80 / 6 to 20 | draw calls (each animal is 7 to 11 mesh parts) |
| `density` desktop / phone | 0.3 to 2.0 / 0.2 to 1.0 | how many animals are planned |
| `max_per_area` | 3 to 10 | clumping in one park |
| `home_chance` | 0.0 to 0.2 each | cats, hens, roosters, pigeons round houses |
| species `flee` | 2 to 10 m | how close you can get |
| species `walk`, `run` | 0.4 to 1.5 / 2 to 6 m/s | pace |
| species `range` | 3 to 15 m | how far from home an animal wanders |
| `habitats` per_1000 | 0.01 to 2.0 | animals per 1000 m2 |
| `WILD_MAX`, `WILD_FILL_MAX` (and phone) in `real_park_decor.gd` | 100 to 500 / 200 to 700 | plants per piece; triangles |
| `FaunaAnimal.FLIGHT_HEIGHT`, `FLIGHT_SPEED` | 3 to 8 m, 3 to 8 m/s | flight arc |

## 8. Acceptance Criteria

Each maps to a check in `tests/run_tests.gd` (`_test_fauna_flora_units`, `_test_fauna_in_game`).
- Every habitat lists known species; every species has its flee distance, speeds, range, colours and night habit.
- The model has every species with the parts the game turns. The ten new plants exist as props and get contact shadows (not the grasses).
- Street trees come in more species by position (stable), gums only on bigger roads.
- Open ground is at least 1 km2, every rectangle at least 8 m across and none on a building; `veld` areas exist.
- A plan is the same every time, thinner at half density; no animal inside a building or on a road; ids are unique.
- A scared animal picks a clear spot farther from the threat and finds none when walled in; a pigeon flies in an arc, lands clear and never jumps; a hen runs.
- An animal left alone stays near its home on clear ground; roosting birds hide at night, cats do not.
- In the game: animals are planned; those near the player come to life up to the cap, on clear ground, never jumping; one flees when approached; those left far behind are removed.
- The soak frame time and the phone memory checks stay within their budgets with animals active.

## Dog models

The game's dogs are the supplied Labrador and Rottweiler (CC BY 4.0, credited in Credits). Both source files are static meshes with no skeleton and no animation, so `tools/godot/build_dogs.gd` rigs them:
it merges and decimates each mesh (about 5,700 triangles, down from 53,000 and 166,000), lays a 15-bone quadruped skeleton over it, skins the vertices to the nearest bone segments, and writes the idle, walk, trot, lie and bark animations.
The Rottweiler was caught mid-stride, so its legs are straightened into a standing pose before rigging. Run `tools/godot/dog_textures.gd`, then `godot --headless --import`, then `build_dogs.gd`.

- **Breeds:** yard dogs are about 70% Rottweilers, street dogs about 30% (decided from the dog's id, so it is stable). Each breed keeps its own textured coat; the old per-dog coat colours are unused.
- **Gaits:** the walk cycle is timed for 1.0 m/s and the trot for 2.4 m/s (`WALK_SPEED`, `TROT_SPEED` in the builder, `WALK_REF`, `TROT_REF` in `DogModel`), so the legs match the ground speed and playback is only scaled for small differences.
- **Tuning:** joint positions and swing angles are tables in `build_dogs.gd`. Checks: `_test_dog_models_units` (skeleton, triangle budget, size, animations, legs move at 1 m/s and are still at rest).
- **Lying Labrador:** a Labrador that has settled into lying (`lie_amount()` >= 0.9) swaps to the supplied "Golden Labrador (Laying Down)" model (CC BY-NC 4.0, `tools/godot/build_dog_lying.gd`, 1,198 triangles, scaled 1.4x), and swaps back to the rig the moment it gets up. Rottweilers keep the procedural lie pose. Checks: `_test_dog_models_units`.
- **Limits:** the skinning is automatic (by distance), so deep poses (lying down, the hind legs tucked) are approximate, and the animations are made in code, not captured.
