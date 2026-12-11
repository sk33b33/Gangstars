# Performance: what the game draws

Code: `scripts/core/main.gd` (`apply_settings`: camera far plane), `scripts/core/lod.gd` (small things hidden from afar),
`scripts/world/real/real_world.gd` (`load_chunk` applies it), `scripts/world/real/real_preview.gd` (`--stats`).
Tests: `_test_real_world_streaming` in `tests/run_tests.gd` (`-- --real-only`).

## What was measured (software renderer in the build container: counts are exact, frame times are not)
The game on a desktop keeps a 1.5 km radius of the suburb built, and the player camera used Godot's default far plane of 4 km,
so every built piece in view was drawn. At the start spot one frame cost about 17,000 draw calls and 12.6 million triangles
(the old 30-house district was about 900 draw calls). With the whole suburb built (preview, `--stats`):

| camera far plane | draw calls | triangles |
|---|---|---|
| 4000 m (before) | 77,712 | 51.8 M |
| 1500 m | 22,853 | 17.5 M |
| 800 m | 8,670 | 8.6 M |
| 500 m | 6,214 | 6.7 M |
| 350 m | 4,835 | 5.1 M |

Inside 130 m of the start there are about 1,200 separate meshes and 300 multimeshes. (Correction: an earlier version of this note said a
house is about 45 meshes. It is not: each streamed piece already merges all its houses, roads and walls into ONE mesh per material, about 100 per
piece. The unbatched cost was the parked cars, about 20 draws each, and the prop multimeshes.) Distance culling of small things was missing.

After the change (same whole-suburb build, small-thing culling on): 4000 m = 73,818 draw calls; 1500 m = 21,933; **1000 m (the new default) = 11,229
draw calls and 10.5 M triangles**; 700 m = 7,650 and 7.7 M. So the view distance is the big saving (about 7x fewer draw calls than 4 km); culling
small things on its own saves only about 5 %, because most of the cost is houses and ground, not props.

## What changed
1. **View distance** setting (`video/view_distance`, default 1000 m, 400-1500 m, pause menu > Video) sets the player camera's far plane. It
   stays above the skyline, which is drawn 900 m out; lowering it on a slow PC is the quickest way to more frames.
2. **Streamed pieces get the same small-object ranges as the old district** (`Lod.apply`): things under 0.8 m are hidden beyond 45 m,
   things under 2 m beyond 85 m. Lamps and lit windows are never culled.

3. **Automatic quality** (`scripts/core/quality_governor.gd`, `Main._govern_quality`, setting `video/auto_quality`, on by default): after 8 s of play, if the
   average frame rate over 4 s is under 30 it lowers one step (effects, then shadows, anti-aliasing, view distance 600, render scale 0.75, then
   450 m and 0.6), waits 3 s, and checks again. It saves what it changed, tells the player, never raises anything, and skips steps the player already took.
   Frames over 1 s (loading) are not counted. A first start on an integrated GPU (or software rendering) begins with effects off, no anti-aliasing and 700 m.

4. **Merging parked cars** (`scripts/vehicles/parked_car_batcher.gd`, called from `RealChunkBuilder.build`; ctx `batch_cars` false switches it off).
   Houses, roads and walls were already merged per material per piece; the parked cars were not (about 20 draws each: body surfaces, 4 wheels,
   lamps, trim, glass). Now the opaque parts, wheels and the shared glass of every parked car in a piece are folded into one mesh per
   (80 m cell, material, shadow mode, view range). Cars whose paint differs still need their own paint material, so a piece ends with about
   40 car meshes instead of about 150. Traffic and the player's car are never merged (they animate wheels, steering and lights).
   Measured around the start (13 pieces, headless): **4,807 -> 3,940 draw calls (-18 %)**; the cars went from about 1,800 draws to about 1,000.
   The triangle count is unchanged (a check proves none is drawn twice).

## Still open (not done)
- Prop multimeshes cost 1-6 draws each per kind per piece (about 1,100 around the start); merging kinds that share a material would cut that.
- Each parked car still keeps its shadow blob, windscreen rain, dash glow and number plates as separate objects (they are short range).
- On a desktop the full effects stack (ambient occlusion, bounced light, reflections, volumetric fog, bloom, 2x MSAA, soft shadows to 120 m)
  is on by default, while a phone's first start turns all of it off. "Lighting effects" and "Shadows" in the menu switch them.
- Streaming builds pieces on the main thread within a per-frame budget (40 ms on a desktop), which shows as stutter when moving fast.
