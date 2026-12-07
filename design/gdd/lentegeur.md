# Lentegeur

Status: data and district built (2026-12); needs playing on a phone. Code: the same as Westridge (`scripts/world/real/`, `District`). Data: `data/world/westridge/` (the one map), `data/districts/lentegeur.json`, `data/houses/lentegeur_houses.json`, `data/npcs/lentegeur_residents.json`, `data/missions/lentegeur.json`. Tools: `tools/osm/build_westridge.py` (the map), `tools/osm/build_lentegeur_district.py` (the district), `tools/godot/check_fronts.gd`.

## 1. Overview
The game's sixth part of the map and its first outside Westridge: the real Lentegeur, north of Westridge, around Lentegeur station, the Civic Centre,
Shoprite Lentegeur and St Mary Magdalene church, on the flower-named streets (Hyacinth Avenue, Firethorn Road, Marguerite Road, Poppy Street). It is
**locked at the start** like every part except Westridge and opens through progression data (`districts.json`), never by hiding scenes by hand.

## 2. The map
One continuous map: **Westridge**, a **link** (the streets between Westridge's north-east edge and Lentegeur, so the walk or drive is real) and **Lentegeur**
(x 200..1150, z -2600..-1500 in the map's metres) with the rest of Lentegeur beside it (`lentegeur_east`: the land nearer the Lentegeur suburb point
than any other suburb's, clipped to the KnoxMap outline; OpenStreetMap has no boundary). `RealDistrictData.region_at(pos)` says which. 245 pieces, 12 700 buildings: the roads and places are from
OpenStreetMap, the house outlines from Microsoft GlobalMLBuildingFootprints, as in Westridge. People and traffic fill the new streets like the old ones.

## 3. The district
- **Unlock:** mission *Dune Truce* done, reputation 150, a crew of 2, influence 100 in Westridge. Then the three missions below.
- **Places** (real names, made-up businesses): the station taxi rank, Corner Spaza, Fade Station (barber), the civic courtyard, the Hyacinth field, and the real
  Shoprite, Civic Centre, station and church. A police post (`saps_lent`) with a foot patrol.
- **People:** 24 families on 24 real houses (35 people), seven of them named (Auntie Gloria at the spaza, Oom Basil the barber, Mr Mbele the taxi marshal,
  Sister Marion, Ricky, Zainab, Yusuf) and three Tortel Laaities at the rank. Everything fictional.
- **Missions:** *The Lentegeur Line* (walk the line), *Basil's Parcel* (an errand to the Westridge cafe), *The Station Rank* (hold the rank with your crew after dark).
- **Turf:** three corners: the station rank (Laaities), the Hyacinth field and the civic courtyard (nobody's).

## 4. Edge cases
- A house with no front door would stop the game placing a family: `check_fronts.gd` and a test check all 24.
- Houses keep their ids (`h_<cx>_<cz>_<n>`) when a region is added to the map: earlier regions' buildings come first in a piece.
- The phone streams pieces around the player, so the bigger map costs it nothing until you travel.

## 5. Acceptance
`tests/run.sh --units-only` has a Lentegeur group: regions, the data reaching Lentegeur, the locked catalogue entry, places inside the district, every house on a real
house with a front, people living in its houses and going to its places, the mission chain, the corners.
