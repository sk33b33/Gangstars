class_name FaunaPlan
extends RefCounted
## Where the animals of one map piece live (design/gdd/fauna_flora.md). Pure data and geometry: no nodes, so it is unit-tested.
## The plan is deterministic: the same piece always gets the same animals in the same places (seeded from the piece key).
## An animal is {id, species, at: Vector2, colour: Color, home: Vector2, range: float, yaw: float}; it is never planned inside a
## building or on a road, and it only wanders to spots that are clear the same way (see `Ground`).

const AREA_SAMPLE_TRIES := 14
const BUILDING_MARGIN := 0.8
const ROAD_MARGIN := 1.2
const MIN_AREA := 120.0

static var _table: Dictionary = {}


static func table() -> Dictionary:
	if _table.is_empty():
		var d: Variant = DataFiles.load_json("res://data/world/fauna.json")
		_table = d if d is Dictionary else {}
	return _table


## Buildings and roads of a piece and its neighbours, for "is this spot free?" questions.
class Ground extends RefCounted:
	var rings: Array = []         # PackedVector2Array
	var boxes: Array = []         # Rect2 of each ring, grown by the margin
	var lines: Array = []         # PackedVector2Array street centre lines (not footpaths)
	var halves: Array = []        # half width of each street
	var line_boxes: Array = []    # Rect2 of each line, grown by its reach

	func add_building(ring: PackedVector2Array) -> void:
		if ring.size() < 3:
			return
		rings.append(ring)
		boxes.append(RealChunkBuilder.ring_box(ring).grow(FaunaPlan.BUILDING_MARGIN))

	func add_road(line: PackedVector2Array, half_width: float) -> void:
		if line.size() < 2:
			return
		lines.append(line)
		halves.append(half_width)
		line_boxes.append(RealChunkBuilder.ring_box(line).grow(half_width + FaunaPlan.ROAD_MARGIN))

	## True when `p` is outside every building and off every street (pavements and yards are fine).
	func is_clear(p: Vector2) -> bool:
		for i in rings.size():
			if (boxes[i] as Rect2).has_point(p) and (RealChunkBuilder.point_in_ring(p, rings[i]) or RealChunkBuilder._distance_to_ring(p, rings[i]) < FaunaPlan.BUILDING_MARGIN):
				return false
		for i in lines.size():
			if (line_boxes[i] as Rect2).has_point(p) and RealChunkBuilder._distance_to_lines(p, [lines[i]]) < float(halves[i]) + FaunaPlan.ROAD_MARGIN:
				return false
		return true

	## True when the straight walk a to b stays clear (checked every 1.5 m).
	func walk_clear(a: Vector2, b: Vector2) -> bool:
		var n := maxi(1, ceili(a.distance_to(b) / 1.5))
		for k in range(1, n + 1):
			if not is_clear(a.lerp(b, float(k) / n)):
				return false
		return true


## The ground of piece `key` from the world data (the piece and its eight neighbours).
static func ground_of(data: RealDistrictData, key: Vector2i) -> Ground:
	var g := Ground.new()
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := key + Vector2i(dx, dz)
			if not data.has_chunk(k):
				continue
			for ring: PackedVector2Array in data.outlines(k):
				g.add_building(ring)
			for s: Dictionary in data.road_strips(k):
				if float(s.half) > 0.0:
					g.add_road(s.line, float(s.half))
	return g


static func ring_area(ring: PackedVector2Array) -> float:
	var a := 0.0
	for i in ring.size():
		var p := ring[i]
		var q := ring[(i + 1) % ring.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


## Number of animals a ground of `area` m2 holds at `per_1000` animals per 1000 m2: the whole part, plus one more by chance for the rest.
static func count_for(area: float, per_1000: float, density: float, cap: int, roll: float) -> int:
	var exact := area / 1000.0 * per_1000 * density
	var n := floori(exact)
	if roll < exact - n:
		n += 1
	return mini(n, cap)


## The animals of one piece. `chunk` is the piece's data ({areas, buildings, roads}); `density` scales every count (0.5 on the phone).
static func plan(key: Vector2i, chunk: Dictionary, ground: Ground, density: float) -> Array:
	var t := table()
	if t.is_empty():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 7919 + 13, key.y * 104729 + 7))
	var out: Array = []
	var cap := int(t.get("max_per_area", 6))
	var habitats: Dictionary = t.habitats
	for a: Dictionary in chunk.get("areas", []):
		var kind := str(a.k)
		if not habitats.has(kind):
			continue
		var ring := RealChunkBuilder._line(a.p)
		if ring.size() < 3:
			continue
		var area := ring_area(ring)
		if area < MIN_AREA:
			continue
		var box := RealChunkBuilder.ring_box(ring)
		for entry: Array in habitats[kind]:
			var n := count_for(area, float(entry[1]), density, cap, rng.randf())
			for i in n:
				var at := _sample(ring, box, ground, rng)
				if at.x != INF:
					out.append(_animal(key, out.size(), str(entry[0]), at, rng))
	_add_home_animals(key, chunk, ground, density, rng, out)
	return out


static func _sample(ring: PackedVector2Array, box: Rect2, ground: Ground, rng: RandomNumberGenerator) -> Vector2:
	for k in AREA_SAMPLE_TRIES:
		var p := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
		if RealChunkBuilder.point_in_ring(p, ring) and ground.is_clear(p):
			return p
	return Vector2(INF, INF)


## Cats, hens (with the odd rooster) and pigeons round the houses: a spot a few metres from a home with a street address.
static func _add_home_animals(key: Vector2i, chunk: Dictionary, ground: Ground, density: float, rng: RandomNumberGenerator, out: Array) -> void:
	var chances: Dictionary = table().get("home_chance", {})
	for b: Dictionary in chunk.get("buildings", []):
		if not b.has("no"):
			continue
		var roll := rng.randf()
		var acc := 0.0
		for species: String in chances:
			acc += float(chances[species]) * density
			if roll < acc:
				var ring := RealChunkBuilder._line(b.p)
				var centre := RealChunkBuilder.ring_box(ring).get_center()
				for tries in 6:
					var at := centre + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(5.0, 9.0)
					if ground.is_clear(at):
						out.append(_animal(key, out.size(), species, at, rng))
						break
				break


static func _animal(key: Vector2i, n: int, species: String, at: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var sp: Dictionary = table().species[species]
	var colours: Array = sp.colours
	return {
		"id": "fa_%d_%d_%d" % [key.x, key.y, n],
		"species": species,
		"at": at,
		"home": at,
		"range": float(sp.range),
		"colour": Color(str(colours[rng.randi() % colours.size()])),
		"yaw": rng.randf() * TAU,
	}
