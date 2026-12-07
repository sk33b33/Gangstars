"""Gives every house in data/world/westridge/ a street address: "st" (the street it faces) and "no" (its number), written into the chunk files.
  python3 tools/osm/number_houses.py [world_dir]        (build_westridge.py runs it after building the map)

OpenStreetMap has almost no house numbers in Westridge and Lentegeur (23 of about 9 700 houses), so the numbers follow the usual South African way:
along each street from the end where it meets the bigger road, odd numbers on the left, even on the right, counting up house by house. Where
OpenStreetMap does give a house its number (a node or outline tagged addr:housenumber), that number wins (OSM_ADDR, from the raw tiles when given).
Only homes are numbered: outlines with a kind ("k": school, shop, church ...) and very large or tiny ones keep no number.
"""
import glob, json, math, os, sys, collections

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REACH = 35.0           # a house further than this from every named street has no address
RANK = {"main": 3, "collector": 2, "street": 1, "lane": 0}


def area(r):
    return abs(sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1] for i in range(len(r)))) / 2


def centroid(r):
    return (sum(p[0] for p in r) / len(r), sum(p[1] for p in r) / len(r))


def key(p):
    return (round(p[0] * 2), round(p[1] * 2))


def chains(pieces):
    """Joins a street's pieces (polylines) end to end into as few long polylines as it can."""
    ends = collections.defaultdict(list)
    for i, pts in enumerate(pieces):
        ends[key(pts[0])].append(i)
        ends[key(pts[-1])].append(i)
    used = set()
    out = []

    def grow(line):
        while True:
            nxt = [i for i in ends[key(line[-1])] if i not in used]
            if not nxt:
                return line
            i = nxt[0]
            used.add(i)
            pts = pieces[i]
            line = line + (pts[1:] if key(pts[0]) == key(line[-1]) else list(reversed(pts))[1:])
    # start at dead ends first (degree 1), so a street is one line from end to end
    order = sorted(range(len(pieces)), key=lambda i: (min(len(ends[key(pieces[i][0])]), len(ends[key(pieces[i][-1])])), i))
    for i in order:
        if i in used:
            continue
        used.add(i)
        pts = pieces[i]
        if len(ends[key(pts[0])]) == 1 or len(ends[key(pts[-1])]) != 1:
            line = grow(list(pts))
            line = list(reversed(grow(list(reversed(line)))))
        else:
            line = grow(list(reversed(pts)))
            line = list(reversed(grow(list(reversed(line)))))
        out.append(line)
    return out


def project(p, line):
    """(distance, arc length along the line, side: +1 left / -1 right of its direction) of the nearest point."""
    best = (1e9, 0.0, 1)
    s0 = 0.0
    for a, b in zip(line, line[1:]):
        dx, dz = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dz)
        if L < 1e-6:
            continue
        t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (L * L)))
        q = (a[0] + dx * t, a[1] + dz * t)
        d = math.hypot(p[0] - q[0], p[1] - q[1])
        if d < best[0]:
            cross = dx * (p[1] - a[1]) - dz * (p[0] - a[0])   # x east, z south: cross < 0 is the left of the direction of travel
            best = (d, s0 + L * t, 1 if cross < 0 else -1)
        s0 += L
    return best


def main(world=os.path.join(ROOT, "data/world/westridge"), osm_addr=None):
    files = sorted(glob.glob(os.path.join(world, "c_*.json")))
    chunks = {f: json.load(open(f)) for f in files}
    pieces = collections.defaultdict(list)    # street name -> [polyline]
    rank_at = {}                              # rounded point -> best class rank of the roads that touch it
    for d in chunks.values():
        for r in d["roads"]:
            if r["c"] == "path":
                continue
            for p in (r["p"][0], r["p"][-1]):
                rank_at[key(p)] = max(rank_at.get(key(p), -1), RANK.get(r["c"], 0))
            if r["n"]:
                pieces[r["n"]].append([tuple(p) for p in r["p"]])
    lines = {}   # street -> [polyline], each running from its end at the biggest road
    for name, ps in pieces.items():
        out = []
        for line in chains(ps):
            # count from the end that meets the bigger road (then the west, then the north end)
            a, b = line[0], line[-1]
            ka, kb = (rank_at.get(key(a), 0), -a[0], -a[1]), (rank_at.get(key(b), 0), -b[0], -b[1])
            out.append(line if ka >= kb else list(reversed(line)))
        out.sort(key=lambda l: -sum(math.hypot(q[0] - p[0], q[1] - p[1]) for p, q in zip(l, l[1:])))
        lines[name] = out
    # a coarse grid of the street lines, to find each house's nearest street quickly
    grid = collections.defaultdict(set)
    for name, ls in lines.items():
        for line in ls:
            for p in line:
                grid[(int(p[0] // 50), int(p[1] // 50))].add(name)
    homes = collections.defaultdict(list)   # (street, chain index, side) -> [(arc length, chunk file, index)]
    for f, d in chunks.items():
        for i, b in enumerate(d["buildings"]):
            b.pop("no", None)
            b.pop("st", None)
            if b.get("k") or not (25.0 <= area(b["p"]) <= 600.0):
                continue
            c = centroid(b["p"])
            gx, gz = int(c[0] // 50), int(c[1] // 50)
            near = set()
            for dx in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    near |= grid.get((gx + dx, gz + dz), set())
            best = None
            for name in near:
                for ci, line in enumerate(lines[name]):
                    dist, s, side = project(c, line)
                    if best is None or dist < best[0]:
                        best = (dist, name, ci, s, side)
            if best is None or best[0] > REACH:
                continue
            homes[(best[1], best[2], best[4])].append((best[3], f, i))
    numbered = 0
    for (name, ci, side), hs in homes.items():
        hs.sort()
        start = 1 if side > 0 else 2
        offset = 0
        for chain in range(ci):   # a street in more than one piece keeps counting where the longer piece left off
            offset += len(homes.get((name, chain, side), []))
        for k, (_s, f, i) in enumerate(hs):
            b = chunks[f]["buildings"][i]
            b["st"] = name
            b["no"] = start + 2 * (k + offset)
            numbered += 1
    real = 0
    if osm_addr:
        for x, z, number, street in json.load(open(osm_addr)):
            if not str(number).isdigit():
                continue
            for d in chunks.values():
                for b in d["buildings"]:
                    if abs(centroid(b["p"])[0] - x) < 30 and abs(centroid(b["p"])[1] - z) < 30 and inside((x, z), b["p"]):
                        st = street or b.get("st", "")
                        for d2 in chunks.values():   # a counted number that clashes with the real one goes (the real one wins)
                            for o in d2["buildings"]:
                                if o is not b and o.get("st") == st and o.get("no") == int(number):
                                    o.pop("no", None)
                                    o.pop("st", None)
                        b["no"] = int(number)
                        if st:
                            b["st"] = st
                        real += 1
    for f, d in chunks.items():
        json.dump(d, open(f, "w"), separators=(",", ":"))
    print("numbered", numbered, "homes on", len({k[0] for k in homes}), "streets; from OpenStreetMap", real)
    return numbered


def inside(p, r):
    x, z = p; hit = False
    for i in range(len(r)):
        (x1, z1), (x2, z2) = r[i], r[(i + 1) % len(r)]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1) + x1:
            hit = not hit
    return hit


if __name__ == "__main__":
    main(*(sys.argv[1:2] or [os.path.join(ROOT, "data/world/westridge")]), osm_addr=(sys.argv[2] if len(sys.argv) > 2 else None))
