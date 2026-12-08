"""Moves a game district's places and families onto its real suburb on the map in data/world/westridge/ (run build_westridge.py
first). Rocklands, the Town Centre and Tafelsig were first set inside Westridge; this puts them where they really are, keeping every id,
name, person and mission:
  python3 tools/osm/relocate_district.py rocklands|town_centre|tafelsig [--validate-fronts]
(--validate-fronts: asks the game which chosen houses have no front door (tools/godot/check_fronts.gd, needs godot on PATH) and
picks again without them, until every family has a door. Run it from the original files: it moves things by their old positions.)
Writes data/districts/<file>.json (landmarks, points of interest, kickabouts, patrol routes, bounds, anchor) and
data/houses/<file>_houses.json (each family on a real house: real_id, position and the house's address from the map data).
The anchor in data/districts/districts.json is updated too. Deterministic. Design: design/gdd/real_world.md ("Real suburbs").

Every place is moved by the same offset (the old heart to the new one) and then to the nearest spot clear of buildings and roads;
a place that has a real counterpart (the Town Centre's rank, market and mall) goes to that instead. A point of interest that stood
at a landmark moves with it. Each family moves to the free real home nearest its moved position.
"""
import json, math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_lentegeur_district import World, in_ring, ring_dist, centroid, area   # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# landmark type -> clear radius (m) it needs round its middle
CLEAR = {"court": 10.0, "church_hall": 9.0, "container_shop": 4.0, "quarry_face": 22.0, "lookout": 4.0, "courtyard": 6.0, "bus_stop": 3.0,
         "kickabout": 7.0, "police_post": 8.0, "market": 9.0, "taxi_rank": 12.0, "mosque": 9.0, "mall": 30.0}

DISTRICTS = {
    "rocklands": {
        "id": "district_west", "file": "kalkbos", "regions": ["rocklands"],
        "anchor": (780.0, 1450.0),          # between the Town Hall, the library and the Rocklands Centre
        "fixed": {},
    },
    "tafelsig": {
        "id": "district_tafelsig", "file": "tafelsig", "regions": ["tafelsig"],
        "anchor": (3180.0, 1000.0),         # between Tafelsig Primary and the suburb point, off Kilimanjaro Street
        "display_name": "Tafelsig", "street_name": "Tafelsig",
        "fixed": {},
    },
    "town_centre": {
        "id": "district_town_centre", "file": "town_centre", "regions": ["town_centre"],
        "anchor": (1620.0, -300.0),         # between the station, the big taxi rank and Melody Walk
        "display_name": "Town Centre",
        "street_name": "the Town Centre",
        # the real places: the game's rank, market and mall go there
        "fixed": {"taxi_rank": (1580.0, -381.0), "market": (1673.0, -240.0)},
        "drop": ["mall"],                   # the real shopping centre stands there already (RealLandmarks "mall")
        "mall_poi": ("tc_mall", "Melody Walk Shopping Centre", "Melody Walk"),
        "home_reach": 230.0, "home_span": 330.0, "home_area": (40, 2500), "home_gap": 9.0, "home_roads": ("street", "collector", "main", "lane"),   # few homes stand in the Town Centre: flats count, closer together
    },
}


def regions(ids):
    meta = json.load(open(os.path.join(ROOT, "data/world/westridge/meta.json")))
    return [r["boundary"] for r in meta["regions"] if r["id"] in ids]


def inside_any(p, polys):
    return any(in_ring(p, r) for r in polys)


def used_real_ids(skip_file):
    ids = set()
    for f in os.listdir(os.path.join(ROOT, "data/houses")):
        if f.endswith(".json") and f != skip_file:
            for h in json.load(open(os.path.join(ROOT, "data/houses", f))).get("houses", []):
                if h.get("real_id"):
                    ids.add(h["real_id"])
    return ids


HOME_REACH = 120.0   # every family lives within this of one of the district's places (as in Lentegeur: long walks never finish)
KEEP_OFF = ("parking", "rank", "market", "school", "pitch", "retail", "park", "playground")   # not in a car park, on a field or in a park (trees)


def area_dots(w, centre, reach, clr):
    """Circles covering the car parks, ranks, markets, schools and pitches near `centre` (free_spot avoids them)."""
    out = []
    for a in w.areas:
        if a["k"] not in KEEP_OFF:
            continue
        xs = [q[0] for q in a["p"]]; zs = [q[1] for q in a["p"]]
        if max(xs) < centre[0] - reach or min(xs) > centre[0] + reach or max(zs) < centre[1] - reach or min(zs) > centre[1] + reach:
            continue
        x = min(xs)
        while x <= max(xs):
            z = min(zs)
            while z <= max(zs):
                if in_ring((x, z), a["p"]):
                    out.append(((x, z), 3.0 + clr))
                z += 4.0
            x += 4.0
    return out


def snap_to_road(w, p):
    d, r, q = w.nearest_road(p, ("street", "collector", "main"))
    return [round(q[0], 1), round(q[1], 1)] if q else [round(p[0], 1), round(p[1], 1)]


def mall_front(w, name, towards):
    """A spot just outside the named mall's wall nearest `towards`: where its doors are in the game."""
    b = next(b for b in w.buildings if b["n"] == name)
    r = b["p"]
    best = None
    for i in range(len(r)):
        a, c = r[i], r[(i + 1) % len(r)]
        if math.hypot(c[0] - a[0], c[1] - a[1]) < 6.0:
            continue
        m = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2)
        d = math.hypot(m[0] - towards[0], m[1] - towards[1])
        if best is None or d < best[0]:
            best = (d, m)
    m = best[1]
    out = (m[0] - b["c"][0], m[1] - b["c"][1])
    L = math.hypot(*out) or 1.0
    return (m[0] + out[0] / L * 5.0, m[1] + out[1] / L * 5.0)


def main(which, skip=()):
    cfg = DISTRICTS[which]
    w = World()
    polys = regions(cfg["regions"])
    dpath = os.path.join(ROOT, "data/districts/%s.json" % cfg["file"])
    hpath = os.path.join(ROOT, "data/houses/%s_houses.json" % cfg["file"])
    d = json.load(open(dpath))
    hd = json.load(open(hpath))
    old = d["anchor"]
    new = cfg["anchor"]
    off = (new[0] - old[0], new[1] - old[1])
    placed = []   # (point, clear radius)
    moved = {}    # landmark index -> (old, new)
    lms = []
    for i, l in enumerate(d.get("landmarks", [])):
        if l["type"] in cfg.get("drop", []):
            continue
        p0 = tuple(l["position"])
        want = cfg["fixed"].get(l["type"], (p0[0] + off[0], p0[1] + off[1]))
        clr = CLEAR.get(l["type"], 5.0)
        if l.get("size"):
            clr = max(clr, max(l["size"]) * 0.6)
        keep_off = [] if l["type"] in cfg["fixed"] else area_dots(w, want, 160.0, clr)
        at = w.free_spot(want, radius=140.0, clear=clr, road_extra=1.5, avoid=[(q, r + clr) for q, r in placed] + keep_off)
        if at is None or not inside_any(at, polys):
            raise SystemExit("no room for %s near %s" % (l["type"], want))
        placed.append((at, clr))
        l["position"] = [round(at[0], 2), round(at[1], 2)]
        l["yaw"] = w.yaw_to_road(at)
        moved[i] = (p0, at)
        lms.append(l)
    d["landmarks"] = lms
    old_lms = [(tuple(p0), at) for p0, at in moved.values()]
    poi_new = {}
    for poi in d.get("pois", []):
        p0 = tuple(poi["position"])
        if cfg.get("mall_poi") and poi["id"] == cfg["mall_poi"][0]:
            at = mall_front(w, cfg["mall_poi"][1], new)
            at = w.free_spot(at, radius=30.0, clear=2.0, road_extra=1.0) or at
            poi["name"] = cfg["mall_poi"][2]
        else:
            near = min(old_lms, key=lambda m: math.hypot(m[0][0] - p0[0], m[0][1] - p0[1]))
            if math.hypot(near[0][0] - p0[0], near[0][1] - p0[1]) < 8.0:   # stood at a landmark: moves with it
                at = (p0[0] - near[0][0] + near[1][0], p0[1] - near[0][1] + near[1][1])
            else:
                at = w.free_spot((p0[0] + off[0], p0[1] + off[1]), radius=120.0, clear=2.5, road_extra=1.0,
                                 avoid=[(q, r) for q, r in placed])
                placed.append((at, 3.0))
        poi["position"] = [round(at[0], 2), round(at[1], 2)]
        poi_new[poi["id"]] = at
    for k in d.get("kickabouts", []):
        if k.get("poi") in poi_new:
            k["center"] = [round(poi_new[k["poi"]][0], 2), round(poi_new[k["poi"]][1], 2)]
    for rid, pts in d.get("patrol_routes", {}).items():
        d["patrol_routes"][rid] = [snap_to_road(w, (p[0] + off[0], p[1] + off[1])) for p in pts]
    # Families: each to the nearest free real home (a house-sized outline by a named street, inside the suburb).
    taken = used_real_ids(os.path.basename(hpath))
    cand = []
    for b in w.buildings:
        rid = "h_%d_%d_%d" % (b["key"][0], b["key"][1], b["idx"])
        if b["n"] or b["k"] or not b.get("no") or not (cfg.get("home_area", (50, 260))[0] <= b["a"] <= cfg.get("home_area", (50, 260))[1]) or rid in taken or rid in skip or not inside_any(b["c"], polys):
            continue
        dd, r, _q = w.nearest_road(b["c"], cfg.get("home_roads", ("street", "collector")))
        if r is None or not (4.0 <= dd <= 26.0) or not r["n"]:
            continue
        if any(math.hypot(b["c"][0] - q[0], b["c"][1] - q[1]) < r2 + 6.0 for q, r2 in placed):
            continue
        if min(math.hypot(b["c"][0] - q[0], b["c"][1] - q[1]) for q in poi_new.values()) > cfg.get("home_reach", HOME_REACH):
            continue   # a short walk to the district's places: people make several trips a day
        if max(math.hypot(b["c"][0] - q[0], b["c"][1] - q[1]) for q in poi_new.values()) > cfg.get("home_span", 1e9):
            continue   # ...and not too far from any of them (a spread-out centre)
        cand.append((b, rid))
    chosen = []
    for h in hd["houses"]:
        want = (h["position"][0] + off[0], h["position"][1] + off[1])
        free = [t for t in cand if all(math.hypot(t[0]["c"][0] - c["c"][0], t[0]["c"][1] - c["c"][1]) > cfg.get("home_gap", 14.0) for c in chosen)]
        b, rid = min(free, key=lambda t: math.hypot(t[0]["c"][0] - want[0], t[0]["c"][1] - want[1]))
        chosen.append(b)
        h["position"] = [round(b["c"][0], 2), round(b["c"][1], 2)]
        h["real_id"] = rid
        if b.get("no"):
            h["number"], h["street"] = b["no"], b["st"]
    pts = [h["position"] for h in hd["houses"]] + [p["position"] for p in d["pois"]]
    d["bounds"] = [math.floor(min(p[0] for p in pts) - 30), math.floor(min(p[1] for p in pts) - 30),
                   math.ceil(max(p[0] for p in pts) + 30), math.ceil(max(p[1] for p in pts) + 30)]
    d["anchor"] = [new[0], new[1]]
    for k in ("display_name", "street_name"):
        if k in cfg:
            d[k] = cfg[k]
    json.dump(d, open(dpath, "w"), indent=1, ensure_ascii=False)
    json.dump(hd, open(hpath, "w"), indent=1, ensure_ascii=False)
    cpath = os.path.join(ROOT, "data/districts/districts.json")
    cat = json.load(open(cpath))
    for e in cat["districts"]:
        if e["id"] == cfg["id"]:
            e["anchor"] = [new[0], new[1]]
            if "display_name" in cfg:
                e["display_name"] = cfg["display_name"]
    json.dump(cat, open(cpath, "w"), indent=1, ensure_ascii=False)
    far = max(math.hypot(h["position"][0] - new[0], h["position"][1] - new[1]) for h in hd["houses"])
    print(which, "landmarks", len(lms), "pois", len(d["pois"]), "houses", len(hd["houses"]), "farthest home %.0f m" % far, "bounds", d["bounds"])


def no_fronts(hpath):
    import subprocess
    out = subprocess.run(["godot", "--headless", "--path", ROOT, "-s", "tools/godot/check_fronts.gd", "--", "res://" + os.path.relpath(hpath, ROOT)],
                         capture_output=True, text=True).stdout
    line = next(l for l in out.splitlines() if l.startswith("FRONTS"))
    bad = json.loads(line.split("without a front: ")[1])
    homes = {h["id"]: h["real_id"] for h in json.load(open(hpath))["houses"]}
    return [homes[i] for i in bad]


if __name__ == "__main__":
    which = sys.argv[1]
    if "--validate-fronts" not in sys.argv:
        main(which)
    else:
        cfg = DISTRICTS[which]
        files = [os.path.join(ROOT, "data/districts/%s.json" % cfg["file"]), os.path.join(ROOT, "data/houses/%s_houses.json" % cfg["file"]),
                 os.path.join(ROOT, "data/districts/districts.json")]
        originals = [open(f).read() for f in files]
        skip = set()
        for attempt in range(6):
            for f, text in zip(files, originals):
                open(f, "w").write(text)
            main(which, skip)
            bad = no_fronts(files[1])
            print("houses without a front door:", bad)
            if not bad:
                break
            skip.update(bad)
