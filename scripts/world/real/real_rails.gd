class_name RealRails
extends RefCounted
## The railway: ballast, sleepers and two steel rails laid along a polyline, and station platforms.
## Used by the chunk builder for track on the ground and by RealBridges for track in a cutting.
## Data: data/world/westridge/rails.json (tools/osm/rails.py). Design: design/gdd/rails_bridges.md.

const GAUGE := 1.435          # between the rail heads, metres
const BED_WIDTH := 3.6
const SLEEPER_LENGTH := 2.5
const SLEEPER_DEPTH := 0.24
const SLEEPER_STEP := 0.7
const RAIL_WIDTH := 0.13
const STEP := 2.5             # a curve is followed in pieces this long
## Heights above the ground: below every street surface (Y_PATH 0.016) so a rail crossing a road shows the road.
const Y_BED := 0.0105
const Y_SLEEPER := 0.0115
const Y_RAIL := 0.0125
const PLATFORM_HEIGHT := 0.07
const BED_COLOR := "#6f6a63"
const SLEEPER_COLOR := "#3f372f"
const RAIL_COLOR := "#9ca2aa"
const PLATFORM_COLOR := "#b9b5ac"
const PLATFORM_EDGE := "#d8b83a"


## Lays one track along `line`. `base` is its height above the ground; `lift` (optional) gives extra height at a point.
static func lay(surfaces: Dictionary, materials: Dictionary, line: PackedVector2Array, base: float, lift: Callable = Callable()) -> void:
	var pts := resample(line, STEP)
	if pts.size() < 2:
		return
	var normals := PackedVector2Array()
	for i in pts.size():
		var d_in := (pts[i] - pts[i - 1]).normalized() if i > 0 else (pts[1] - pts[0]).normalized()
		var d_out := (pts[i + 1] - pts[i]).normalized() if i < pts.size() - 1 else d_in
		var t := (d_in + d_out).normalized()
		if t.is_zero_approx():
			t = d_in
		normals.append(Vector2(-t.y, t.x))
	var bed := RealChunkBuilder._tool("rail_bed", surfaces, materials, PixelMaterials.flat(Color(BED_COLOR)))
	var rail := RealChunkBuilder._tool("rail_steel", surfaces, materials, PixelMaterials.flat(Color(RAIL_COLOR)))
	var tie := RealChunkBuilder._tool("rail_sleeper", surfaces, materials, PixelMaterials.flat(Color(SLEEPER_COLOR)))
	var ys := PackedFloat32Array()
	for p in pts:
		ys.append((lift.call(p) if lift.is_valid() else 0.0) + base)
	for i in pts.size() - 1:
		_strip(bed, pts, normals, ys, i, 0.0, BED_WIDTH, Y_BED)
		for s: float in [-1.0, 1.0]:
			_strip(rail, pts, normals, ys, i, s * GAUGE * 0.5, RAIL_WIDTH, Y_RAIL)
	# sleepers: one short flat quad every SLEEPER_STEP along the line
	var walked := 0.0
	var next := SLEEPER_STEP * 0.5
	for i in pts.size() - 1:
		var seg := pts[i + 1] - pts[i]
		var length := seg.length()
		if length < 0.01:
			continue
		var dir := seg / length
		var n := Vector2(-dir.y, dir.x)
		while next <= walked + length:
			var f := (next - walked) / length
			var at := pts[i].lerp(pts[i + 1], f)
			var y := lerpf(ys[i], ys[i + 1], f) + Y_SLEEPER
			var a := at - dir * SLEEPER_DEPTH * 0.5
			var b := at + dir * SLEEPER_DEPTH * 0.5
			var h := n * SLEEPER_LENGTH * 0.5
			RealChunkBuilder._up(tie, RealChunkBuilder._v(a - h, y), RealChunkBuilder._v(a + h, y), RealChunkBuilder._v(b + h, y))
			RealChunkBuilder._up(tie, RealChunkBuilder._v(a - h, y), RealChunkBuilder._v(b + h, y), RealChunkBuilder._v(b - h, y))
			next += SLEEPER_STEP
		walked += length


static func _strip(st: SurfaceTool, pts: PackedVector2Array, normals: PackedVector2Array, ys: PackedFloat32Array, i: int, side: float, width: float, y: float) -> void:
	var h := width * 0.5
	var a0 := pts[i] + normals[i] * (side - h)
	var a1 := pts[i] + normals[i] * (side + h)
	var b0 := pts[i + 1] + normals[i + 1] * (side - h)
	var b1 := pts[i + 1] + normals[i + 1] * (side + h)
	var ya := ys[i] + y
	var yb := ys[i + 1] + y
	RealChunkBuilder._up(st, RealChunkBuilder._v(a0, ya), RealChunkBuilder._v(a1, ya), RealChunkBuilder._v(b1, yb))
	RealChunkBuilder._up(st, RealChunkBuilder._v(a0, ya), RealChunkBuilder._v(b1, yb), RealChunkBuilder._v(b0, yb))


## The polyline with points added so that no piece is longer than `step` (the corners are kept).
static func resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line.size() < 2:
		return out
	out.append(line[0])
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in range(1, n + 1):
			out.append(a.lerp(b, float(k) / n))
	return out


## A chunk's track and platforms: `pieces` is an Array of PackedVector2Array, `platforms` an Array of rings.
static func draw_chunk(pieces: Array, platforms: Array, surfaces: Dictionary, materials: Dictionary) -> void:
	for line: PackedVector2Array in pieces:
		lay(surfaces, materials, line, 0.0)
	if platforms.is_empty():
		return
	var slab := RealChunkBuilder._tool("platform", surfaces, materials, PixelMaterials.flat(Color(PLATFORM_COLOR)))
	for ring: PackedVector2Array in platforms:
		var idx := Geometry2D.triangulate_polygon(ring)
		for i in range(0, idx.size(), 3):
			RealChunkBuilder._up(slab, RealChunkBuilder._v(ring[idx[i]], PLATFORM_HEIGHT), RealChunkBuilder._v(ring[idx[i + 1]], PLATFORM_HEIGHT), RealChunkBuilder._v(ring[idx[i + 2]], PLATFORM_HEIGHT))
		var edge := RealChunkBuilder._tool("platform_edge", surfaces, materials, PixelMaterials.flat(Color(PLATFORM_EDGE)))
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			if a.distance_to(b) > 4.0:
				RealChunkBuilder.strip(edge, PackedVector2Array([a, b]), 0.25, PLATFORM_HEIGHT + 0.003)
