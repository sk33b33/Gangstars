class_name RealGround
extends RefCounted
## The ground under the whole map: flat sand at y = 0 with its collision. Where a railway runs in a cutting
## under a bridge (RealBridges) the ground has a hole. The map is cut into `cell` squares; runs of whole
## squares are single boxes and a square with a hole is built from convex pieces (the square minus each hole).
## Design: design/gdd/rails_bridges.md.

const THICKNESS := 1.0
const OVERLAP := 0.02    # pieces overlap by this much, so no hairline shows between them


## The ground over `area`, with a hole at each polygon of `holes` (convex PackedVector2Array rectangles).
static func build(area: Rect2, holes: Array, cell: float, material: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Ground"
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	root.add_child(body)
	var nx := maxi(1, ceili(area.size.x / cell))
	var nz := maxi(1, ceili(area.size.y / cell))
	var cut := {}   # Vector2i -> Array of holes touching that square
	for h: PackedVector2Array in holes:
		var box := Rect2(h[0], Vector2.ZERO)
		for p in h:
			box = box.expand(p)
		for i in range(maxi(0, floori((box.position.x - area.position.x) / cell)), mini(nx, floori((box.end.x - area.position.x) / cell) + 1)):
			for j in range(maxi(0, floori((box.position.y - area.position.y) / cell)), mini(nz, floori((box.end.y - area.position.y) / cell) + 1)):
				var k := Vector2i(i, j)
				if not cut.has(k):
					cut[k] = []
				cut[k].append(h)
	for j in nz:
		var run_start := -1
		for i in range(nx + 1):
			var whole := i < nx and not cut.has(Vector2i(i, j))
			if whole and run_start < 0:
				run_start = i
			elif not whole and run_start >= 0:
				_slab(body, root, Rect2(area.position.x + run_start * cell, area.position.y + j * cell, (i - run_start) * cell, cell), material)
				run_start = -1
			if i < nx and cut.has(Vector2i(i, j)):
				_square(body, root, Rect2(area.position.x + i * cell, area.position.y + j * cell, cell, cell), cut[Vector2i(i, j)], material)
	return root


static func _slab(body: StaticBody3D, root: Node3D, r: Rect2, material: Material) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(r.size.x, THICKNESS, r.size.y)
	cs.shape = shape
	cs.position = Vector3(r.get_center().x, -THICKNESS * 0.5, r.get_center().y)
	body.add_child(cs)
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	m.mesh = box
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = cs.position
	root.add_child(m)


## A square with holes: its pieces as one mesh and one convex shape each.
static func _square(body: StaticBody3D, root: Node3D, r: Rect2, holes: Array, material: Material) -> void:
	var pieces: Array = [PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])]
	for h: PackedVector2Array in holes:
		pieces = minus(pieces, h)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece: PackedVector2Array in pieces:
		var grown := Geometry2D.offset_polygon(piece, OVERLAP, Geometry2D.JOIN_MITER)
		if grown.is_empty():
			continue
		var ring: PackedVector2Array = grown[0]
		var idx := Geometry2D.triangulate_polygon(ring)
		for k in range(0, idx.size(), 3):
			RealChunkBuilder._up(st, RealChunkBuilder._v(ring[idx[k]], 0.0), RealChunkBuilder._v(ring[idx[k + 1]], 0.0), RealChunkBuilder._v(ring[idx[k + 2]], 0.0))
		var pts := PackedVector3Array()
		for p in ring:
			pts.append(Vector3(p.x, 0.0, p.y))
			pts.append(Vector3(p.x, -THICKNESS, p.y))
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)


## The convex `pieces` with the rectangle `hole` taken out: each piece cut into what lies beyond the rectangle's
## two ends and its two sides (four convex parts, empty ones dropped).
static func minus(pieces: Array, hole: PackedVector2Array) -> Array:
	var c := (hole[0] + hole[2]) * 0.5
	var u := (hole[1] - hole[0]).normalized()
	var v := Vector2(-u.y, u.x)
	var hl := hole[0].distance_to(hole[1]) * 0.5
	var hw := hole[1].distance_to(hole[2]) * 0.5
	if absf((hole[2] - hole[1]).normalized().dot(v)) < 0.99:
		v = (hole[2] - hole[1]).normalized()   # the corners came the other way round
	var big := 100000.0
	var zones: Array = [
		_box(c, u, v, -big, -hl, -big, big),
		_box(c, u, v, hl, big, -big, big),
		_box(c, u, v, -hl, hl, -big, -hw),
		_box(c, u, v, -hl, hl, hw, big)]
	var out: Array = []
	for piece: PackedVector2Array in pieces:
		for zone: PackedVector2Array in zones:
			for part: PackedVector2Array in Geometry2D.intersect_polygons(piece, zone):
				if absf(area_of(part)) > 0.01:
					out.append(part)
	return out


static func _box(c: Vector2, u: Vector2, v: Vector2, u0: float, u1: float, v0: float, v1: float) -> PackedVector2Array:
	return PackedVector2Array([c + u * u0 + v * v0, c + u * u1 + v * v0, c + u * u1 + v * v1, c + u * u0 + v * v1])


static func area_of(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5
