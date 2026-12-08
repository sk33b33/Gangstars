class_name RealCarParkDecor
extends RefCounted
## Car parks and taxi ranks of the real map (OpenStreetMap amenity=parking, amenity=taxi): rows of painted bays laid out
## along the lot's long side, back to back with a driving aisle between each pair of rows, some bays taken by parked cars
## (minibus taxis at a rank), and lamp posts at the ends of the aisles. Bays are planned from the data
## (RealDistrictData.car_parks) so the navigation walks round the parked cars. Design: design/gdd/real_world.md ("Car parks").

const BAY_WIDTH := 2.6
const BAY_DEPTH := 5.0
const AISLE := 6.5
const RANK_BAY_WIDTH := 3.0       # a minibus taxi is wider and longer
const RANK_BAY_DEPTH := 6.2
const EDGE_GAP := 1.0             # bays keep this far inside the lot's outline
const LINE_WIDTH := 0.12
const MAX_CARS := 8               # parked cars in one lot (each is a few meshes): the rest of the bays stand empty
const MAX_BAYS := 160
const CAR_SHARE := 0.45           # about this share of the bays has a car (up to MAX_CARS)
const LAMP_EVERY := 30.0
const LOT_CARS := ["hatch", "sedan", "sedan", "skoro", "hatch", "bakkie"]
const CAR_COLOURS := ["#c8392f", "#f1eee8", "#2b6fb5", "#3d3d42", "#b7b9bd", "#2f8a4a", "#e0b02a", "#f1eee8", "#b7b9bd"]


## The bays of one lot: [{at, dir (from the aisle into the bay: the car's nose), w, d, car: "" or a model, colour}],
## and lamps: [Vector2]. `rings`: building outlines near it; `strips`: road strips near it; `lanes`: walk-out lanes.
static func plan(ring: PackedVector2Array, kind: String, rings: Array, strips: Array, lanes: Array) -> Dictionary:
	var out := {"bays": [], "lamps": []}
	if ring.size() < 3:
		return out
	var rect := RealChunkBuilder.min_rect(ring)
	var u: Vector2 = rect.u
	var v: Vector2 = rect.v
	var half: Vector2 = rect.half
	var c: Vector2 = rect.c
	var rank := kind == "rank"
	var bw := RANK_BAY_WIDTH if rank else BAY_WIDTH
	var bd := RANK_BAY_DEPTH if rank else BAY_DEPTH
	var period := bd * 2.0 + AISLE   # bay row, aisle, bay row ... (the next pair's back row meets this one's: back to back)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(ring[0].x * 10.0), roundi(ring[0].y * 10.0)))
	var box := RealChunkBuilder.ring_box(ring).grow(4.0)
	var near_rings: Array = rings.filter(func(r): return RealChunkBuilder.ring_box(r).intersects(box))
	var near_strips: Array = strips.filter(func(s): return (s.box as Rect2).intersects(box))
	var y := -half.y + EDGE_GAP
	var pairs: Array = []
	while y + period - AISLE * 0.5 <= half.y - EDGE_GAP + 0.01:
		pairs.append(y)
		y += period
	if pairs.is_empty() and half.y * 2.0 >= bd + AISLE * 0.5 + EDGE_GAP * 2.0:   # a narrow lot: one row along an aisle
		pairs.append(-half.y + EDGE_GAP)
	var taken := 0
	for row_start: float in pairs:
		var aisle_mid := row_start + bd + AISLE * 0.5
		for side: float in [-1.0, 1.0]:
			var row_mid := aisle_mid + side * (AISLE * 0.5 + bd * 0.5)   # the bays' middle line
			if absf(row_mid) + bd * 0.5 > half.y - EDGE_GAP + 0.01:
				continue
			var nose := v * side   # from the aisle into the bay
			var x := -half.x + EDGE_GAP + bw * 0.5
			while x <= half.x - EDGE_GAP - bw * 0.5 and out.bays.size() < MAX_BAYS:
				var at := c + u * x + v * row_mid
				var bay := RealYards.obstacle_box(at, nose, Vector2(bd * 0.5, bw * 0.5))
				if _bay_ok(bay, ring, near_rings, near_strips, lanes):
					var car := ""
					if taken < MAX_CARS and rng.randf() < CAR_SHARE:
						car = "taxi" if rank else LOT_CARS[rng.randi() % LOT_CARS.size()]
						taken += 1
					out.bays.append({"at": at, "dir": nose, "w": bw, "d": bd, "car": car, "colour": CAR_COLOURS[rng.randi() % CAR_COLOURS.size()]})
				x += bw
		var lx := -half.x + EDGE_GAP
		while lx <= half.x - EDGE_GAP:   # lamp posts down the aisle's middle
			var p := c + u * lx + v * aisle_mid
			if RealChunkBuilder.point_in_ring(p, ring) and _point_clear(p, near_rings, near_strips):
				out.lamps.append(p)
			lx += LAMP_EVERY
	return out


static func _bay_ok(bay: PackedVector2Array, ring: PackedVector2Array, rings: Array, strips: Array, lanes: Array) -> bool:
	for p in bay:
		if not RealChunkBuilder.point_in_ring(p, ring):
			return false
	if not RealYards.box_clear(bay, PackedVector2Array(), rings, lanes):
		return false
	for k in 4:
		if not RealYards._clear_of_streets(bay[k], bay[(k + 1) % 4], strips):
			return false
	return true


static func _point_clear(p: Vector2, rings: Array, strips: Array) -> bool:
	for r: PackedVector2Array in rings:
		if RealChunkBuilder.point_in_ring(p, r) or RealChunkBuilder._distance_to_ring(p, r) < 1.0:
			return false
	return RealYards._clear_of_streets(p, p + Vector2(0.01, 0), strips)


## The parked cars to walk round: one box per taken bay.
static func obstacles(lot: Dictionary) -> Array:
	var out: Array = []
	for b: Dictionary in lot.get("bays", []):
		if str(b.car) != "":
			out.append(_car_box(b))
	return out


static func _car_box(b: Dictionary) -> PackedVector2Array:
	var big := str(b.car) == "taxi"
	return RealYards.obstacle_box(b.at, b.dir, Vector2((5.4 if big else RealYards.CAR_LENGTH) * 0.5, (1.95 if big else RealYards.CAR_WIDTH) * 0.5))


# ------------------------------------------------------------------ drawing

static func draw(lots: Array, root: Node3D, surfaces: Dictionary, materials: Dictionary, collision: PackedVector3Array) -> void:
	var paint := RealStreetDecor._flat("paint", RealStreetDecor.PAINT, surfaces, materials)
	for lot: Dictionary in lots:
		for b: Dictionary in lot.bays:
			var at: Vector2 = b.at
			var d: Vector2 = b.dir
			var side := RealStreetDecor.left_of(d)
			var w := float(b.w)
			var depth := float(b.d)
			for s: float in [-0.5, 0.5]:   # the two side lines of the bay, from the aisle to its back
				var a := at + side * w * s - d * depth * 0.5
				RealChunkBuilder.strip(paint, PackedVector2Array([a, a + d * depth]), LINE_WIDTH, RealChunkBuilder.Y_PAINT)
			if str(b.car) != "":
				_car(b, root, collision)
				RealStreetDecor.decal(RealStreetDecor._decal_tool("oil_stain", surfaces, materials), at + d * 0.6, d, 0.9, 0.9, RealStreetDecor.Y_GROUND_DECAL + 0.002)
		for p: Vector2 in lot.lamps:
			_lamp(p, surfaces, materials)


static func _car(b: Dictionary, root: Node3D, collision: PackedVector3Array) -> void:
	var at: Vector2 = b.at
	var d: Vector2 = b.dir
	var model := str(b.car)
	var pivot := VehicleLibrary.build(root, model, Color(str(b.colour)) if model != "taxi" else Color.WHITE, Vector3(at.x, 0.0, at.y), atan2(-d.y, d.x))
	for gi in pivot.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = 160.0
	var box := _car_box(b)
	for k in 4:
		var a := RealChunkBuilder._v(box[k], 0.0)
		var c := RealChunkBuilder._v(box[(k + 1) % 4], 0.0)
		collision.append_array([a, a + Vector3.UP * 1.4, c + Vector3.UP * 1.4, a, c + Vector3.UP * 1.4, c])


static func _lamp(p: Vector2, surfaces: Dictionary, materials: Dictionary) -> void:
	var steel := RealChunkBuilder._tool("steel", surfaces, materials, PixelMaterials.flat(Color("#7d828c")))
	var lamp := RealChunkBuilder._tool("lamp", surfaces, materials, PixelMaterials.lamp())
	var pole := Vector3(p.x, 0.0, p.y)
	RealChunkBuilder._box(steel, pole + Vector3(0, 3.5, 0), Vector3(0.16, 7.0, 0.16))
	RealChunkBuilder._box(steel, pole + Vector3(0, 6.95, 0), Vector3(1.6, 0.1, 0.12))
	for s: float in [-0.7, 0.7]:
		RealChunkBuilder._box(lamp, pole + Vector3(s, 6.85, 0), Vector3(0.45, 0.12, 0.3))
