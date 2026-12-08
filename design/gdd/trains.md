# Trains

Code: `scripts/world/real/train_plan.gd` (the rules, no scene), `real_trains.gd` (the node: carriages, movement, horn, chime,
rumble), `real_bridges.gd` (`parse` reads the lines and stations), `real_district_data.gd`, `district.gd` (creates the node),
`game_session.gd` (gives it the sound), `audio_bank.gd` / `audio_director.gd` (sounds, captions). Data:
`data/world/trains.json` (tuning), `data/world/westridge/rails.json` (`lines`, `stations`, from `tools/osm/rails.py`).
Checks: `_test_trains_units` in `tests/run_tests.gd`.

## 1. Overview

Trains run on the real railway of Mitchells Plain: now and then a train of 4 to 7 silver carriages comes down the nearest track
towards the player, dips through the cuttings under the road bridges, slows through the stations, blows its horn as it nears
the player and sounds the station chime as it passes a platform. A wheel rumble (with a clack at every rail joint) follows it.

## 2. Player fantasy

Standing on a footbridge or beside the line, you hear the horn, then the rumble, and a train goes by below you at the
bridge. The railway is a working part of the suburb, not painted track.

## 3. Detailed rules

- Only trains near the player exist. A train is built when it starts and freed when it has run off the end of its track or is
  more than `keep_range` from the player. At most `max_trains` run at once; the first starts `first_after` s into the game and
  then one every `gap_seconds` (random).
- A new train starts on the nearest track that passes within `max_line_distance` of the player (none if no track is near), and
  not on a track that already has a train. It starts `spawn_range` metres (random) from the player's nearest point on the track
  and runs towards it, in the direction that has room (the other way if the track ends first).
- Each carriage is placed along the track behind the lead, one carriage length plus `car_gap` apart, and turns to follow the
  track's bends.
- The track dips: a carriage under a road bridge sits as deep as the cutting (5.2 m in the middle, rising on the 1:11 ramps).
- Speed: a train accelerates (1.2 m/s^2) to its cruise speed (random in `speed`); within `station_range` of a platform that
  is within `station_off_line` of its track it slows (2.5 m/s^2) to `station_slow_speed`.
- Sounds: the horn once when the lead comes within `horn_range` of the player; the station chime once per station when the lead
  is within 0.6 x `station_range` of it; a looping rumble on the train that is heard within `rumble_range`. Horn and chime have
  captions for deaf players.
- Trains do not collide with the player, cars or people (the lines are mostly cuttings or fenced and out of the way). `RealTrains.enabled`
  switches them off (tests, the preview).

## 4. Formulas

- Position of a carriage k: distance along the track `d_k = s - dir * (k * (car_length + car_gap) + car_length / 2)`, `s` is
  the lead's distance. Example: `s = 500`, `dir = +1`, `k = 2`, `car_length = 19.5`, `car_gap = 0.9`: `d = 500 - (40.8 + 9.75) = 449.45`.
- Speed: `v' = move_toward(v, target, a * dt)`, `a` = 1.2 speeding up, 2.5 slowing; `target` = cruise (14-20 m/s, 50-72 km/h)
  or `station_slow_speed` (6 m/s).
- Depth of a carriage in a cutting: `depth(p) = tuning.depth` while the point's distance along the cutting is within the flat
  part, else `max(0, depth - (t - flat) / ramp)`: 5.2 m flat, 3.2 m at 22 m onto the ramp, 0 outside.
- Start: `s0 = nearest(player) - dir * back`, `back` in `spawn_range` (250-450 m).

## 5. Edge cases

- No track within `max_line_distance` of the player: no train starts (`spawn_now` returns false), the timer restarts.
- The player is within `spawn_range` of a track end in both directions: the start is clamped to the track's end, so the train
  may start closer than 250 m.
- `max_trains` already running: nothing starts; the timer restarts.
- A train that has run past the end of its track (the last carriage is off it) is freed; one that is far from the player is
  freed at once, wherever it is.
- A station not within `station_off_line` of the train's own track (a platform on the other line) neither slows nor chimes it.
- No audio (tests, headless): the horn, chime and rumble are skipped; the signals `horn_blown` and `chime_rang` still fire.

## 6. Dependencies

- Uses: `RealBridges` (cutting depth, the parse of `lines` and `stations`), `RealDistrictData.rails`, `AudioBank`,
  `AudioDirector` (`play_at`, captions), `PixelMaterials`.
- Used by: `District` (creates `real_trains`), `GameSession` (gives it `audio`), `RealPreview` (`--train`).

## 7. Tuning knobs

All in `data/world/trains.json`: `speed` (14-20 m/s; above 30 looks too fast for the short lines), `cars` (4-7), `car_length`
(19.5), `car_gap`, `gap_seconds` (40-100; shorter means more traffic on the lines), `first_after`, `spawn_range`
(250-450; keep it inside the loaded part of the map, about 450), `keep_range` (600), `max_line_distance` (380), `max_trains`
(2; each carriage is 7 boxes), `horn_range`, `station_slow_speed`, `station_range`, `station_off_line`, `rumble_range`.

## 8. Acceptance criteria

| Criterion | Check |
|---|---|
| A track knows where a distance along it is and which way it runs, how far along a point is, and clamps past its end | `_test_trains_units` ("a track knows where 125 m along it is...") |
| The map has whole tracks (5) and stations (8) | "the map has whole tracks for trains" |
| A train is 5.2 m down in a cutting, level outside, and 3.2 m at the ramp's middle | "a train is 5.2 m down..." |
| A train starts 250-450 m from a player by the track; none when no track is near | "a new train starts..." |
| A train slows to 6 m/s through a station and runs at its own speed elsewhere | "a train slows to 6 m/s..." |
| A train of 4-7 carriages stays on its track and blows its horn as it nears the player | "a train of N carriages stays on its track..." |
| The carriages follow each other along the track | "the carriages follow each other..." |
| A train far from the player is taken off; clearing removes every train | "a train far from the player...", "clearing removes every train" |
| The horn, chime and rumble (a loop) are sounds with captions | "the train horn, the station chime..." |
