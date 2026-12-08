class_name RealParkDecor
extends RefCounted
## Public places of the real Westridge: palisade fences round the school grounds with gates on the
## street side, trees and benches in the parks, swings, a slide and a roundabout in the playgrounds,
## soccer goals on the pitches, fruit stalls by the zebra crossings near shops and schools, and a
## snoek bakkie by the shopping centre. Fences and stalls are planned from the data
## (RealDistrictData.school_fences / stalls) so the navigation walks round them.
## Design: design/gdd/real_world.md ("Public places").

const SCHOOL_FENCE_HEIGHT := 2.1
const SCHOOL_PIECE := 20.0          # perimeter cut into pieces of at most this (a blocked piece is left out alone)
const SCHOOL_GATES := 2
const SCHOOL_GATE_WIDTH := 5.0
const PARK_TREE_SPACING := 9.0
const PARK_LOOP_RADIUS := 6.0       # the paved loop path in a park, and how many points make it round
const PARK_LOOP_POINTS := 20
const SCHOOL_COURTS := 2
const COURT_HALF := Vector2(14.0, 7.5)   # a netball court is 30.5 x 15.25 m
const PARK_TREE_CLEAR := 2.5        # from paths and buildings
const STALL_HALF := Vector2(0.95, 0.45)
const STALL_FROM_CROSSING := 4.5
const SNOEK_HALF := Vector2(2.5, 1.0)


## The palisade pieces ([a, b]) round a school's grounds, with SCHOOL_GATES gates on the sides nearest
## a street. Pieces that would cross a building, a pavement or another home's way out are left out.
static func school_fence(area: PackedVector2Array, rings: Array, strips: Array, lanes: Array) -> Array:
	var pieces: Array = []
	var n := area.size()
	for i in n:
		var a := area[i]
		var b := area[(i + 1) % n]
		var length := a.distance_to(b)
		var count := maxi(1, ceili(length / SCHOOL_PIECE))
		for k in count:
			pieces.append([a.lerp(b, float(k) / count), a.lerp(b, float(k + 1) / count)])
	# Gates: the pieces nearest a street (by their middle), at least 30 m apart.
	var by_road: Array = []
	for i in pieces.size():
		var m: Vector2 = ((pieces[i][0] as Vector2) + (pieces[i][1] as Vector2)) * 0.5
		var d := INF
		for s: Dictionary in strips:
			if float(s.get("half", 0.0)) > 0.0:
				d = minf(d, RealChunkBuilder._distance_to_lines(m, [s.line]) - float(s.half))
		by_road.append([d, i])
	by_road.sort_custom(func(x, y): return x[0] < y[0])
	var gates: Array = []
	for e: Array in by_road:
		if gates.size() >= SCHOOL_GATES:
			break
		var m: Vector2 = ((pieces[e[1]][0] as Vector2) + (pieces[e[1]][1] as Vector2)) * 0.5
		if gates.all(func(g): return (g as Vector2).distance_to(m) > 30.0) and (pieces[e[1]][0] as Vector2).distance_to(pieces[e[1]][1]) > SCHOOL_GATE_WIDTH + 1.0:
			gates.append(m)
	var out: Array = []
	for piece: Array in pieces:
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var m := (a + b) * 0.5
		var parts: Array = [[a, b]]
		if gates.any(func(g): return (g as Vector2).distance_to(m) < 0.01):
			var dir := (b - a).normalized()
			parts = [[a, m - dir * SCHOOL_GATE_WIDTH * 0.5], [m + dir * SCHOOL_GATE_WIDTH * 0.5, b]]
		for part: Array in parts:
			if RealYards._clear_of_streets(part[0], part[1], strips) and RealYards._segment_ok(part[0], part[1], PackedVector2Array(), rings, lanes):
				out.append(part)
	return out


## Fruit stalls beside the zebra crossings near shops and schools (left verge, a few metres along),
## and one snoek bakkie: [{kind: "fruit"|"snoek", at, dir (along the road), out (towards the verge)}].
static func stalls(crossings: Array, rings: Array, lanes: Array) -> Array:
	var out: Array = []
	for c: Dictionary in crossings:
		var d: Vector2 = c.dir
		var left := RealStreetDecor.left_of(d)
		var at: Vector2 = c.at + d * STALL_FROM_CROSSING + left * (float(c.w) * 0.5 + RealChunkBuilder.KERB_WIDTH + 1.0)
		var box := RealYards.obstacle_box(at, d, STALL_HALF)
		if RealYards.box_clear(box, PackedVector2Array(), rings, lanes):
			out.append({"kind": "fruit", "at": at, "dir": d, "out": left})
		if str(c.get("kind", "")) == "retail":   # the snoek bakkie parks on the verge on the other side
			var bakkie_at: Vector2 = c.at - d * 9.0 + left * (float(c.w) * 0.5 + RealChunkBuilder.KERB_WIDTH + 1.4)
			var bakkie_box := RealYards.obstacle_box(bakkie_at, d, SNOEK_HALF)
			if RealYards.box_clear(bakkie_box, PackedVector2Array(), rings, lanes):
				out.append({"kind": "snoek", "at": bakkie_at, "dir": d, "out": left})
	return out


## The outline a stall takes up (the navigation walks round it).
static func stall_box(s: Dictionary) -> PackedVector2Array:
	return RealYards.obstacle_box(s.at, s.dir, SNOEK_HALF if s.kind == "snoek" else STALL_HALF)


# ------------------------------------------------------------------ drawing

static func draw_school_fence(pieces: Array, surfaces: Dictionary, materials: Dictionary, collision: PackedVector3Array) -> void:
	var fence := RealChunkBuilder._tool("fence_palisade", surfaces, materials, PixelMaterials.panel("fence_palisade", Color.WHITE, true))
	var steel := RealStreetDecor._flat("steel", RealLandmarks.STEEL, surfaces, materials)
	for piece: Array in pieces:
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		RealChunkBuilder._fence_panel(fence, a, b, 0.0, SCHOOL_FENCE_HEIGHT, 2.0)
		for p: Vector2 in [a, b]:
			RealLandmarks._obox(steel, p, (b - a).normalized(), Vector2(0.06, 0.06), 0.0, SCHOOL_FENCE_HEIGHT + 0.1)
		var a0 := RealChunkBuilder._v(a, 0.0)
		var b0 := RealChunkBuilder._v(b, 0.0)
		var up := Vector3.UP * SCHOOL_FENCE_HEIGHT
		collision.append_array([a0, a0 + up, b0 + up, a0, b0 + up, b0])


static func draw_stalls(list: Array, root: Node3D, surfaces: Dictionary, materials: Dictionary, props: Dictionary, collision: PackedVector3Array) -> void:
	for s: Dictionary in list:
		var at: Vector2 = s.at
		var d: Vector2 = s.dir
		if s.kind == "snoek":
			_snoek_bakkie(s, root, surfaces, materials, collision)
			continue
		var wood := RealStreetDecor._flat("stall_wood", "#8c6044", surfaces, materials)
		RealLandmarks._obox(wood, at, d, STALL_HALF, 0.75, 0.85)
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				RealLandmarks._obox(wood, at + d * su * (STALL_HALF.x - 0.08) + (s.out as Vector2) * sv * (STALL_HALF.y - 0.08), d, Vector2(0.04, 0.04), 0.0, 0.75)
		var fruit_colours := ["#f08a24", "#3f9a3a", "#d6403e", "#f2d23a"]
		for k in 4:
			var spot := at + d * (-0.65 + k * 0.43)
			RealLandmarks._obox(RealStreetDecor._flat("fruit_" + fruit_colours[k], fruit_colours[k], surfaces, materials), spot, d, Vector2(0.18, 0.28), 0.85, 1.02)
		RealLandmarks._obox(RealStreetDecor._flat("steel", RealLandmarks.STEEL, surfaces, materials), at - (s.out as Vector2) * 0.3, d, Vector2(0.03, 0.03), 0.0, 2.2)
		var awning := RealChunkBuilder._tool("awning", surfaces, materials, PixelMaterials.panel("awning_stripes"))
		RealStreetDecor.decal(awning, at, d, 1.4, 2.2, 2.2)
		RealStreetDecor.add_prop(props, "crate_stack", at + (s.out as Vector2) * 1.2 - d * 1.2, 0.0)
		RealStreetDecor.add_prop(props, "plastic_chair", at + (s.out as Vector2) * 1.2 + d * 1.3, PI)
		var box := RealYards.obstacle_box(at, d, STALL_HALF)
		for k in 4:
			var a := RealChunkBuilder._v(box[k], 0.0)
			var b := RealChunkBuilder._v(box[(k + 1) % 4], 0.0)
			collision.append_array([a, a + Vector3.UP, b + Vector3.UP, a, b + Vector3.UP, b])


## Trees and benches in parks, play equipment in playgrounds, goals on pitches.
static func draw_areas(areas: Array, strips: Array, rings: Array, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	for a: Dictionary in areas:
		var ring := RealChunkBuilder._line(a.p)
		if ring.size() < 3:
			continue
		var kind := str(a.k)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(roundi(ring[0].x * 10.0), roundi(ring[0].y * 10.0)))
		match kind:
			"park":
				_park(ring, strips, rings, rng, surfaces, materials, props)
			"playground":
				_playground(ring, strips, rings, rng, surfaces, materials, props)
			"pitch":
				_goals(ring, surfaces, materials)
			"dunes":
				_dunes(ring, strips, rings, rng, props)
			"wet", "veld", "wood":
				_wild_ground(kind, ring, strips, rings, rng, props)
			"school":
				_school_grounds(ring, strips, rings, rng, surfaces, materials, props)


static func _park(ring: PackedVector2Array, strips: Array, rings: Array, rng: RandomNumberGenerator, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	var box := RealChunkBuilder.ring_box(ring)
	var near_strips: Array = strips.filter(func(s): return (s.box as Rect2).intersects(box.grow(5.0)))
	var near_rings: Array = rings.filter(func(r): return RealChunkBuilder.ring_box(r).intersects(box.grow(5.0)))
	var x := box.position.x + PARK_TREE_SPACING * 0.5
	while x < box.end.x:
		var y := box.position.y + PARK_TREE_SPACING * 0.5
		while y < box.end.y:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			if RealChunkBuilder.point_in_ring(p, ring) and rng.randf() < 0.75 and _clear(p, near_strips, near_rings) and p.distance_to(box.get_center()) > PARK_LOOP_RADIUS + 3.5:
				var roll := rng.randi() % 8
				var tree := RealStreetDecor.vary_tree("tree_c" if roll < 2 else ("palm" if roll == 2 else ("tree_a" if roll < 5 else "tree_b")), p)
				RealStreetDecor.add_prop(props, tree, p, rng.randf() * TAU, rng.randf_range(0.8, 1.25))
			y += PARK_TREE_SPACING
		x += PARK_TREE_SPACING
	_undergrowth(ring, box, near_strips, near_rings, rng, props, 6.0, 0.6, ["bush", "bush_pink", "bush_yellow", "bush_white", "flowers_pink", "flowers_yellow", "flowers_purple", "grass_green", "grass_green", "agave", "strelitzia", "bougainvillea", "vygie", "fynbos", "dune_grass", "wild_olive"], box.get_center(), PARK_LOOP_RADIUS + 2.5)
	_park_furniture(ring, box, near_strips, near_rings, rng, surfaces, materials, props)
	_undergrowth(ring, box, near_strips, near_rings, rng, props, 11.0, 0.5, ["boulder", "fallen_log", "boulder"], box.get_center(), PARK_LOOP_RADIUS + 2.5)


## The middle of a park: a paved loop path with benches and litter bins facing in from its outer edge, picnic tables on the grass
## inside it, lamp posts at the corners of the loop and a lawn patch under the picnic tables. Everything is skipped where it would
## fall outside the park or on a path or building.
static func _park_furniture(ring: PackedVector2Array, box: Rect2, strips: Array, rings: Array, rng: RandomNumberGenerator, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	var c := box.get_center()
	var r := minf(PARK_LOOP_RADIUS, minf(box.size.x, box.size.y) * 0.3)
	if r < 3.0 or not RealChunkBuilder.point_in_ring(c, ring):
		return
	var loop := PackedVector2Array()
	for i in PARK_LOOP_POINTS + 1:
		var q := c + Vector2.RIGHT.rotated(float(i) / PARK_LOOP_POINTS * TAU) * r
		if not RealChunkBuilder.point_in_ring(q, ring) or not _clear(q, strips, rings):
			return
		loop.append(q)
	var path_tool := RealChunkBuilder._tool("park_path", surfaces, materials, PixelMaterials.surface("sidewalk", Vector2(1.5, 1.5), Color("#cdc4ae")))
	RealChunkBuilder.strip(path_tool, loop, 1.6, RealStreetDecor.Y_GROUND_DECAL + 0.001)
	var lawn_tool := RealStreetDecor._decal_tool("grass_patch", surfaces, materials)
	RealStreetDecor.decal(lawn_tool, c, Vector2.RIGHT, r * 0.9, r * 0.9, RealStreetDecor.Y_GROUND_DECAL + 0.002)
	var turn := rng.randf() * TAU
	for k in 4:   # benches on the outside of the loop, looking in, a bin beside each
		var dir := Vector2.RIGHT.rotated(turn + k * TAU / 4.0)
		var at := c + dir * (r + 1.6)
		if _clear(at, strips, rings) and RealChunkBuilder.point_in_ring(at, ring):
			RealStreetDecor.add_prop(props, "park_bench", at, atan2(-dir.x, -dir.y))
			var bin := at + dir.orthogonal() * 1.4
			if _clear(bin, strips, rings) and RealChunkBuilder.point_in_ring(bin, ring):
				RealStreetDecor.add_prop(props, "litter_bin", bin, rng.randf() * TAU)
	for k in 4:   # lamp posts between the benches
		var dir := Vector2.RIGHT.rotated(turn + (k + 0.5) * TAU / 4.0)
		var at := c + dir * (r + 1.4)
		if _clear(at, strips, rings) and RealChunkBuilder.point_in_ring(at, ring):
			RealStreetDecor.add_prop(props, "park_lamp", at, 0.0)
	for k in 2:   # picnic tables on the lawn inside the loop
		var dir := Vector2.RIGHT.rotated(turn + k * PI + 0.7)
		RealStreetDecor.add_prop(props, "picnic_table", c + dir * minf(1.8, r * 0.35), dir.angle())


## Shrubs, flower beds and tufts scattered over an area on a loose grid, clear of paths and buildings.
static func _undergrowth(ring: PackedVector2Array, box: Rect2, strips: Array, rings: Array, rng: RandomNumberGenerator, props: Dictionary, spacing: float, chance: float, kinds: Array, hole := Vector2.ZERO, hole_r := 0.0) -> void:
	var x := box.position.x + spacing * 0.5
	while x < box.end.x:
		var y := box.position.y + spacing * 0.5
		while y < box.end.y:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
			if rng.randf() < chance and RealChunkBuilder.point_in_ring(p, ring) and _clear(p, strips, rings) and (hole_r <= 0.0 or p.distance_to(hole) > hole_r):
				RealStreetDecor.add_prop(props, kinds[rng.randi() % kinds.size()], p, rng.randf() * TAU, rng.randf_range(0.8, 1.3))
			y += spacing
		x += spacing


## The dunes: fynbos on sand: dry and green grass, agaves and low shrubs.
static func _dunes(ring: PackedVector2Array, strips: Array, rings: Array, rng: RandomNumberGenerator, props: Dictionary) -> void:
	var box := RealChunkBuilder.ring_box(ring)
	var near_strips: Array = strips.filter(func(s): return (s.box as Rect2).intersects(box.grow(5.0)))
	var near_rings: Array = rings.filter(func(r): return RealChunkBuilder.ring_box(r).intersects(box.grow(5.0)))
	_undergrowth(ring, box, near_strips, near_rings, rng, props, 4.5, 0.7, DUNE_PLANTS)


const DUNE_PLANTS := ["grass_dry", "dune_grass", "fynbos", "rooikrans", "vygie", "agave", "bush_white", "prickly_pear", "grass_dry", "dune_grass", "fynbos", "vygie", "grass_green"]
const WILD_MOODS := {
	"scrub": ["grass_dry", "grass_dry", "dune_grass", "fynbos", "fynbos", "vygie", "agave", "bush_white", "prickly_pear", "grass_green"],
	"thicket": ["rooikrans", "rooikrans", "fynbos", "bush", "wild_olive", "grass_dry", "dune_grass", "gum_tree", "fynbos"],
	"meadow": ["grass_green", "grass_green", "dune_grass", "flowers_yellow", "flowers_purple", "vygie", "bush_yellow", "wild_olive", "grass_dry", "reeds"],
}
const WILD_MAX := 300            # most shrubs and trees one map piece gets from its open ground (the phone gets WILD_MAX_PHONE)
const WILD_MAX_PHONE := 90
const WILD_FILL_MAX := 420       # most grass tufts and low flowers (cheap to draw) on top of them
const WILD_FILL_MAX_PHONE := 140
const WILD_FILL := ["grass_dry", "dune_grass", "grass_green", "vygie", "grass_dry", "grass_dry", "dune_grass"]
const WILD_SPACING := 5.0
const WILD_CHANCE := 0.55
const WILD_PATCH := 60.0         # open ground in the same 60 m square shares one mood (scrub, thicket or meadow)


## The open ground of a piece (rectangles [x0, z0, x1, z1] found by tools/osm/open_ground.py): veld scrub, thickets of rooikrans or
## meadow grass, in patches. Spacing widens when a piece has a lot of it, so the plant count never goes over the cap.
static func draw_wild(wild: Array, props: Dictionary) -> void:
	if wild.is_empty():
		return
	var area := 0.0
	for r: Array in wild:
		area += (float(r[2]) - float(r[0])) * (float(r[3]) - float(r[1]))
	var cap := WILD_MAX_PHONE if District.is_phone() else WILD_MAX
	var spacing := maxf(WILD_SPACING, sqrt(area * WILD_CHANCE / cap))
	var fill_cap := WILD_FILL_MAX_PHONE if District.is_phone() else WILD_FILL_MAX
	var fill_spacing := maxf(2.4, sqrt(area * 0.8 / fill_cap))
	var moods := WILD_MOODS.keys()
	for r: Array in wild:
		var x0 := float(r[0])
		var z0 := float(r[1])
		var x1 := float(r[2])
		var z1 := float(r[3])
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(int(x0) * 31 + int(z1), int(z0) * 17 + int(x1)))
		var patch := Vector2i(floori((x0 + x1) * 0.5 / WILD_PATCH), floori((z0 + z1) * 0.5 / WILD_PATCH))
		var kinds: Array = WILD_MOODS[moods[absi(hash(patch)) % moods.size()]]
		var x := x0 + 1.0 + spacing * 0.5
		while x < x1 - 1.0:
			var z := z0 + 1.0 + spacing * 0.5
			while z < z1 - 1.0:
				if rng.randf() < WILD_CHANCE:
					var p := Vector2(x, z) + Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.35, 0.35)) * spacing
					p = Vector2(clampf(p.x, x0 + 1.0, x1 - 1.0), clampf(p.y, z0 + 1.0, z1 - 1.0))
					RealStreetDecor.add_prop(props, kinds[rng.randi() % kinds.size()], p, rng.randf() * TAU, rng.randf_range(0.8, 1.3))
				z += spacing
			x += spacing
		x = x0 + 1.0 + fill_spacing * 0.5   # ground cover between the bigger plants
		while x < x1 - 1.0:
			var z := z0 + 1.0 + fill_spacing * 0.5
			while z < z1 - 1.0:
				if rng.randf() < 0.8:
					var p := Vector2(x, z) + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * fill_spacing
					RealStreetDecor.add_prop(props, WILD_FILL[rng.randi() % WILD_FILL.size()], p, rng.randf() * TAU, rng.randf_range(0.7, 1.4))
				z += fill_spacing
			x += fill_spacing


## Wetland (reeds, wild olive, green grass), veld (scrub and meadow) and woodland (gums, rooikrans) drawn from their own polygons.
static func _wild_ground(kind: String, ring: PackedVector2Array, strips: Array, rings: Array, rng: RandomNumberGenerator, props: Dictionary) -> void:
	var box := RealChunkBuilder.ring_box(ring)
	var near_strips: Array = strips.filter(func(s): return (s.box as Rect2).intersects(box.grow(5.0)))
	var near_rings: Array = rings.filter(func(r): return RealChunkBuilder.ring_box(r).intersects(box.grow(5.0)))
	match kind:
		"wet":
			_undergrowth(ring, box, near_strips, near_rings, rng, props, 3.5, 0.8, ["reeds", "reeds", "reeds", "grass_green", "wild_olive", "reeds"])
		"veld":
			_undergrowth(ring, box, near_strips, near_rings, rng, props, 5.5, 0.5, WILD_MOODS.scrub + WILD_MOODS.meadow)
		"wood":
			_undergrowth(ring, box, near_strips, near_rings, rng, props, 6.0, 0.7, ["gum_tree", "rooikrans", "wild_olive", "bush", "fallen_log", "grass_green", "gum_tree"])


## School grounds: shade trees round the edge and across the playing fields, with shrubs along the buildings.
static func _school_grounds(ring: PackedVector2Array, strips: Array, rings: Array, rng: RandomNumberGenerator, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	var box := RealChunkBuilder.ring_box(ring)
	var near_strips: Array = strips.filter(func(s): return (s.box as Rect2).intersects(box.grow(5.0)))
	var near_rings: Array = rings.filter(func(r): return RealChunkBuilder.ring_box(r).intersects(box.grow(5.0)))
	_undergrowth(ring, box, near_strips, near_rings, rng, props, 13.0, 0.7, ["tree_c", "tree_a", "wild_olive", "tree_b", "tree_c", "palm", "rooikrans", "gum_tree"])
	_undergrowth(ring, box, near_strips, near_rings, rng, props, 7.0, 0.3, ["bush", "bush_pink", "flowers_yellow", "grass_green", "bougainvillea", "strelitzia", "vygie"])
	_school_yard(ring, box, near_strips, near_rings, rng, surfaces, materials, props)


## Where a school's pupils spend the day: up to two netball courts (tar, white lines, a post at each end), a flagpole, bicycle racks,
## and benches with a litter bin. Each is put on open ground found by trying random spots; one that finds none is left out.
static func _school_yard(ring: PackedVector2Array, box: Rect2, strips: Array, rings: Array, rng: RandomNumberGenerator, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	var rect := RealChunkBuilder.min_rect(ring)
	var u: Vector2 = rect.u
	var v := u.orthogonal()
	var tar := RealStreetDecor._flat("court_tar", "#555a62", surfaces, materials)
	var line := RealStreetDecor._flat("court_line", "#f2efe6", surfaces, materials)
	var courts: Array = []
	for attempt in 120:
		if courts.size() >= SCHOOL_COURTS:
			break
		var at := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
		if _open_ground(at, u, v, COURT_HALF + Vector2(2.0, 2.0), ring, strips, rings) and courts.all(func(k): return (k as Vector2).distance_to(at) > 25.0):
			courts.append(at)
			RealLandmarks._obox(tar, at, u, COURT_HALF, 0.0, 0.03)
			for e: Array in [[v * COURT_HALF.y, u, Vector2(COURT_HALF.x, 0.06)], [-v * COURT_HALF.y, u, Vector2(COURT_HALF.x, 0.06)],
					[u * COURT_HALF.x, v, Vector2(COURT_HALF.y, 0.06)], [-u * COURT_HALF.x, v, Vector2(COURT_HALF.y, 0.06)],
					[Vector2.ZERO, u, Vector2(COURT_HALF.x, 0.05)], [v * COURT_HALF.y / 3.0, u, Vector2(COURT_HALF.x, 0.05)], [-v * COURT_HALF.y / 3.0, u, Vector2(COURT_HALF.x, 0.05)]]:
				RealLandmarks._obox(line, at + e[0], e[1], e[2], 0.03, 0.035)
			for sgn: float in [-1.0, 1.0]:
				RealStreetDecor.add_prop(props, "netball_post", at + u * sgn * (COURT_HALF.x - 0.3), atan2(-u.x * sgn, -u.y * sgn))
	var singles: Array = [["flagpole", 1, Vector2(1.5, 1.5)], ["bike_rack", 3, Vector2(2.0, 1.0)], ["park_bench", 6, Vector2(1.2, 1.0)]]
	for kind: Array in singles:
		var placed := 0
		for attempt in 160:
			if placed >= int(kind[1]):
				break
			var at := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
			if not _open_ground(at, u, v, kind[2], ring, strips, rings) or courts.any(func(k): return (k as Vector2).distance_to(at) < 14.0):
				continue
			placed += 1
			var yaw := atan2(-u.y, u.x) if str(kind[0]) == "bike_rack" else (rng.randf() * TAU if str(kind[0]) == "flagpole" else atan2(v.x, v.y))
			RealStreetDecor.add_prop(props, str(kind[0]), at, yaw)
			if str(kind[0]) == "park_bench":
				RealStreetDecor.add_prop(props, "litter_bin", at + u * 1.6, rng.randf() * TAU)


## True when a rectangle (half sizes along u and v) lies wholly inside the area and clear of paths and buildings.
static func _open_ground(at: Vector2, u: Vector2, v: Vector2, half: Vector2, ring: PackedVector2Array, strips: Array, rings: Array) -> bool:
	for k: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var q := at + u * k.x * half.x + v * k.y * half.y
		if not RealChunkBuilder.point_in_ring(q, ring) or not _clear(q, strips, rings):
			return false
	return true


static func _clear(p: Vector2, strips: Array, rings: Array) -> bool:
	for s: Dictionary in strips:
		if RealChunkBuilder._distance_to_lines(p, [s.line]) < float(s.reach) + PARK_TREE_CLEAR:
			return false
	for r: PackedVector2Array in rings:
		if RealChunkBuilder.point_in_ring(p, r) or RealChunkBuilder._distance_to_ring(p, r) < PARK_TREE_CLEAR:
			return false
	return true


## A swing frame, a slide and a roundabout round the middle of the playground.
static func _playground(ring: PackedVector2Array, strips: Array, rings: Array, rng: RandomNumberGenerator, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	var c := RealChunkBuilder.ring_box(ring).get_center()
	if not RealChunkBuilder.point_in_ring(c, ring):
		return
	var steel := RealStreetDecor._flat("play_red", "#c8392f", surfaces, materials)
	var blue := RealStreetDecor._flat("play_blue", "#2b6fb5", surfaces, materials)
	var yellow := RealStreetDecor._flat("play_yellow", "#e0b02a", surfaces, materials)
	var u := Vector2.RIGHT.rotated(rng.randf() * PI)
	var sw := c - u * 4.0
	for s: float in [-1.0, 1.0]:
		RealLandmarks._obox(steel, sw + u * s * 1.6, u, Vector2(0.06, 0.06), 0.0, 2.3)
	RealLandmarks._obox(steel, sw, u, Vector2(1.7, 0.06), 2.25, 2.35)
	for s: float in [-0.7, 0.7]:
		RealLandmarks._obox(RealStreetDecor._flat("wire", RealStreetDecor.WIRE, surfaces, materials), sw + u * s, u, Vector2(0.01, 0.01), 0.45, 2.25)
		RealLandmarks._obox(blue, sw + u * s, u, Vector2(0.25, 0.12), 0.42, 0.47)
	var sl := c + u * 3.0
	var v := u.orthogonal()
	RealLandmarks._obox(yellow, sl, v, Vector2(0.5, 0.45), 0.0, 1.6)
	var top0 := RealChunkBuilder._v(sl + v * 0.5 - u * 0.4, 1.6)
	var top1 := RealChunkBuilder._v(sl + v * 0.5 + u * 0.4, 1.6)
	var bot0 := RealChunkBuilder._v(sl + v * 3.2 - u * 0.4, 0.2)
	var bot1 := RealChunkBuilder._v(sl + v * 3.2 + u * 0.4, 0.2)
	for tri: Array in [[top0, top1, bot1], [top0, bot1, bot0]]:
		RealChunkBuilder._up(blue, tri[0], tri[1], tri[2])
		RealChunkBuilder._facing(blue, tri[0], tri[1], tri[2], Vector3.DOWN)
	RealLandmarks._prism(yellow, c + v * -3.5, 1.2, 12, 0.25, 0.35, true)
	RealLandmarks._prism(steel, c + v * -3.5, 0.08, 6, 0.0, 0.9, true)
	_playground_extras(ring, c, u, strips, rings, rng, surfaces, materials, props)


## What else a playground has: a red rubber safety surface under the equipment, a sandpit with a timber edge, a seesaw, three spring
## riders, monkey bars, two benches and a litter bin at the edge, and shade trees and flower beds round the outside. `u` is the
## direction the swings and slide are laid out along. Anything that would fall outside the playground or on a path is left out.
static func _playground_extras(ring: PackedVector2Array, c: Vector2, u: Vector2, strips: Array, rings: Array, rng: RandomNumberGenerator, surfaces: Dictionary, materials: Dictionary, props: Dictionary) -> void:
	var v := u.orthogonal()
	var rubber := RealStreetDecor._flat("play_rubber", "#9c4a3c", surfaces, materials)
	RealLandmarks._prism(rubber, c, 6.2, 20, 0.0, 0.03, true)
	var sand := RealStreetDecor._flat("play_sand", "#d9c48c", surfaces, materials)
	var timber := RealStreetDecor._flat("bench_wood", "#8c6044", surfaces, materials)
	var pit := c + u * 7.5 + v * 7.0
	if RealChunkBuilder.point_in_ring(pit, ring) and RealChunkBuilder.point_in_ring(pit + u * 2.2 + v * 2.2, ring):
		RealLandmarks._obox(sand, pit, u, Vector2(2.0, 2.0), 0.0, 0.12)
		for e: Array in [[u * 2.1, v, Vector2(2.2, 0.1)], [-u * 2.1, v, Vector2(2.2, 0.1)], [v * 2.1, u, Vector2(2.2, 0.1)], [-v * 2.1, u, Vector2(2.2, 0.1)]]:
			RealLandmarks._obox(timber, pit + e[0], e[1], e[2], 0.0, 0.2)
	var spots: Array = [
		["seesaw", c + u * 7.0 - v * 4.5, u, 0.0], ["monkey_bars", c - u * 1.0 + v * 7.5, u, 0.0],
		["spring_rider", c - u * 6.5 + v * 4.5, Vector2.ZERO, 0.0], ["spring_rider", c - u * 5.0 + v * 5.6, Vector2.ZERO, 0.0], ["spring_rider", c - u * 8.0 + v * 6.0, Vector2.ZERO, 0.0],
		["park_bench", c + u * 0.0 - v * 8.5, -v, 0.0], ["park_bench", c + u * 9.0 + v * 0.5, -u, 0.0], ["litter_bin", c + u * 9.0 - v * 1.5, Vector2.ZERO, 0.0]]
	for sp: Array in spots:
		var at: Vector2 = sp[1]
		if not RealChunkBuilder.point_in_ring(at, ring) or not _clear(at, strips, rings):
			continue
		var dir: Vector2 = sp[2]
		var yaw := rng.randf() * TAU if dir == Vector2.ZERO else atan2(dir.x, dir.y)
		if str(sp[0]) == "seesaw" or str(sp[0]) == "monkey_bars":
			yaw = atan2(-u.y, u.x)   # the long side (the prop's X axis) runs along u
		RealStreetDecor.add_prop(props, str(sp[0]), at, yaw)
	var box := RealChunkBuilder.ring_box(ring)
	_undergrowth(ring, box, strips, rings, rng, props, 9.0, 0.7, ["tree_c", "tree_a", "bush", "bush_pink", "flowers_yellow", "flowers_pink", "grass_green"], c, 10.5)


## Soccer goals (posts and crossbar) at both short ends of a pitch.
static func _goals(ring: PackedVector2Array, surfaces: Dictionary, materials: Dictionary) -> void:
	var rect := RealChunkBuilder.min_rect(ring)
	var half: Vector2 = rect.half
	if half.x < 12.0:
		return
	var white := RealStreetDecor._flat("goal_white", "#f4f1ea", surfaces, materials)
	var u: Vector2 = rect.u
	var v: Vector2 = rect.v
	var goal_half := 3.66 if half.x > 40.0 else 2.0
	var height := 2.44 if half.x > 40.0 else 2.0
	for su: float in [-1.0, 1.0]:
		var line := (rect.c as Vector2) + u * su * (half.x - 1.0)
		for sv: float in [-1.0, 1.0]:
			RealLandmarks._obox(white, line + v * sv * goal_half, u, Vector2(0.06, 0.06), 0.0, height)
		RealLandmarks._obox(white, line, v, Vector2(goal_half + 0.06, 0.06), height - 0.12, height)


## A bakkie selling snoek off the back: the bakkie, a cooler box on the verge and a hand-painted board.
static func _snoek_bakkie(s: Dictionary, root: Node3D, surfaces: Dictionary, materials: Dictionary, collision: PackedVector3Array) -> void:
	var at: Vector2 = s.at
	var d: Vector2 = s.dir
	var out: Vector2 = s.out
	var pivot := VehicleLibrary.build(root, "bakkie", Color("#e8e4dc"), Vector3(at.x, 0.0, at.y), atan2(-d.y, d.x))
	for gi in pivot.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = 200.0
	var cooler := at - d * 3.0 + out * 0.2
	RealLandmarks._obox(RealStreetDecor._flat("cooler", "#2b6fb5", surfaces, materials), cooler, d, Vector2(0.35, 0.25), 0.0, 0.45)
	RealLandmarks._obox(RealStreetDecor._flat("cooler_lid", "#f4f1ea", surfaces, materials), cooler, d, Vector2(0.37, 0.27), 0.45, 0.5)
	var board := RealChunkBuilder._tool("panel_sign_fish", surfaces, materials, PixelMaterials.panel("sign_fish"))
	var board_at := at - d * 3.4 + out * 0.9
	RealChunkBuilder._panel(board, board_at, d, out, 1.4, 0.3, 0.65)
	RealChunkBuilder._panel(board, board_at, -d, -out, 1.4, 0.3, 0.65)
	var box := RealYards.obstacle_box(at, d, SNOEK_HALF)
	for k in 4:
		var a := RealChunkBuilder._v(box[k], 0.0)
		var b := RealChunkBuilder._v(box[(k + 1) % 4], 0.0)
		collision.append_array([a, a + Vector3.UP * 1.5, b + Vector3.UP * 1.5, a, b + Vector3.UP * 1.5, b])
