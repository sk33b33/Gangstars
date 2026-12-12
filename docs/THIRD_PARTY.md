# Third-party material

- **Map data:** (c) OpenStreetMap contributors, Open Database Licence 1.0 (https://www.openstreetmap.org/copyright).
  Used for `data/world/mitchells_plain_real.json` and `mitchells_plain_streets.json`; shown in the city map with this credit.
- **House outlines:** Microsoft GlobalMLBuildingFootprints (Open Database Licence 1.0,
  https://github.com/microsoft/GlobalMLBuildingFootprints), used for the buildings in `data/world/westridge/`.
  OpenStreetMap has no house outlines for Westridge. Credited on screen in the real Westridge view.
- **Map outline:** `data/world/mitchells_plain.knoxmap.json`, drawn by the project owner in KnoxMap.
- **Working rules:** `.claude/rules/` and the design-doc format in `design/gdd/` are adapted from
  Claude Code Game Studios by Donchitos (MIT licence, https://github.com/Donchitos/Claude-Code-Game-Studios).
- **Game-design inspiration:** the survival layer borrows ideas (needs, looting, wounds, skills, top-down view) from
  Project Zomboid. No code or assets from Project Zomboid or the Zomdroid launcher are used.
- **Taxi model:** "Toyota Hiace Passenger Van L2H3 GLX 2020" by Aeroux (https://skfb.ly/pH7KN), Creative Commons Attribution 4.0
  (http://creativecommons.org/licenses/by/4.0/). Source `art/source/hiace_l2h3.glb`, built into `assets/models/vehicles/taxi.glb` by
  `tools/blender/build_taxi.py`. Changes: scaled, the baked-in wheels cut out and replaced by a made wheel, the texture shrunk to 2048 px,
  seats, markers and the taxi markings added. Credited in the game (Menu > Credits).
- **Lying Labrador:** "Golden Labrador (Laying Down)" (https://sketchfab.com/3d-models/golden-labrador-laying-down-93ccea4774854425a55611b72b750ca2) by David Wigforss, **CC BY-NC 4.0 (non-commercial, like the Golf GTI): the game cannot be sold or monetised while it is in.** Used for Labradors lying down (`tools/godot/build_dog_lying.gd`).
- **Dogs:** "dog" (Labrador, https://sketchfab.com/3d-models/dog-e395f26615ca445ab32f01ded17ff3bf) by neighbor and "Walking Rottweiler" (https://sketchfab.com/3d-models/walking-rottweiler-fc66ca9181fa4919bc27f6fd8f8af1ee) by restore50, Creative Commons Attribution 4.0. Sources `art/source/dog_supplied.glb`, `rottweiler_supplied.glb` (static meshes); `tools/godot/dog_textures.gd` then `tools/godot/build_dogs.gd` build `assets/models/animals/dogs/lab.scn` and `rottweiler.scn`.
- **Remy's pistol:** "Sci-fi pistol" (https://skfb.ly/6TVWn) by Eugen Vahrushin, Creative Commons Attribution 4.0 (http://creativecommons.org/licenses/by/4.0/). Source `art/source/sci_fi_pistol.glb`, built by `tools/godot/build_remy_pistol.gd` into `assets/models/weapons/remy_pistol.glb` (rescaled, re-oriented, grip at the origin, textures 1024).
- **Remy's sneakers:** "sneakers" (https://skfb.ly/oqwND) by abazibiz, Creative Commons Attribution 4.0 (http://creativecommons.org/licenses/by/4.0/). Source
  `art/source/sneakers.glb`, built into `assets/models/props/sneakers.glb` by `tools/godot/build_sneakers.gd`. Changes: the pair split into a left and a right
  shoe, each normalised to 1 m long with its sole on the floor, textures shrunk to 1024 px. Credited in the game (Menu > Credits).
- **Remy's car model:** "1976 Volkswagen Golf GTI Mk1" by Ddiaz Design (https://skfb.ly/ptoRT), Creative Commons
  Attribution-NonCommercial-ShareAlike 4.0 (http://creativecommons.org/licenses/by-nc-sa/4.0/). Source `art/source/vw_golf_gti_mk1.glb`, built into
  `assets/models/vehicles/gti.glb` by `tools/godot/build_gti.gd`. Changes: the engine, underside and steering wheel removed, parts regrouped into role
  materials, the four wheels split out and rebuilt as one, markers for the wheels, seats, wipers and steering wheel, scaled to the road. Credited in the
  game (Menu > Credits). **NonCommercial and ShareAlike:** the game must not be sold or monetised while this model is in it, and anything built from the
  model (`gti.glb`) is shared under the same licence. Remove the model (and set `VehicleLibrary.EXTRA_SOURCES`/`EXCLUSIVE` back to a hatchback) before a
  commercial release.
