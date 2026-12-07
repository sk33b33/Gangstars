"""Writes the Lentegeur district's game data from the real map data in data/world/westridge/ (run build_westridge.py first):
  data/districts/lentegeur.json    places (container shops, taxi rank, police post, courtyard, pitch), points of interest, patrol route
  data/houses/lentegeur_houses.json   the district's families, each on a real house (real_id = h_<chunk x>_<chunk z>_<n>)
  data/npcs/lentegeur_residents.json  the people (named ones first, then the rest of each household)
  data/npcs/police.json            two constables for the new police post (only the saps_lent entries are replaced)
  python3 tools/osm/build_lentegeur_district.py [--validate-fronts]   (the game checks that each house has a front door: tools/godot/check_fronts.gd)
Everything is fictional: the places are real (OpenStreetMap names), the businesses, people and their talk are made up. Deterministic.
"""
import glob, json, math, os, random, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORLD = os.path.join(ROOT, "data/world/westridge")
DID = "district_lentegeur"
CLUSTERS = [(665.0, -1830.0), (510.0, -1900.0)]   # the houses gather round Shoprite and the spaza, and round St Mary's church and the courtyard: a short walk
ANCHOR = (650.0, -1950.0)          # the district's heart on the map (between the civic centre and the station)
LENT = [(200, -2600), (1150, -2600), (1150, -1500), (200, -1500)]
REAL = {"civic": (612.5, -1921.4), "shoprite": (674.6, -1786.9), "station": (788.2, -1928.5), "church": (501.6, -1932.2)}
FIELD_AT = (969.0, -2070.0)        # the pitch next to Hyacinth Primary School
HOUSES = 24


def load_world():
    chunks = {}
    for f in glob.glob(os.path.join(WORLD, "c_*.json")):
        _, cx, cz = os.path.basename(f)[:-5].split("_")
        chunks[(int(cx), int(cz))] = json.load(open(f))
    return chunks


def area(r):
    return abs(sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1] for i in range(len(r)))) / 2


def centroid(r):
    return (sum(p[0] for p in r) / len(r), sum(p[1] for p in r) / len(r))


def in_ring(p, r):
    x, z = p; hit = False
    for i in range(len(r)):
        (x1, z1), (x2, z2) = r[i], r[(i + 1) % len(r)]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1) + x1:
            hit = not hit
    return hit


def seg_dist(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = 0.0 if dx == dz == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz)))
    q = (a[0] + dx * t, a[1] + dz * t)
    return math.hypot(p[0] - q[0], p[1] - q[1]), q


def ring_dist(p, r):
    if in_ring(p, r):
        return 0.0
    return min(seg_dist(p, r[i], r[(i + 1) % len(r)])[0] for i in range(len(r)))


class World:
    def __init__(self):
        self.chunks = load_world()
        self.buildings = []   # {key, idx, p, c, a, n, k}
        self.roads = []       # {n, c, w, s, p}
        self.areas = []
        for (cx, cz), d in sorted(self.chunks.items()):
            for i, b in enumerate(d.get("buildings", [])):
                self.buildings.append({"key": (cx, cz), "idx": i, "p": b["p"], "c": centroid(b["p"]), "a": area(b["p"]), "n": b.get("n", ""), "k": b.get("k", ""), "no": b.get("no", 0), "st": b.get("st", "")})
            self.roads += d.get("roads", [])
            self.areas += d.get("areas", [])

    def near_buildings(self, p, r):
        return [b for b in self.buildings if abs(b["c"][0] - p[0]) < r + 40 and abs(b["c"][1] - p[1]) < r + 40]

    def nearest_road(self, p, classes=("street", "collector", "main", "lane")):
        best = (1e9, None, None)
        for r in self.roads:
            if r["c"] not in classes:
                continue
            pts = r["p"]
            if min(abs(pts[0][0] - p[0]), abs(pts[-1][0] - p[0])) > 400 and len(pts) < 3:
                pass
            for i in range(len(pts) - 1):
                d, q = seg_dist(p, pts[i], pts[i + 1])
                if d < best[0]:
                    best = (d, r, q)
        return best

    def free_spot(self, target, radius=90.0, clear=4.0, road_extra=2.0, avoid=()):
        """The nearest point to `target` clear of buildings (by `clear` m) and off the roads and pavements."""
        near = self.near_buildings(target, radius + 20)
        roads = [r for r in self.roads if r["c"] != "path" and any(abs(q[0] - target[0]) < radius + 60 and abs(q[1] - target[1]) < radius + 60 for q in r["p"])]
        best, best_d = None, 1e9
        step = 2.5
        n = int(radius / step)
        for ix in range(-n, n + 1):
            for iz in range(-n, n + 1):
                p = (target[0] + ix * step, target[1] + iz * step)
                d0 = math.hypot(p[0] - target[0], p[1] - target[1])
                if d0 >= best_d or d0 > radius:
                    continue
                if any(math.hypot(p[0] - a[0][0], p[1] - a[0][1]) < a[1] for a in avoid):
                    continue
                if any(ring_dist(p, b["p"]) < clear for b in near if abs(b["c"][0] - p[0]) < 60 and abs(b["c"][1] - p[1]) < 60):
                    continue
                ok = True
                for r in roads:
                    need = r["w"] / 2 + r.get("s", 0) + road_extra
                    pts = r["p"]
                    if any(seg_dist(p, pts[i], pts[i + 1])[0] < need for i in range(len(pts) - 1)):
                        ok = False
                        break
                if ok:
                    best, best_d = p, d0
        return best

    def yaw_to_road(self, p):
        d, r, q = self.nearest_road(p, ("street", "collector", "main"))
        return round(math.degrees(math.atan2(q[0] - p[0], q[1] - p[1])), 1)


FIRST_F = ["Faiza", "Tasneem", "Candice", "Abigail", "Bianca", "Desiree", "Fatima", "Francina", "Shireen", "Nadia", "Zainab", "Chantal", "Lameez", "Jolene", "Mariam", "Soraya", "Leilani", "Shanice", "Aneesa", "Ruwayda"]
FIRST_M = ["Achmat", "Igshaan", "Dillon", "Faheem", "Ashley", "Basil", "Clint", "Dawood", "Delano", "Ebrahim", "Lionel", "Marlon", "Riyaad", "Keenan", "Jerome", "Yusuf", "Brandon", "Shafiek", "Tyrone", "Mogamat"]
SURNAMES = ["Abrahams", "Davids", "Jacobs", "Adams", "Petersen", "Solomons", "Williams", "Daniels", "Isaacs", "Cupido", "Arendse", "Hendricks", "Samuels", "Salie", "Jaffer", "Gamiet", "Pietersen", "Julies", "Ismail", "Visagie", "Lakay", "Moerat", "Africa", "Plaatjies"]
WALLS = ["#e8967a", "#f0c8a8", "#e0d0b0", "#d8d8d0", "#c9d6c2", "#e6c07b", "#b7c9d8", "#e3b5a4", "#d9c3d8", "#efe2b0"]
SKINS = ["#7b4f33", "#9a6a45", "#a7754f", "#8d5a3b", "#6b4430", "#b8865f"]
SHIRTS = ["#e67e22", "#16a085", "#2980b9", "#8e44ad", "#c0392b", "#27ae60", "#d35400", "#7f8c8d", "#f1c40f", "#34495e"]
HAIR = ["short", "beanie", "doek", "long", "bald"]
LINES = [
    "The train's late again. It's always late.", "Shoprite's queue on pay day is a mission, hey.", "Mind the taxis at the station, they stop wherever.",
    "My son plays at the Hyacinth field every afternoon.", "Lentegeur used to be quieter, hey.", "Load shedding again? Then we braai.",
    "You new around here? Say hello to Auntie Gloria at the spaza.", "The civic centre's hall is full on Saturdays: weddings, funerals, the lot.",
    "Don't walk the tracks. The Metrorail guys will shout.", "Ag, these potholes on Hyacinth Avenue.", "Sunday we go to St Mary's, then lunch. That's the rule.",
    "My brother works at the hospital up the road.", "Ja, nee, it's gatvol but it's home.", "The wind brings all the sand over from Tafelsig.",
]


def candidates(w, rng):
    cand = []
    for b in w.buildings:
        if b["n"] or b["k"] or not (50 <= b["a"] <= 220) or not in_ring(b["c"], LENT):
            continue
        d, r, _q = w.nearest_road(b["c"], ("street", "collector"))
        if r is None or not (5.0 <= d <= 24.0) or not r["n"]:
            continue
        cand.append((b, r["n"]))
    return cand


def pick_houses(cand, rng, near, near_places):
    """near: places the named people live close to (so their walk to work is short); the rest fill in round CENTRE."""
    chosen = []

    def free(b):
        return all(math.hypot(b["c"][0] - c["c"][0], b["c"][1] - c["c"][1]) > 24 for c, _s in chosen)
    for at in near:
        best = sorted((t for t in cand if free(t[0])), key=lambda t: math.hypot(t[0]["c"][0] - at[0], t[0]["c"][1] - at[1]))
        chosen.append(best[0])
    for cl in CLUSTERS:   # the rest: round the two clusters, alternately
        pass
    pools = []
    for cl in CLUSTERS:
        pool = [t for t in cand if math.hypot(t[0]["c"][0] - cl[0], t[0]["c"][1] - cl[1]) < 170
                and min(math.hypot(t[0]["c"][0] - q[0], t[0]["c"][1] - q[1]) for q in near_places) <= 125]
        rng.shuffle(pool)
        pools.append(pool)
    k = 0
    while len(chosen) < HOUSES and any(pools):
        pool = pools[k % 2]
        k += 1
        while pool:
            t = pool.pop()
            if free(t[0]):
                chosen.append(t)
                break
    return chosen


def make_house(i, b, street, number, rng, name, occupants, ownership="neutral", occupancy="occupied"):
    a = b["a"]
    kit = "cottage" if a < 70 else ("row_house" if a < 100 else rng.choice(["single_hip", "single_gable", "single_hip", "row_house"]) if a < 150 else rng.choice(["double_semi", "single_gable", "double_garage"]))
    wall = rng.choice(WALLS)
    if b.get("no"):   # the house's address from the map data (tools/osm/number_houses.py)
        number, street = b["no"], b["st"]
    return {"id": "lent_h%02d" % i, "number": number, "street": street, "district_id": DID, "display_name": name, "kit": kit,
            "position": [round(b["c"][0], 2), round(b["c"][1], 2)], "facing": "north", "plot_size": [round(max(8, min(16, math.sqrt(a) * 1.3))), 14],
            "wall_color": wall, "roof": rng.choice(["tiles", "tiles", "ibr"]), "fence": rng.choice(["palisade", "precast", "precast", "stone"]), "fence_color": "#56606e" if rng.random() < 0.5 else wall,
            "occupancy": occupancy, "ownership": ownership, "occupant_ids": occupants,
            "props": {"yard": rng.choice(["sand", "sand", "paved", "lawn"]), "bin": True, "dish": rng.random() < 0.4, "washing": rng.random() < 0.6, "wendy": rng.random() < 0.2, "tree": rng.random() < 0.25, "gate": True},
            "real_id": "h_%d_%d_%d" % (b["key"][0], b["key"][1], b["idx"])}


def resident(rid, name, home, rng, *, role="resident", faction=None, personality=None, schedule=None, lines=None, hair=None, sex="m", age="adult", hours=(6, 22)):
    r = {"id": rid, "display_name": name, "home_id": home, "role": role}
    if faction:
        r["faction_id"] = faction
    r.update({"shirt_color": rng.choice(SHIRTS), "pants_color": rng.choice(["#2c3e50", "#4a4e6a", "#34495e", "#5d6d7e", "#1f2a36"]), "skin_color": rng.choice(SKINS),
              "walk_speed": round(rng.uniform(1.3, 1.8), 2) if age != "old" else round(rng.uniform(1.1, 1.3), 2), "start_delay": round(rng.uniform(2, 14), 1),
              "personality": personality or rng.choice(["steady", "curious", "gossip", "timid"]), "active_hours": list(hours),
              "schedule": schedule or [], "lines": lines or rng.sample(LINES, 2),
              "hair_style": hair or ("doek" if sex == "f" and rng.random() < 0.5 else rng.choice(HAIR)), "hair_color": rng.choice(["#1d1b24", "#2b1d16", "#4a3426", "#c0392b" if sex == "f" else "#1d1b24"]),
              "height": round(rng.uniform(0.9, 1.02), 2) if age != "old" else round(rng.uniform(0.9, 0.96), 2), "sleeves": rng.choice(["long", "short"])})
    return r


def main(validate=False):
    rng = random.Random(404)
    w = World()
    cand = candidates(w, rng)
    # -- places -------------------------------------------------------------------------------------------------------------------------
    spots = {}
    spots["taxi"] = w.free_spot((REAL["station"][0] - 30, REAL["station"][1] + 25), 80, 5.0)
    spots["spaza"] = w.free_spot((REAL["shoprite"][0] + 25, REAL["shoprite"][1] - 35), 80, 3.5)
    spots["barber"] = w.free_spot((spots["spaza"][0] + 10, spots["spaza"][1] + 4), 60, 3.5, avoid=[(spots["spaza"], 14.0)])
    spots["post"] = w.free_spot((REAL["civic"][0] + 5, REAL["civic"][1] + 45), 80, 6.0)
    spots["yard"] = w.free_spot((CLUSTERS[1][0] + 25, CLUSTERS[1][1] + 10), 80, 5.0)
    print({k: [round(v[0], 1), round(v[1], 1)] for k, v in spots.items()})
    field = [a for a in w.areas if a["k"] == "pitch" and math.hypot(centroid(a["p"])[0] - FIELD_AT[0], centroid(a["p"])[1] - FIELD_AT[1]) < 40][0]
    fc = centroid(field["p"])
    xs = [p[0] for p in field["p"]]; zs = [p[1] for p in field["p"]]
    half = [round((max(xs) - min(xs)) / 2, 1), round((max(zs) - min(zs)) / 2, 1)]
    landmarks = [
        {"type": "taxi_rank", "position": [round(spots["taxi"][0], 2), round(spots["taxi"][1], 2)], "yaw": w.yaw_to_road(spots["taxi"])},
        {"type": "container_shop", "position": [round(spots["spaza"][0], 2), round(spots["spaza"][1], 2)], "sign": "sign_spaza", "color": "#e67e22", "yaw": w.yaw_to_road(spots["spaza"])},
        {"type": "container_shop", "position": [round(spots["barber"][0], 2), round(spots["barber"][1], 2)], "sign": "sign_barber", "color": "#2b6fb5", "yaw": w.yaw_to_road(spots["barber"])},
        {"type": "courtyard", "position": [round(spots["yard"][0], 2), round(spots["yard"][1], 2)], "yaw": 0.0},
        {"type": "police_post", "id": "saps_lent", "position": [round(spots["post"][0], 2), round(spots["post"][1], 2)], "yaw": w.yaw_to_road(spots["post"])},
    ]
    pois = [
        {"id": "lent_taxi", "name": "the station taxi rank", "kind": "transit", "position": landmarks[0]["position"], "radius": 1.0, "map_label": "taxi"},
        {"id": "lent_spaza", "name": "Corner Spaza", "kind": "shop", "position": landmarks[1]["position"], "radius": 1.0, "map_label": "spaza"},
        {"id": "lent_barber", "name": "Fade Station", "kind": "shop", "position": landmarks[2]["position"], "radius": 1.0, "map_label": "barber"},
        {"id": "lent_courtyard", "name": "the civic courtyard", "kind": "gathering", "position": landmarks[3]["position"], "radius": 2.5, "map_label": "yard"},
        {"id": "lent_field", "name": "the Hyacinth field", "kind": "court", "position": [round(fc[0], 1), round(fc[1], 1)], "radius": 4.0, "map_label": "field"},
        {"id": "lent_shoprite", "name": "Shoprite Lentegeur", "kind": "shop", "position": [round(REAL["shoprite"][0] - 6, 1), round(REAL["shoprite"][1] + 14, 1)], "radius": 3.0, "map_label": "shop"},
        {"id": "lent_station", "name": "Lentegeur station", "kind": "transit", "position": [round(REAL["station"][0] - 12, 1), round(REAL["station"][1] + 6, 1)], "radius": 3.0, "map_label": "station"},
        {"id": "lent_civic", "name": "the Civic Centre", "kind": "gathering", "position": [round(REAL["civic"][0], 1), round(REAL["civic"][1] + 14, 1)], "radius": 4.0, "map_label": "civic"},
        {"id": "lent_church", "name": "St Mary's church", "kind": "gathering", "position": [round(REAL["church"][0], 1), round(REAL["church"][1] + 14, 1)], "radius": 4.0, "map_label": "church"},
    ]
    poi_at = {p["id"]: p["position"] for p in pois}
    # the first houses are the named people's, each beside their work: Gloria the spaza, Basil the barber, Thando the rank, Marion the church, Ricky the field,
    # Zainab Shoprite, Yusuf the station; then the Laaities' house beside the rank
    near = [poi_at["lent_spaza"], poi_at["lent_barber"], poi_at["lent_taxi"], poi_at["lent_church"], poi_at["lent_field"], poi_at["lent_shoprite"], poi_at["lent_station"], poi_at["lent_taxi"]]
    houses_pick = pick_houses(cand, rng, near, [poi_at[k] for k in ("lent_spaza", "lent_barber", "lent_shoprite", "lent_church", "lent_courtyard", "lent_civic")])
    print("houses picked", len(houses_pick))
    # -- the police beat: eight points round the post on the streets ------------------------------------------------------------------------
    post = spots["post"]
    route = []
    for k in range(8):
        ang = k * math.pi / 4
        probe = (post[0] + 95 * math.sin(ang), post[1] + 95 * math.cos(ang))
        d, r, q = w.nearest_road(probe, ("street", "collector"))
        route.append([round(q[0], 1), round(q[1], 1)])
    # -- houses and people --------------------------------------------------------------------------------------------------------------
    houses, residents = [], []
    counters = {}
    families = rng.sample(SURNAMES, len(SURNAMES))
    named = {  # house index -> (family name, resident factory args)
    }
    order = sorted(range(len(houses_pick)), key=lambda k: (houses_pick[k][1], houses_pick[k][0]["c"][0] + houses_pick[k][0]["c"][1]))
    index_of = {}   # pick index -> house list index
    for i, k in enumerate(order, start=1):
        b, street = houses_pick[k]
        counters[street] = counters.get(street, 0) + 1
        index_of[k] = len(houses)
        houses.append({"b": b, "street": street, "number": counters[street] * 2 - 1, "i": i})
    # who lives where: the named people first
    spec = [
        ("npc_lent_gloria", "Auntie Gloria Samuels", "f", "gossip", "old", [("working", "lent_spaza", 50, [7, 19]), ("socializing", "lent_spaza", 15, [10, 17])],
         ["Welcome to Lentegeur, my skat. Mind the sand.", "The spaza's open from six. Bread, airtime, gossip: everything."]),
        ("npc_lent_basil", "Oom Basil Cupido", "m", "steady", "adult", [("working", "lent_barber", 45, [8, 18])],
         ["Fade Station: sharpest cuts between the station and the Civic Centre.", "Sit, sit. Who's next?"]),
        ("npc_lent_thando", "Mr Thando Mbele", "m", "tough", "adult", [("working", "lent_taxi", 60, [6, 20]), ("waiting", "lent_station", 20, [6, 20])],
         ["Eish, the rank is full. Wait your turn.", "Nobody gets in my taxi without paying. Nobody."]),
        ("npc_lent_marion", "Sister Marion Arendse", "f", "timid", "old", [("socializing", "lent_church", 40, [8, 18]), ("socializing", "lent_courtyard", 25, [10, 16])],
         ["God sees everything, my child. Even the corners.", "Saturday the hall is full of weddings. Sunday it's full of us."]),
        ("npc_lent_ricky", "Ricky Davids", "m", "curious", "teen", [("playing", "lent_field", 45, [14, 20]), ("relaxing", "lent_field", 15, [10, 14])],
         ["Hyacinth field, every afternoon. Come kick a ball.", "My brother says the Laaities are watching the rank."]),
        ("npc_lent_zainab", "Zainab Gamiet", "f", "gossip", "adult", [("shopping", "lent_shoprite", 25, [8, 19]), ("socializing", "lent_spaza", 20, [10, 17])],
         ["Shoprite's cold chain broke again, so the chicken's cheap today.", "I heard the Laaities want the whole rank."]),
        ("npc_lent_yusuf", "Yusuf Jaffer", "m", "steady", "adult", [("waiting", "lent_station", 30, [5, 9]), ("working", "lent_taxi", 25, [9, 17])],
         ["Seven-ten train. Never on time.", "I load the shelves for Auntie Gloria. Don't touch the airtime."]),
    ]
    crew_spec = [("npc_lent_tyrone", "Tyrone 'Station' Hendricks"), ("npc_lent_crew_2", "Dillon 'Bokkie' Pietersen"), ("npc_lent_crew_3", "Keenan 'Flip' Julies")]
    # house assignments by index: named residents get distinct houses, the crew shares the hostile one
    free = [index_of[k] for k in range(8, len(houses))]
    rng.shuffle(free)
    hostile = index_of[7]
    home_of = {}
    for k, s in enumerate(spec):
        home_of[s[0]] = index_of[k]
    fam_i = 0
    lent_houses = []
    household = {}   # house index -> [resident ids]
    for s in spec:
        household.setdefault(home_of[s[0]], []).append(s[0])
    for cid, _n in crew_spec:
        household.setdefault(hostile, []).append(cid)
    for hi in range(len(houses)):
        surname = families[fam_i % len(families)]; fam_i += 1
        if hi == hostile:
            name = "%s block" % surname
        else:
            name = "%s family" % surname
        occ = list(household.get(hi, []))
        extra = [] if hi == hostile else [("npc_lent_h%02d_%d" % (houses[hi]["i"], k + 1)) for k in range(rng.choice([1, 1, 2]) if not occ else rng.choice([0, 1]))]
        vacant = False
        if not occ and not extra:
            extra = ["npc_lent_h%02d_1" % houses[hi]["i"]]
        lent_houses.append(make_house(houses[hi]["i"], houses[hi]["b"], houses[hi]["street"], houses[hi]["number"], rng, name, occ + extra,
                                      ownership="hostile" if hi == hostile else "neutral", occupancy="vacant" if vacant else "occupied"))
        for rid in extra:
            sex = rng.choice(["m", "f"])
            first = rng.choice(FIRST_F if sex == "f" else FIRST_M)
            here = houses[hi]["b"]["c"]
            options = [("shopping", "lent_shoprite", 20, [8, 19]), ("socializing", "lent_courtyard", 18, [10, 21]), ("waiting", "lent_station", 15, [5, 20]), ("relaxing", "lent_field", 20, [11, 19]),
                       ("socializing", "lent_church", 18, [8, 18])]
            options.sort(key=lambda o: math.hypot(poi_at[o[1]][0] - here[0], poi_at[o[1]][1] - here[1]))
            near_ok = [o for o in options if math.hypot(poi_at[o[1]][0] - here[0], poi_at[o[1]][1] - here[1]) < 130] or options[:1]
            dest = rng.choice(near_ok)   # a place within a short walk (the nearest if none is)
            residents.append(resident(rid, "%s %s" % (first, surname), "lent_h%02d" % houses[hi]["i"], rng, sex=sex,
                                      schedule=[{"activity": dest[0], "destination": dest[1], "duration": dest[2], "window": dest[3]}, {"activity": "home", "destination": "home", "duration": 20}]))
    for s in spec:
        rid, name, sex, pers, age, sched, lines = s
        hi = home_of[rid]
        schedule = [{"activity": a, "destination": d, "duration": dur, "window": win} for a, d, dur, win in sched] + [{"activity": "home", "destination": "home", "duration": 20}]
        residents.append(resident(rid, name, "lent_h%02d" % houses[hi]["i"], rng, sex=sex, personality=pers, schedule=schedule, lines=lines, age=age,
                                  hair="doek" if sex == "f" and age == "old" else None))
    for cid, cname in crew_spec:
        residents.append(resident(cid, cname, "lent_h%02d" % houses[hostile]["i"], rng, role="crew", faction="tortel_crew", personality="tough", hours=(10, 2),
                                  schedule=[{"activity": "guard", "destination": "lent_taxi", "duration": 40, "window": [17, 2]}, {"activity": "socializing", "destination": "lent_courtyard", "duration": 25},
                                            {"activity": "home", "destination": "home", "duration": 20}], lines=["Keep walking.", "The rank is Laaities business."], hair="beanie"))
    for r in residents:   # the named residents' houses: the first occupants keep their ids order stable
        pass
    # the household ids must all exist
    ids = {r["id"] for r in residents}
    for h in lent_houses:
        for o in h["occupant_ids"]:
            assert o in ids, o
    # -- write ---------------------------------------------------------------------------------------------------------------------------
    allx = [h["position"][0] for h in lent_houses] + [p["position"][0] for p in pois]
    allz = [h["position"][1] for h in lent_houses] + [p["position"][1] for p in pois]
    district = {"dogs": {"street": 3, "yard": 4}, "id": DID, "display_name": "Lentegeur", "street_name": "Lentegeur",
                "bounds": [round(min(allx) - 40), round(min(allz) - 40), round(max(allx) + 40), round(max(allz) + 40)],
                "houses_file": "res://data/houses/lentegeur_houses.json", "residents_file": "res://data/npcs/lentegeur_residents.json",
                "landmarks": landmarks, "pois": pois, "patrol_routes": {"saps_lent_beat": route},
                "parked_cars": [], "kickabouts": [{"poi": "lent_field", "center": [round(fc[0], 1), round(fc[1], 1)], "half": half}], "streets": [],
                "anchor": [int(ANCHOR[0]), int(ANCHOR[1])]}
    json.dump(district, open(os.path.join(ROOT, "data/districts/lentegeur.json"), "w"), indent=1)
    json.dump({"district_id": DID, "houses": lent_houses}, open(os.path.join(ROOT, "data/houses/lentegeur_houses.json"), "w"), indent=1)
    json.dump({"residents": residents}, open(os.path.join(ROOT, "data/npcs/lentegeur_residents.json"), "w"), indent=1)
    # police: replace the saps_lent entries
    pp = os.path.join(ROOT, "data/npcs/police.json")
    pol = json.load(open(pp))
    pol["residents"] = [r for r in pol["residents"] if r["home_id"] != "saps_lent"]
    for k, (nm, sk) in enumerate([("Constable Pietersen", "#4a2f22"), ("Sergeant Gamiet", "#6b4430")], start=1):
        pol["residents"].append({"id": "npc_saps_lent_%d" % k, "display_name": nm, "home_id": "saps_lent", "role": "police", "faction_id": "saps", "shirt_color": "#9db4d6", "pants_color": "#2b3b63",
                                 "skin_color": sk, "walk_speed": 1.45, "start_delay": 6.0 + k * 3,
                                 "schedule": [{"activity": "patrol", "route": ["patrol:saps_lent_beat:%d" % ((k - 1) * 4 + j % 8) for j in range(8)], "duration": 1, "window": [6, 22]},
                                              {"activity": "guard", "destination": "saps_lent:door", "duration": 30}],
                                 "lines": ["Lentegeur station is busy. Keep your phone in your pocket.", "Move along, please."], "hair_style": "short", "hair_color": "#1d1b24", "height": 0.98, "sleeves": "short"})
    json.dump(pol, open(pp, "w"), indent=2)
    print("houses", len(lent_houses), "residents", len(residents), "pois", len(pois), "route", route)


if __name__ == "__main__":
    main("--validate-fronts" in sys.argv)
