class_name RealBridges
extends RefCounted
## Road bridges over the railway and footbridges at the stations (data/world/westridge/rails.json).
##
## The streets of the map stay flat at ground height, so a road bridge is built the other way round: the
## rails run in a cutting that dips under the road. Each bridge has a concrete deck with parapets (solid for
## people and cars), the cutting (floor, walls, track, fence round the top) and a hole in the ground
## (RealGround). People walk on the deck and not into the cutting (nav obstacles). A footbridge is a real raised
## walkway over the track with stairs at both ends that the player climbs; walkers on the nav mesh use the
## street level and go round the stairs.
## Design: design/gdd/rails_bridges.md.

const DECK_THICKNESS := 0.9
const DECK_TOP := -0.02          # just below the ground, so the ground and the deck never fight for the same pixels
const PARAPET_HEIGHT := 1.15
const PARAPET_THICKNESS := 0.36
const FENCE_HEIGHT := 1.8
const FENCE_SET_BACK := 0.6
const FOOT_RAIL_HEIGHT := 1.3
const STAIR_RUN_PER_RISE := 1.85     # about 28 degrees
const STEP_RISE := 0.17
const DECK_COLOR := "#8d8a84"
const PARAPET_COLOR := "#a29f98"
const COPING_COLOR := "#bdbab2"
const WALL_COLOR := "#8a8780"

## Places where something would hang in the air over a cutting: [{cut, deck, box}] (set when the map data loads).
static var zones: Array = []


## The data of rails.json as typed values. {tuning, bridges: [site], foot: [site]}.
static func parse(raw: Dictionary) -> Dictionary:
	var out := {"tuning": raw.get("tuning", {}), "bridges": [], "foot": [], "lines": [], "stations": PackedVector2Array()}
	for l in raw.get("lines", []):   # whole tracks for the trains (RealTrains)
		var pl := PackedVector2Array()
		for p in l:
			pl.append(Vector2(float(p[0]), float(p[1])))
		out.lines.append(pl)
	for st in raw.get("stations", []):
		out.stations.append(Vector2(float(st[0]), float(st[1])))
	for b: Dictionary in raw.get("bridges", []):
		var deck: Dictionary = b.deck
		var cut: Dictionary = b.cut
		var dc := Vector2(float(deck.c[0]), float(deck.c[1]))
		var du := Vector2(float(deck.u[0]), float(deck.u[1]))
		var cc := Vector2(float(cut.c[0]), float(cut.c[1]))
		var cu := Vector2(float(cut.u[0]), float(cut.u[1]))
		var tracks: Array = []
		for t in b.get("tracks", []):
			var line := PackedVector2Array()
			for p in t:
				line.append(Vector2(float(p[0]), float(p[1])))
			tracks.append(line)
		out.bridges.append({
			"id": str(b.id), "name": str(b.get("name", "")),
			"dc": dc, "du": du, "dhl": float(deck.hl), "dhw": float(deck.hw),
			"cc": cc, "cu": cu, "flat": float(cut.flat), "chl": float(cut.hl), "chw": float(cut.hw),
			"cut": rect(cc, cu, float(cut.hl), float(cut.hw)), "deck": rect(dc, du, float(deck.hl), float(deck.hw)),
			"tracks": tracks})
	for f: Dictionary in raw.get("foot", []):
		var c := Vector2(float(f.c[0]), float(f.c[1]))
		var u := Vector2(float(f.u[0]), float(f.u[1]))
		out.foot.append({"id": str(f.id), "c": c, "u": u, "hl": float(f.hl), "w": float(f.w)})
	return out


## The rectangle round `c`: `hl` along `u`, `hw` across it. Corners in the order (-hl,-hw) (hl,-hw) (hl,hw) (-hl,hw).
static func rect(c: Vector2, u: Vector2, hl: float, hw: float) -> PackedVector2Array:
	var v := Vector2(-u.y, u.x)
	return PackedVector2Array([c + u * -hl + v * -hw, c + u * hl + v * -hw, c + u * hl + v * hw, c + u * -hl + v * hw])


## Remembers where the cuttings are, so street props and lamps are not put in the air over them.
static func set_zones(sites: Array) -> void:
	zones = []
	for s: Dictionary in sites:
		var box := Rect2((s.cut as PackedVector2Array)[0], Vector2.ZERO)
		for p: Vector2 in s.cut:
			box = box.expand(p)
		zones.append({"cut": s.cut, "deck": rect(s.dc, s.du, s.dhl + 0.4, s.dhw + 0.4), "box": box})


## True if `p` is over a cutting and not on a bridge deck: nothing may stand there.
static func hanging(p: Vector2) -> bool:
	for z: Dictionary in zones:
		if (z.box as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, z.cut) and not Geometry2D.is_point_in_polygon(p, z.deck):
			return true
	return false


## How deep the rails are below the road at `p` (0 outside the cutting's ramps).
static func depth_at(site: Dictionary, p: Vector2, depth: float, ramp: float) -> float:
	var t := absf((p - site.cc).dot(site.cu))
	return depth if t <= site.flat else maxf(0.0, depth - (t - site.flat) / ramp)


## The ground holes of all road bridges.
static func holes(sites: Array) -> Array:
	return sites.map(func(s: Dictionary): return s.cut)


## Where walkers must not go for a bridge: the cutting except the deck.
static func nav_rings(site: Dictionary) -> Array:
	var out: Array = []
	for ring: PackedVector2Array in Geometry2D.clip_polygons(site.cut, rect(site.dc, site.du, site.dhl, site.dhw)):
		if not Geometry2D.is_polygon_clockwise(ring):   # a clockwise result would be a hole in a piece
			out.append(ring)
	return out


## A footbridge's raised length: {rise, run}: the deck height and the horizontal length of each stair.
static func foot_profile(f: Dictionary, tuning: Dictionary) -> Dictionary:
	var rise := float(tuning.get("foot_height", 5.0))
	var run := minf(rise * STAIR_RUN_PER_RISE, f.hl - 1.0)
	return {"rise": run / STAIR_RUN_PER_RISE, "run": run}


## The footbridge's deck height above the street at `p`.
static func foot_height_at(f: Dictionary, p: Vector2, tuning: Dictionary) -> float:
	var prof := foot_profile(f, tuning)
	var t := absf((p - f.c).dot(f.u))
	if t >= f.hl:
		return 0.0
	return minf(prof.rise, prof.rise * (f.hl - t) / prof.run)


## Where walkers must not go for a footbridge: both stairs, wider than the stair itself.
static func foot_rings(f: Dictionary, tuning: Dictionary) -> Array:
	var prof := foot_profile(f, tuning)
	var out: Array = []
	for s: float in [-1.0, 1.0]:
		var mid: Vector2 = f.c + f.u * s * (f.hl - prof.run * 0.5)
		out.append(rect(mid, f.u, prof.run * 0.5 + 0.3, f.w * 0.5 + 0.7))
	return out


# ----------------------------------------------------------------------------- building

## All bridges as one node: meshes, and the collision for decks, parapets, fences, footbridges and cutting floors.
static func build(parsed: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Bridges"
	var tuning: Dictionary = parsed.tuning
	var surfaces := {}
	var materials := {}
	var fence_faces := PackedVector3Array()
	var floor_faces := PackedVector3Array()
	var solids := StaticBody3D.new()
	solids.name = "BridgeSolids"
	root.add_child(solids)
	for s: Dictionary in parsed.bridges:
		_cutting(s, tuning, surfaces, materials, floor_faces)
		_deck(s, surfaces, materials, solids)
		_fence(s, surfaces, materials, fence_faces)
	for f: Dictionary in parsed.foot:
		_footbridge(f, tuning, surfaces, materials, solids, fence_faces)
	for k in surfaces:
		var st: SurfaceTool = surfaces[k]
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + str(k).validate_node_name()
		st.generate_normals()
		mi.mesh = st.commit()
		mi.material_override = materials[k]
		root.add_child(mi)
	for faces: PackedVector3Array in [fence_faces, floor_faces]:
		if faces.is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		solids.add_child(cs)
	return root


static func _tool(k: String, surfaces: Dictionary, materials: Dictionary, material: Material) -> SurfaceTool:
	return RealChunkBuilder._tool(k, surfaces, materials, material)


static func _flat(k: String, color: String, surfaces: Dictionary, materials: Dictionary) -> SurfaceTool:
	return _tool(k, surfaces, materials, PixelMaterials.flat(Color(color)))


static func _concrete(k: String, color: String, surfaces: Dictionary, materials: Dictionary) -> SurfaceTool:
	return _tool(k, surfaces, materials, PixelMaterials.surface("wall_plaster", Vector2(2, 2), Color(color)))


## A flat four-cornered face whose front looks along `want`.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3) -> void:
	RealChunkBuilder._facing(st, a, b, c, want)
	RealChunkBuilder._facing(st, a, c, d, want)


static func _box_shape(body: StaticBody3D, centre: Vector3, u: Vector2, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = Transform3D(Basis(Vector3.UP, atan2(-u.y, u.x)), centre)
	body.add_child(cs)


## The cutting: floor, side walls, and the track on the floor.
static func _cutting(s: Dictionary, tuning: Dictionary, surfaces: Dictionary, materials: Dictionary, floor_faces: PackedVector3Array) -> void:
	var depth := float(tuning.get("depth", 5.2))
	var ramp := float(tuning.get("ramp", 11.0))
	var cu: Vector2 = s.cu
	var cv := Vector2(-cu.y, cu.x)
	var us := [-s.chl, -s.flat, s.flat, s.chl]
	var ds := [0.0, depth, depth, 0.0]
	var gravel := _flat("cutting_floor", RealRails.BED_COLOR, surfaces, materials)
	var wall := _concrete("cutting_wall", WALL_COLOR, surfaces, materials)
	for k in 3:
		var p := func(u: float, v: float, d: float) -> Vector3:
			var q: Vector2 = s.cc + cu * u + cv * v
			return Vector3(q.x, -d, q.y)
		var f0: Vector3 = p.call(us[k], -s.chw, ds[k])
		var f1: Vector3 = p.call(us[k + 1], -s.chw, ds[k + 1])
		var f2: Vector3 = p.call(us[k + 1], s.chw, ds[k + 1])
		var f3: Vector3 = p.call(us[k], s.chw, ds[k])
		_face(gravel, f0, f1, f2, f3, Vector3.UP)
		floor_faces.append_array([f0, f1, f2, f0, f2, f3])
		# the two walls, facing in
		var t0: Vector3 = p.call(us[k], -s.chw, 0.0)
		var t1: Vector3 = p.call(us[k + 1], -s.chw, 0.0)
		_face(wall, f0, f1, t1, t0, Vector3(cv.x, 0.0, cv.y))
		var u0: Vector3 = p.call(us[k], s.chw, 0.0)
		var u1: Vector3 = p.call(us[k + 1], s.chw, 0.0)
		_face(wall, f3, f2, u1, u0, Vector3(-cv.x, 0.0, -cv.y))
	var lift := func(q: Vector2) -> float:
		return -depth_at(s, q, depth, ramp)
	for line: PackedVector2Array in s.tracks:
		RealRails.lay(surfaces, materials, line, 0.0, lift)


## The deck (with its collision) and the parapets along both edges where the deck crosses the cutting.
static func _deck(s: Dictionary, surfaces: Dictionary, materials: Dictionary, solids: StaticBody3D) -> void:
	var du: Vector2 = s.du
	var dv := Vector2(-du.y, du.x)
	var slab := _concrete("deck", DECK_COLOR, surfaces, materials)
	RealLandmarks._obox(slab, s.dc, du, Vector2(s.dhl, s.dhw), DECK_TOP - DECK_THICKNESS, DECK_TOP)
	_box_shape(solids, Vector3(s.dc.x, DECK_TOP - DECK_THICKNESS * 0.5, s.dc.y), du, Vector3(s.dhl * 2.0, DECK_THICKNESS, s.dhw * 2.0))
	var wall := _concrete("parapet", PARAPET_COLOR, surfaces, materials)
	var cap := _flat("parapet_cap", COPING_COLOR, surfaces, materials)
	var span := Geometry2D.offset_polygon(s.cut, 0.4, Geometry2D.JOIN_MITER)
	if span.is_empty():
		return
	for side: float in [-1.0, 1.0]:
		var edge: Vector2 = s.dc + dv * side * (s.dhw - PARAPET_THICKNESS * 0.5)
		var line := PackedVector2Array([edge - du * s.dhl, edge + du * s.dhl])
		for part: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line, span[0]):
			if part.size() < 2 or part[0].distance_to(part[1]) < 0.5:
				continue
			var mid := (part[0] + part[1]) * 0.5
			var dir := (part[1] - part[0]).normalized()
			var half := part[0].distance_to(part[1]) * 0.5
			RealLandmarks._obox(wall, mid, dir, Vector2(half, PARAPET_THICKNESS * 0.5), 0.0, PARAPET_HEIGHT)
			RealLandmarks._obox(cap, mid, dir, Vector2(half + 0.03, PARAPET_THICKNESS * 0.5 + 0.06), PARAPET_HEIGHT, PARAPET_HEIGHT + 0.07)
			_box_shape(solids, Vector3(mid.x, PARAPET_HEIGHT * 0.5, mid.y), dir, Vector3(half * 2.0, PARAPET_HEIGHT, PARAPET_THICKNESS))


## A palisade fence round the top of the cutting, except where the deck crosses it.
static func _fence(s: Dictionary, surfaces: Dictionary, materials: Dictionary, faces: PackedVector3Array) -> void:
	var ring := rect(s.cc, s.cu, s.chl + FENCE_SET_BACK, s.chw + FENCE_SET_BACK)
	var line := PackedVector2Array([ring[0], ring[1], ring[2], ring[3], ring[0]])
	var deck := rect(s.dc, s.du, s.dhl + 0.1, s.dhw)
	var panel := _tool("cutting_fence", surfaces, materials, PixelMaterials.panel("fence_palisade", Color.WHITE, true))
	var steel := _flat("cutting_fence_post", RealLandmarks.STEEL, surfaces, materials)
	for part: PackedVector2Array in Geometry2D.clip_polyline_with_polygon(line, deck):
		for i in part.size() - 1:
			var a := part[i]
			var b := part[i + 1]
			if a.distance_to(b) < 0.3:
				continue
			RealChunkBuilder._fence_panel(panel, a, b, 0.0, FENCE_HEIGHT, 2.0)
			var a0 := RealChunkBuilder._v(a, 0.0)
			var b0 := RealChunkBuilder._v(b, 0.0)
			var up := Vector3.UP * FENCE_HEIGHT
			faces.append_array([a0, a0 + up, b0 + up, a0, b0 + up, b0])
			RealLandmarks._obox(steel, a, (b - a).normalized(), Vector2(0.06, 0.06), 0.0, FENCE_HEIGHT + 0.1)
		RealLandmarks._obox(steel, part[part.size() - 1], Vector2.RIGHT, Vector2(0.06, 0.06), 0.0, FENCE_HEIGHT + 0.1)


## A raised walkway over the track: concrete deck, stairs at both ends (solid wedges for the player to climb), rails on both sides.
static func _footbridge(f: Dictionary, tuning: Dictionary, surfaces: Dictionary, materials: Dictionary, solids: StaticBody3D, faces: PackedVector3Array) -> void:
	var prof := foot_profile(f, tuning)
	var rise: float = prof.rise
	var run: float = prof.run
	var u: Vector2 = f.u
	var v := Vector2(-u.y, u.x)
	var half_w: float = f.w * 0.5
	var concrete := _concrete("foot_deck", DECK_COLOR, surfaces, materials)
	var steps := _concrete("foot_steps", "#a8a59d", surfaces, materials)
	var steel := _flat("foot_steel", RealLandmarks.STEEL, surfaces, materials)
	var panel := _tool("foot_rail", surfaces, materials, PixelMaterials.panel("fence_palisade", Color.WHITE, true))
	var flat_half: float = f.hl - run
	# the deck over the middle
	if flat_half > 0.1:
		RealLandmarks._obox(concrete, f.c, u, Vector2(flat_half, half_w), rise - 0.3, rise)
		_box_shape(solids, Vector3(f.c.x, rise - 0.15, f.c.y), u, Vector3(flat_half * 2.0, 0.3, f.w))
		for s: float in [-1.0, 1.0]:   # a pier under each end of the deck
			RealLandmarks._obox(concrete, f.c + u * s * flat_half * 0.9, u, Vector2(0.3, 0.3), 0.0, rise - 0.3)
	var n := ceili(rise / STEP_RISE)
	for s: float in [-1.0, 1.0]:
		for i in n:
			var t0 := flat_half + run * i / n
			var t1 := flat_half + run * (i + 1) / n
			var top := rise * (n - i - 0.5) / n   # a tread's height is the slope's height half way along it
			RealLandmarks._obox(steps, f.c + u * s * (t0 + t1) * 0.5, u, Vector2((t1 - t0) * 0.5, half_w), 0.0, maxf(top, 0.05))
		# the wedge the player walks up: the stair's section as a convex solid
		var pts := PackedVector3Array()
		for sv: float in [-half_w, half_w]:
			for pt in [[flat_half, 0.0], [f.hl, 0.0], [flat_half, rise]]:
				var q: Vector2 = f.c + u * s * pt[0] + v * sv
				pts.append(Vector3(q.x, pt[1], q.y))
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = shape
		solids.add_child(cs)
	# rails on both sides, following the profile: 3 pieces (stair, level, stair)
	var knots := [[-f.hl, 0.0], [-flat_half, rise], [flat_half, rise], [f.hl, 0.0]]
	for sv: float in [-half_w + 0.05, half_w - 0.05]:
		for k in 3:
			var a: Vector2 = f.c + u * knots[k][0] + v * sv
			var b: Vector2 = f.c + u * knots[k + 1][0] + v * sv
			var ya: float = knots[k][1]
			var yb: float = knots[k + 1][1]
			if a.distance_to(b) < 0.1:
				continue
			var span := a.distance_to(b)
			var tile := span / 2.0
			var c0 := Vector3(a.x, ya, a.y)
			var c1 := Vector3(b.x, yb, b.y)
			var up := Vector3.UP * FOOT_RAIL_HEIGHT
			var corners := [c0, c1, c1 + up, c0 + up]
			var uvs := [Vector2(0, 1), Vector2(tile, 1), Vector2(tile, 0), Vector2(0, 0)]
			for idx: int in [0, 1, 2, 0, 2, 3]:
				panel.set_uv(uvs[idx])
				panel.add_vertex(corners[idx])
			faces.append_array([c0, c0 + up, c1 + up, c0, c1 + up, c1])
			RealChunkBuilder._box(steel, (c0 + up + c1 + up) * 0.5, Vector3(0.05, 0.05, 0.05))   # a small cap so the line is not bare
		RealLandmarks._obox(steel, f.c + u * flat_half + v * sv, u, Vector2(0.06, 0.06), rise, rise + FOOT_RAIL_HEIGHT)
		RealLandmarks._obox(steel, f.c - u * flat_half + v * sv, u, Vector2(0.06, 0.06), rise, rise + FOOT_RAIL_HEIGHT)
