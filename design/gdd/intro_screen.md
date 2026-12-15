# Opening splash screens

Code: `scripts/ui/intro_plan.gd` (the timing, no scene), `intro_screen.gd` (the screen: pictures, title card, input),
`scripts/core/main.gd` (puts it up first, hands control to the player when it ends). Data: `data/ui/intro.json`.
Pictures: `assets/intro/` (user-supplied). Checks: `_test_intro_units` in `tests/run_tests.gd`.

## 1. Overview

When the game starts, a black screen shows the pictures in `assets/intro/` one after another, each fading in from black and out
to black, while the map and the people load behind it. When the game is ready (and the minimum time has passed) the slide on
screen finishes, the black fades away and the player stands at their gate, free to move. With no pictures a title card
("GANGSTARS / Westridge, Mitchells Plain") is shown instead.

## 2. Player fantasy

A proper start: studio and engine logos, the game's title art, a fade up on Remy in front of his house. Not a half-built street
popping in around a character.

## 3. Detailed rules

- The splash is created at the very start of `Main._ready` (normal runs only; see edge cases), covers everything on layer 128, and
  switches the player's input off. It eats every key, button, touch and mouse event until it is gone.
- Pictures are the png/jpg/jpeg/webp files in `images_dir`, in file-name order (name them `01_...`, `02_...`). An exported game
  lists the `.import` stubs. Each is shown centred at its own aspect ratio on black (a square logo has black side bars).
- Each slide takes `seconds_per_image` in total: it fades in over `fade_seconds`, holds, fades out over `fade_seconds`.
- The slides cycle (wrapping to the first after the last) until the game has loaded AND `min_seconds` have passed; the slide on
  screen then finishes and the reveal starts.
- Reveal: the black fades from solid to nothing over `reveal_seconds`; then the splash frees itself, emits `finished`, and the
  player's input comes back (unless the crew choice of a new game is open behind it: then the player stays still until they pick).
- "Loaded" means `Main._ready` has finished: the navigation bake, the session, the HUD and (for a new game) the crew picker.
- A key, button or tap skips to the reveal, only once the game is loaded. No text is drawn over the pictures while the game loads (the player asked for the corner "Loading" text to go); only the tap prompt appears, on the title picture.

## 4. Formulas

- Image alpha at `t` seconds into a slide: `min(clamp(t / fade), clamp((seconds_per_image - t) / fade))`. Example: `fade = 1`,
  `seconds_per_image = 3`: 0.5 at 0.5 s, 1 at 1.5 s, 0.5 at 2.5 s.
- Black alpha: 1 during the slides; in the reveal `1 - clamp(t / reveal_seconds)`.
- The splash ends at the first slide end where `loaded and elapsed >= min_seconds`. Example: loaded at once, 3 s slides, 7 s
  minimum: ends at 9 s (the slide ending at 6 s is too early).

## 5. Edge cases

- Headless runs (all automated tests), screenshots (`--shot`) and profiles (`--profile`): no splash, unless `--intro` is given.
  `--no-intro` always skips it.
- No pictures in the folder (or none importable): the title card is shown instead; a picture that fails to load is skipped.
- `fade_seconds` larger than half a slide is clamped to half; `min_seconds` 0 means "as soon as loaded, at the end of the slide".
- Game loaded before the first slide ends: the first slide is still shown to its end (and until `min_seconds`).
- The player presses keys while loading: ignored (eaten); the skip works only after loading.
- The splash cannot be paused behind: it keeps running while the game is paused (`PROCESS_MODE_ALWAYS`).

## 6. Dependencies

- Uses: `DataFiles` (the json), `Main` (creates it, calls `mark_loaded`).
- Used by: nothing else. The player (`input_enabled`) and the crew picker (`GameSession.crew_picker`) are touched by `Main` only.

## 7. Tuning knobs

All in `data/ui/intro.json`: `seconds_per_image` (2-6; the whole cycle is slides x this), `fade_seconds` (0.3-1.5, at most half a
slide), `min_seconds` (0-10; how long the splash shows even if the game loads at once), `reveal_seconds` (0.5-2.5), `title` and
`subtitle` (title card only), `images_dir`.

## 8. Acceptance criteria

| Criterion | Check |
|---|---|
| A slide fades in, holds and fades out; the black stays solid behind it | `_test_intro_units` ("a slide fades in...") |
| While loading, the slides cycle and wrap | "while the game is still loading the three slides cycle..." |
| A fast load still gets the minimum time and ends at the end of a slide | "a game that loads at once still gets the minimum..." |
| The black fades away over the reveal, then it is done | "the black fades away over the reveal..." |
| A key cannot skip it while loading but can once loaded | "a key press cannot skip the splash..." |
| It works with no data and no pictures | "with no data and no pictures the plan still works" |
| The picture list takes png/jpg/webp and `.import` stubs, once each, in order | "the picture list takes..." |
| The screen eats input, covers the game, ends with one `finished` after a key press once loaded | "the splash eats every key press..." |


## Tap to enter, silence, smoothness (2026-12-09)
- **Tap to enter.** The pictures cycle while the game loads. Once the streets within 200 m of the player are built (or a minute has passed) and the
  minimum time is up, the last picture (`03_gangstars.png`, the title art) comes up and **holds with "press any key or click to enter" (or "tap to enter" on a touchscreen)
  for as long as it takes**. Only a press once the title is fully shown counts (not during loading, not in its first fade). The tap fades the picture out (0.6 s) and the
  black away (1.2 s) onto Remy. The game never starts by itself.
- **Silence.** The Master bus is muted when the splash goes up and unmuted at the tap (and if the splash is removed for any reason), so no dogs, birds, doors or music before it.
- **Smooth fades.** The 3D scene is not drawn behind the black (`Viewport.disable_3d`) until the reveal, so the fades cost almost nothing however slow the game is, and the world's
  building (`RealWorld.hold_builds`) waits during every fade, so a heavy piece never lands in the middle of one.
- **Pictures.** The Godot picture is a 16:9 1920x1080 version of the original square (`tools/make_intro_landscape.py`: the picture enlarged 1.5x, its edge colours continued outwards).

- **Order (4 pictures):** `00_sk33b33.png` ("A SK33B33 Production"), `01_godot.jpg`, `02_claude.webp`, `03_gangstars.png` (the tap screen, always last).


## Picture size and order (added)
- `data/ui/intro.json` `image_scale` maps a file name (no extension) to its share of the screen, 0.1 to 1.0, centred; default 1. The SK33B33 picture needs no scaling: it is a 1280x720 picture with the logo already small and centred on black (the table is empty).
- The title (last picture) comes up only after every picture before it has been shown once, however fast the game loads. Checked in `_test_intro_units`.
