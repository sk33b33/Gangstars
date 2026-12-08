#!/usr/bin/env python3
"""Railway data for the map, from the same OpenStreetMap tiles as build_westridge.py: data/world/westridge/rails.json.

  tracks     every railway=rail line near the map (main lines, crossovers, yard lines; not abandoned or disused ones).
  platforms  station platforms (railway=platform / public_transport=platform).
  bridges    road bridges (highway with bridge=yes) over a track: the deck, the cutting the rails run in underneath it,
             and the rails inside it. The roads stay at ground height in the game, so the rails dip under them.
  foot       standalone footbridges over the tracks (stations), with the way up at each end.
  grade      the tracks with the cuttings taken out: what is drawn on the ground.

Only writes rails.json (and adds to the "wild" scrub exclusion by running open_ground.py afterwards, which reads it).
Design: design/gdd/rails_bridges.md.   Run:  python3 tools/osm/rails.py <osm_dir> [world_dir]
"""
import glob
import importlib.util
import json
import math
import os
import sys
import xml.etree.ElementTree as ET

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import linemerge, unary_union
from shapely.strtree import STRtree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
spec = importlib.util.spec_from_file_location("bw", os.path.join(ROOT, "tools", "osm", "build_westridge.py"))
bw = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bw)

DEPTH = 5.2            # rail level below the road, metres (a 4.6 m train + the deck)
RAMP = 11.0            # the rails come up 1 m for every RAMP metres
SIDE = 4.5             # cutting wall to the outer rail
END_MARGIN = 2.0       # flat floor beyond the deck
PARAPET = 0.4
ROAD_BRIDGES = ("motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "service")
FOOT_BRIDGE_GAP = 18.0  # a footway bridge this close to a road bridge is that road's pavement
WAY_UP = 9.5           # the stair at each end of a footbridge
FOOT_HEIGHT = 5.0
STAIR = 1.85           # metres of stair run per metre of rise


def read(osm_dir):
    nodes, ways = {}, {}
    for f in glob.glob(os.path.join(osm_dir, "t_*.osm")):
        for e in ET.parse(f).getroot():
            if e.tag == "node":
                nodes[e.get("id")] = bw.xz(float(e.get("lat")), float(e.get("lon")))
            elif e.tag == "way":
                ways[e.get("id")] = ([n.get("ref") for n in e.findall("nd")], {t.get("k"): t.get("v") for t in e.findall("tag")})
    return nodes, ways


def pts(nd, nodes):
    return [nodes[n] for n in nd if n in nodes]


def unit(dx, dz):
    n = math.hypot(dx, dz)
    return (dx / n, dz / n) if n > 1e-9 else (1.0, 0.0)


def rect(c, u, hl, hw):
    """The rectangle around c, hl along u and hw across it, as a polygon."""
    v = (-u[1], u[0])
    return Polygon([(c[0] + u[0] * a + v[0] * b, c[1] + u[1] * a + v[1] * b) for a, b in ((-hl, -hw), (hl, -hw), (hl, hw), (-hl, hw))])


def long_axis(poly):
    """Centre, unit vector along the long side, half length, half width of the smallest rectangle round poly."""
    r = poly.minimum_rotated_rectangle
    p = list(r.exterior.coords)[:4]
    e1 = (p[1][0] - p[0][0], p[1][1] - p[0][1])
    e2 = (p[2][0] - p[1][0], p[2][1] - p[1][1])
    if math.hypot(*e1) < math.hypot(*e2):
        e1, e2 = e2, e1
    c = r.centroid
    return (c.x, c.y), unit(*e1), math.hypot(*e1) / 2, math.hypot(*e2) / 2


def road_half(roads, name, at):
    """Half the width of the street (carriageway + pavement) near `at`, from the map's own road records."""
    best = 0.0
    for r in roads:
        if r["n"] != name or len(r["p"]) < 2:
            continue
        if LineString(r["p"]).distance(Point(at)) < 30:
            best = max(best, float(r["w"]) * 0.5 + float(r.get("s", 0.0)))
    return best


def main(osm_dir, world):
    nodes, ways = read(osm_dir)
    meta = json.load(open(os.path.join(world, "meta.json")))
    area = unary_union([Polygon(r["boundary"]).buffer(0) for r in meta["regions"]]).buffer(120)
    roads = []
    chunks = {}
    for f in glob.glob(os.path.join(world, "c_*.json")):
        d = json.load(open(f))
        k = os.path.basename(f)[2:-5].split("_")
        chunks[(int(k[0]), int(k[1]))] = d
        roads.extend(d.get("roads", []))
    rails = []
    for i, (nd, t) in ways.items():
        if t.get("railway") == "rail":
            p = pts(nd, nodes)
            if len(p) >= 2 and LineString(p).intersects(area):
                rails.append(LineString(p))
    platforms = []
    for i, (nd, t) in ways.items():
        if t.get("railway") == "platform" or t.get("public_transport") == "platform":
            p = pts(nd, nodes)
            if len(p) < 2 or not LineString(p).intersects(area):
                continue
            g = Polygon(p).buffer(0) if len(p) >= 4 and p[0] == p[-1] else LineString(p).buffer(1.6)
            if g.geom_type == "Polygon" and g.area > 4:
                platforms.append(g)
    rail_all = unary_union(rails)

    # road bridges over rails
    carriage = []
    foots = []
    for i, (nd, t) in ways.items():
        if t.get("bridge") != "yes" or "highway" not in t:
            continue
        p = pts(nd, nodes)
        if len(p) < 2:
            continue
        line = LineString(p)
        if not line.intersects(rail_all) or not line.intersects(area):
            continue
        if t["highway"] in ("footway", "path", "steps", "cycleway", "pedestrian"):
            foots.append((i, line))
        elif t["highway"] in ROAD_BRIDGES:
            carriage.append((i, t.get("name", ""), line))
    # cluster the carriageways of one bridge (a dual carriageway is two ways)
    clusters = []
    for i, name, line in carriage:
        for c in clusters:
            if c["name"] == name and any(line.distance(l) < 40 for _, _, l in c["ways"]):
                c["ways"].append((i, name, line))
                break
        else:
            clusters.append({"name": name, "ways": [(i, name, line)]})
    sites = []
    holes = []
    for c in clusters:
        geom = unary_union([l for _, _, l in c["ways"]])
        here = geom.centroid
        half = road_half(roads, c["name"], (here.x, here.y)) or 6.0
        deck = unary_union([l.buffer(half + PARAPET) for _, _, l in c["ways"]])
        # the pavements of this bridge are footway bridges beside it
        near = [fl for _, fl in foots if fl.distance(deck) < 3.0]
        for fl in near:
            deck = unary_union([deck, fl.buffer(1.4)])
        dc, du, dhl, dhw = long_axis(deck)
        over = rail_all.intersection(deck.buffer(30))
        if over.is_empty:
            continue
        ru = []
        for g in (over.geoms if hasattr(over, "geoms") else [over]):
            if g.geom_type == "LineString" and g.length > 2:
                co = list(g.coords)
                ru.append(unit(co[-1][0] - co[0][0], co[-1][1] - co[0][1]))
        ax = sum(u[0] if u[0] * ru[0][0] + u[1] * ru[0][1] >= 0 else -u[0] for u in ru)
        az = sum(u[1] if u[0] * ru[0][0] + u[1] * ru[0][1] >= 0 else -u[1] for u in ru)
        tu = unit(ax, az)
        tv = (-tu[1], tu[0])
        # the rails under the deck: how far across they spread
        under = rail_all.intersection(deck.buffer(6))
        vs = []
        for g in (under.geoms if hasattr(under, "geoms") else [under]):
            for x, z in getattr(g, "coords", []):
                vs.append((x - dc[0]) * tv[0] + (z - dc[1]) * tv[1])
        if not vs:
            continue
        v0, v1 = min(vs) - SIDE, max(vs) + SIDE
        tc = (dc[0] + tv[0] * (v0 + v1) / 2, dc[1] + tv[1] * (v0 + v1) / 2)
        thw = (v1 - v0) / 2
        # the deck's footprint along the rails
        ext = max(abs((x - tc[0]) * tu[0] + (z - tc[1]) * tu[1]) for x, z in deck.convex_hull.exterior.coords)
        flat = ext + END_MARGIN
        # the deck must run clear across the cutting
        corners = [((tc[0] + tu[0] * a + tv[0] * b), (tc[1] + tu[1] * a + tv[1] * b)) for a in (-flat, flat) for b in (-thw, thw)]
        reach = max(abs((x - dc[0]) * du[0] + (z - dc[1]) * du[1]) for x, z in corners) + 2.5
        dhl = max(dhl, reach)
        dhw = max(dhw, half + PARAPET)
        total = flat + DEPTH * RAMP
        trench = rect(tc, tu, total, thw)
        cut = rail_all.intersection(trench)
        tracks = []
        for g in (cut.geoms if hasattr(cut, "geoms") else [cut]):
            if g.geom_type == "LineString" and g.length > 3:
                tracks.append([[round(x, 2), round(z, 2)] for x, z in g.coords])
        slug = (c["name"] or "road").lower().replace(" ", "_").replace("'", "")
        sites.append({
            "id": "br_%s_%d" % (slug, len(sites)), "name": c["name"],
            "deck": {"c": [round(dc[0], 2), round(dc[1], 2)], "u": [round(du[0], 4), round(du[1], 4)], "hl": round(dhl, 2), "hw": round(dhw, 2)},
            "cut": {"c": [round(tc[0], 2), round(tc[1], 2)], "u": [round(tu[0], 4), round(tu[1], 4)], "flat": round(flat, 2), "hl": round(total, 2), "hw": round(thw, 2)},
            "tracks": tracks,
        })
        holes.append(trench)
    # other streets that would cross a cutting's ramps (they must not end up over a hole)
    for s, h in zip(sites, holes):
        bad = sorted({r["n"] for r in roads if len(r["p"]) >= 2 and LineString(r["p"]).intersects(h) and r["n"] != s["name"]})
        if bad:
            print("  note: %s cutting is crossed by %s" % (s["id"], ", ".join(bad)))

    # standalone footbridges: not the pavement of a road bridge. Each is sized from the rails it spans (3 m clear
    # at each side of the outer rails, then a stair at each end) and dropped if a stair would land on a building or a street.
    buildings = [Polygon(b["p"]).buffer(0) for d in chunks.values() for b in d.get("buildings", []) if len(b["p"]) >= 3]
    btree = STRtree(buildings)
    streets = [LineString(r["p"]).buffer(float(r["w"]) * 0.5) for r in roads if r.get("c") in ("main", "collector") and len(r["p"]) >= 2]
    stree = STRtree(streets)
    deck_union = unary_union([rect(s["deck"]["c"], s["deck"]["u"], s["deck"]["hl"], s["deck"]["hw"] + FOOT_BRIDGE_GAP) for s in sites]) if sites else Polygon()
    foot = []
    run = FOOT_HEIGHT * STAIR
    for i, fl in foots:
        if fl.distance(deck_union) < 0.5 or fl.length < 4 or not fl.intersects(area):
            continue
        a_, b_ = fl.coords[0], fl.coords[-1]
        mid0 = ((a_[0] + b_[0]) / 2, (a_[1] + b_[1]) / 2)
        u = unit(b_[0] - a_[0], b_[1] - a_[1])
        near = min(rails, key=lambda r: r.distance(Point(mid0)))
        d0 = near.project(Point(mid0))
        p0, p1 = near.interpolate(max(0.0, d0 - 2.0)), near.interpolate(d0 + 2.0)
        rd = unit(p1.x - p0.x, p1.y - p0.y)   # the line's direction here: a footbridge that cannot stand where the way is may slide along it
        placed = None
        # the way's own axis first, then straight across the rails; slide along the line up to 60 m to find room for the stairs
        shifts = [0.0] + [sg * m for m in (6.0, 12.0, 20.0, 30.0, 40.0, 50.0, 60.0) for sg in (1.0, -1.0)]
        for axis_kind, shift in [(k, sh) for sh in shifts for k in ("way", "across")]:
            if axis_kind == "across":
                u = unit(-rd[1], rd[0])
            else:
                u = unit(b_[0] - a_[0], b_[1] - a_[1])
            mid = (mid0[0] + rd[0] * shift, mid0[1] + rd[1] * shift)
            axis = LineString([(mid[0] - u[0] * 80, mid[1] - u[1] * 80), (mid[0] + u[0] * 80, mid[1] + u[1] * 80)])
            hit = axis.intersection(rail_all)
            ts = [(g.x - mid[0]) * u[0] + (g.y - mid[1]) * u[1] for g in (hit.geoms if hasattr(hit, "geoms") else [hit]) if g.geom_type == "Point"]
            if not ts:
                continue
            lo, hi = min(ts) - 3.0 - run, max(ts) + 3.0 + run
            blocked = False
            for t0, t1 in ((lo, lo + run), (hi - run, hi)):
                stair = LineString([(mid[0] + u[0] * t0, mid[1] + u[1] * t0), (mid[0] + u[0] * t1, mid[1] + u[1] * t1)]).buffer(1.9)
                blocked = blocked or len(btree.query(stair, predicate="intersects")) > 0 or len(stree.query(stair, predicate="intersects")) > 0
            if not blocked:
                placed = (mid, lo, hi)
                break
        if placed is None:
            print("  footbridge near (%.0f, %.0f) dropped: no clear place for its stairs within 60 m" % mid0)
            continue
        mid, lo, hi = placed
        c = (mid[0] + u[0] * (lo + hi) / 2, mid[1] + u[1] * (lo + hi) / 2)
        if any(math.hypot(f["c"][0] - c[0], f["c"][1] - c[1]) < 14 for f in foot):
            continue
        foot.append({"id": "fb_%d" % len(foot), "c": [round(c[0], 2), round(c[1], 2)], "u": [round(u[0], 4), round(u[1], 4)],
                     "hl": round((hi - lo) / 2, 2), "w": 2.6})

    grade = rail_all.difference(unary_union(holes)) if holes else rail_all
    out = {
        "tuning": {"depth": DEPTH, "ramp": RAMP, "way_up": WAY_UP, "foot_height": FOOT_HEIGHT},
        "tracks": [], "platforms": [], "bridges": sites, "foot": foot, "lines": [], "stations": [],
    }
    # the whole of each track, cuttings included, for the trains that run on them (tracks above are cut into pieces at the bridges)
    merged = linemerge(rails)
    for g in (merged.geoms if hasattr(merged, "geoms") else [merged]):
        if g.geom_type == "LineString" and g.length >= 200:
            out["lines"].append([[round(x, 1), round(z, 1)] for x, z in g.simplify(0.6).coords])
    for g in (grade.geoms if hasattr(grade, "geoms") else [grade]):
        if g.geom_type == "LineString" and g.length > 1:
            out["tracks"].append([[round(x, 1), round(z, 1)] for x, z in g.coords])
    for g in platforms:
        out["stations"].append([round(g.centroid.x, 1), round(g.centroid.y, 1)])
        ring = g.simplify(0.3).exterior.coords
        out["platforms"].append([[round(x, 1), round(z, 1)] for x, z in list(ring)[:-1]])
    json.dump(out, open(os.path.join(world, "rails.json"), "w"), separators=(",", ":"))
    print("rails: %d train lines, %d platforms (stations)" % (len(out["lines"]), len(out["stations"])))
    print("rails: %d track pieces, %d platforms, %d road bridges, %d footbridges" % (len(out["tracks"]), len(out["platforms"]), len(sites), len(foot)))
    for s in sites:
        print("  %s deck %.0fx%.0f cut %.0fx%.0f tracks %d at %s" % (s["id"], s["deck"]["hl"] * 2, s["deck"]["hw"] * 2, s["cut"]["hl"] * 2, s["cut"]["hw"] * 2, len(s["tracks"]), s["deck"]["c"]))
    for f in foot:
        print("  %s at %s span %.0f" % (f["id"], f["c"], f["hl"] * 2))


if __name__ == "__main__":
    osm = sys.argv[1]
    main(osm, sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "data", "world", "westridge"))
