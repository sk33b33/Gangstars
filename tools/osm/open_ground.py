#!/usr/bin/env python3
"""Finds the unbuilt ground of the map: land inside the boundary that is not a yard, a street, a pavement or a park/school/car park.
Each map piece gets "wild": a list of rectangles [x0, z0, x1, z1] (whole metres) of such ground, found on a 4 m grid and merged
greedily. The game plants veld scrub, grass and rooikrans on them and lets horses, geese and hadedas live there (design/gdd/fauna_flora.md).
Only adds the "wild" key: nothing else in a piece changes, so house ids stay put. Safe to run again.

Run after tools/osm/build_westridge.py (which calls it):  python3 tools/osm/open_ground.py [world_dir]
"""
import glob
import json
import os
import sys

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon, box
from shapely.ops import unary_union

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CELL = 4.0
BUILDING_MARGIN = 6.0     # a yard and its back fence
ROAD_EXTRA = 2.5          # beyond the road edge and pavement
MIN_CELLS = 2             # a rectangle at least 8 m by 8 m
SOLID_AREAS = ("park", "playground", "pitch", "school", "parking", "retail", "pool", "sports", "rank", "market")


def rail_ground(world):
    """The railway's ground (tracks, platforms, cuttings, footbridges) from rails.json: no scrub or animals there."""
    path = os.path.join(world, "rails.json")
    if not os.path.exists(path):
        return []
    r = json.load(open(path))
    out = [LineString(t).buffer(7.0) for t in r.get("tracks", [])]
    out += [Polygon(p).buffer(3.0) for p in r.get("platforms", []) if len(p) >= 3]
    for b in r.get("bridges", []):
        c, u = b["cut"]["c"], b["cut"]["u"]
        v = (-u[1], u[0])
        out.append(Polygon([(c[0] + u[0] * a + v[0] * w, c[1] + u[1] * a + v[1] * w) for a, w in
                            ((-b["cut"]["hl"], -b["cut"]["hw"]), (b["cut"]["hl"], -b["cut"]["hw"]), (b["cut"]["hl"], b["cut"]["hw"]), (-b["cut"]["hl"], b["cut"]["hw"]))]).buffer(4.0))
    for f in r.get("foot", []):
        c, u = f["c"], f["u"]
        out.append(LineString([(c[0] - u[0] * f["hl"], c[1] - u[1] * f["hl"]), (c[0] + u[0] * f["hl"], c[1] + u[1] * f["hl"])]).buffer(3.0))
    return out


def main(world):
    meta = json.load(open(os.path.join(world, "meta.json")))
    size = float(meta["chunk"])
    n = int(size / CELL)
    chunks = {}
    for f in glob.glob(os.path.join(world, "c_*.json")):
        k = os.path.basename(f)[2:-5].split("_")
        chunks[(int(k[0]), int(k[1]))] = (f, json.load(open(f)))
    boundary = unary_union([Polygon(r["boundary"]).buffer(0) for r in meta["regions"]])
    rail_solids = rail_ground(world)
    shapely.prepare(boundary)
    total = 0
    for (cx, cz), (path, data) in sorted(chunks.items()):
        x0, z0 = cx * size, cz * size
        pad = box(x0 - 20, z0 - 20, x0 + size + 20, z0 + size + 20)
        solids = []
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                other = chunks.get((cx + dx, cz + dz))
                if other is None:
                    continue
                for b in other[1].get("buildings", []):
                    if len(b["p"]) >= 3:
                        solids.append(Polygon(b["p"]).buffer(BUILDING_MARGIN))
                for r in other[1].get("roads", []):
                    if len(r["p"]) >= 2:
                        reach = float(r["w"]) * 0.5 + float(r.get("s", 0.0)) + ROAD_EXTRA
                        solids.append(LineString(r["p"]).buffer(reach))
                for a in other[1].get("areas", []):
                    if a["k"] in SOLID_AREAS and len(a["p"]) >= 3:
                        solids.append(Polygon(a["p"]).buffer(1.0))
        solids += [s for s in rail_solids if s.intersects(pad)]
        solids = [s for s in solids if s.intersects(pad)]
        occ = unary_union(solids) if solids else Polygon()
        shapely.prepare(occ)
        xs = x0 + (np.arange(n) + 0.5) * CELL
        zs = z0 + (np.arange(n) + 0.5) * CELL
        gx, gz = np.meshgrid(xs, zs, indexing="ij")
        free = shapely.contains_xy(boundary, gx, gz) & ~shapely.contains_xy(occ, gx, gz)
        rects = []
        used = np.zeros_like(free)
        for i in range(n):
            for j in range(n):
                if not free[i, j] or used[i, j]:
                    continue
                w = 1
                while i + w < n and free[i + w, j] and not used[i + w, j]:
                    w += 1
                h = 1
                while j + h < n and free[i:i + w, j + h].all() and not used[i:i + w, j + h].any():
                    h += 1
                used[i:i + w, j:j + h] = True
                if w >= MIN_CELLS and h >= MIN_CELLS:
                    rects.append([int(x0 + i * CELL), int(z0 + j * CELL), int(x0 + (i + w) * CELL), int(z0 + (j + h) * CELL)])
        data["wild"] = rects
        total += len(rects)
        json.dump(data, open(path, "w"), separators=(",", ":"))
    print("open ground: %d rectangles in %d pieces" % (total, len(chunks)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "data", "world", "westridge"))
