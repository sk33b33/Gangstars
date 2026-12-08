class_name TrainPlan
extends RefCounted
## The rules of the trains that run on the real railway, with no scene in them so they can be tested on their own:
## where along a track a point is, where a train stands at a distance along it, how deep the cutting is under it, and
## where a new train starts. Tuning: data/world/trains.json. Design: design/gdd/trains.md.

const DATA_PATH := "res://data/world/trains.json"

static var _table: Dictionary = {}


static func table() -> Dictionary:
	if _table.is_empty():
		var d: Variant = DataFiles.load_json(DATA_PATH)
		_table = d if d is Dictionary else {"speed": [14.0, 20.0], "cars": [4, 7], "car_length": 19.5, "car_gap": 0.9, "gap_seconds": [40.0, 100.0],
			"first_after": 8.0, "spawn_range": [250.0, 450.0], "keep_range": 600.0, "max_line_distance": 380.0, "max_trains": 2, "horn_range": 160.0,
			"station_slow_speed": 6.0, "station_range": 70.0, "station_off_line": 35.0, "rumble_range": 300.0}
	return _table


## Running distance at each point of a track (first is 0, last is its length).
static func lengths(line: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var total := 0.0
	for i in line.size():
		if i > 0:
			total += line[i].distance_to(line[i - 1])
		out.append(total)
	return out


## The point `s` metres along the track and the direction it runs there ([position, unit tangent]); `s` is clamped to the track.
static func at(line: PackedVector2Array, lens: PackedFloat32Array, s: float) -> Array:
	var total := lens[lens.size() - 1]
	s = clampf(s, 0.0, total)
	var i := 1
	while i < lens.size() - 1 and lens[i] < s:
		i += 1
	var a := line[i - 1]
	var b := line[i]
	var seg := lens[i] - lens[i - 1]
	var t := 0.0 if seg <= 0.0001 else (s - lens[i - 1]) / seg
	return [a.lerp(b, t), (b - a).normalized() if seg > 0.0001 else Vector2.RIGHT]


## How far along the track the point nearest to `p` is, and how far `p` is from it: [s, distance].
static func nearest(line: PackedVector2Array, lens: PackedFloat32Array, p: Vector2) -> Array:
	var best_d := INF
	var best_s := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var ab := line[i + 1] - a
		var l2 := ab.length_squared()
		var t := 0.0 if l2 < 0.0001 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_s = lens[i] + sqrt(l2) * t
	return [best_s, best_d]


## How deep below the street the track lies at `p`: the cutting under a road bridge (sites from RealBridges.parse), else 0.
static func depth(sites: Array, p: Vector2, tuning: Dictionary) -> float:
	var out := 0.0
	for s: Dictionary in sites:
		var d: Vector2 = p - (s.cc as Vector2)
		var along: float = d.dot(s.cu)
		var across: float = d.dot(Vector2(-s.cu.y, s.cu.x))
		if absf(along) <= float(s.chl) and absf(across) <= float(s.chw):
			out = maxf(out, RealBridges.depth_at(s, p, float(tuning.get("depth", 5.2)), float(tuning.get("ramp", 11.0))))
	return out


## Where a new train starts for a player at `at`: {line, s, dir} on the nearest track that passes within max_line_distance, starting
## spawn_range metres (random) from the player along it and running towards (and past) the player; {} if no track is near.
static func pick(lines: Array, lens: Array, at: Vector2, rng: RandomNumberGenerator, taken: Array = []) -> Dictionary:
	var t := table()
	var best := -1
	var best_d := INF
	var best_s := 0.0
	for i in lines.size():
		var n := nearest(lines[i], lens[i], at)
		if float(n[1]) < best_d and float(n[1]) <= float(t.max_line_distance) and not taken.has(i):
			best = i
			best_d = float(n[1])
			best_s = float(n[0])
	if best < 0:
		return {}
	var total: float = lens[best][(lens[best] as PackedFloat32Array).size() - 1]
	var back := rng.randf_range(float(t.spawn_range[0]), float(t.spawn_range[1]))
	var dir := 1.0 if rng.randi() % 2 == 0 else -1.0
	var start := best_s - dir * back   # the train comes from `back` metres behind the player's nearest point and runs towards it
	if start < 0.0 or start > total:
		dir = -dir
		start = clampf(best_s - dir * back, 0.0, total)
	return {"line": best, "s": start, "dir": dir}


## The target speed for a train at `p`: slows down through a station (a platform within station_off_line of the track and station_range of the train).
static func target_speed(cruise: float, stations: PackedVector2Array, line: PackedVector2Array, lens: PackedFloat32Array, p: Vector2) -> float:
	var t := table()
	for st in stations:
		if st.distance_to(p) < float(t.station_range) and float(nearest(line, lens, st)[1]) < float(t.station_off_line):
			return minf(cruise, float(t.station_slow_speed))
	return cruise
