class_name PowerPoleMesh
extends RefCounted
## The wooden power poles of the real map as reusable meshes, so each pole is a MultiMesh instance a car can knock down
## (RealScenery): the pole with its cross arm (plain or with a poster stapled to it), the three wires of one span
## (one unit long, scaled along z to the span), and a sneaker hanging from a wire. A pole's local z runs along the street.
## Design: design/gdd/destructible_scenery.md.

const PREFIX := "power_pole"
const SPAN := "wire_span"
const SNEAKER := "wire_sneaker"
const ARM_Y := RealStreetDecor.POLE_HEIGHT - 0.38      # the wires hang from the arm
const POSTER_Y := 1.7

static var _cache := {}


## The mesh for a prop name used by the chunk builder, or null when the name is not one of these.
static func for_prop(prop: String) -> Mesh:
	if prop == SPAN:
		return span()
	if prop == SNEAKER:
		return sneaker()
	if prop == PREFIX:
		return pole("")
	if prop.begins_with(PREFIX + "_"):
		return pole(prop.substr(PREFIX.length() + 1))
	return null


## The prop name of a pole carrying poster `tex` ("" for a plain one).
static func prop_name(tex: String) -> String:
	return PREFIX if tex == "" else PREFIX + "_" + tex


static func pole(tex: String) -> ArrayMesh:
	var key := "pole_" + tex
	if not _cache.has(key):
		var m := ArrayMesh.new()
		var wood := _tool(PixelMaterials.flat(Color(RealStreetDecor.WOOD)))
		RealLandmarks._prism(wood, Vector2.ZERO, 0.13, 6, 0.0, RealStreetDecor.POLE_HEIGHT, true)
		RealLandmarks._obox(wood, Vector2.ZERO, Vector2.RIGHT, Vector2(0.8, 0.06), RealStreetDecor.POLE_HEIGHT - 0.5, ARM_Y)   # across the street
		wood.generate_normals()
		wood.commit(m)
		if tex != "":
			var poster := _tool(PixelMaterials.panel(tex))
			for s: float in [1.0, -1.0]:
				RealStreetDecor.face_quad(poster, Vector2.ZERO, Vector2(0.0, s), RealStreetDecor.POSTER_SIZE.x, POSTER_Y, POSTER_Y + RealStreetDecor.POSTER_SIZE.y, 0.15)
			poster.commit(m)
		_cache[key] = m
	return _cache[key]


## Three wires from the pole at z = 0 to the next at z = 1, sagging in the middle; the instance scales z to the span's length.
static func span() -> ArrayMesh:
	if not _cache.has("span"):
		var m := ArrayMesh.new()
		var wire := _tool(PixelMaterials.flat(Color(RealStreetDecor.WIRE)))
		for k: float in [-0.65, 0.0, 0.65]:
			var top := ARM_Y + (0.25 if k == 0.0 else 0.0)
			RealStreetDecor._wire(wire, Vector3(k, top, 0.0), Vector3(k, top, 1.0))
		wire.generate_normals()
		wire.commit(m)
		_cache["span"] = m
	return _cache["span"]


## A pair of trainers tied by their laces over the middle wire, centred on the instance's origin.
static func sneaker() -> ArrayMesh:
	if not _cache.has("sneaker"):
		var m := ArrayMesh.new()
		var shoe := _tool(PixelMaterials.flat(Color("#ececec")))
		var y := ARM_Y + 0.25 - RealStreetDecor.WIRE_SAG - 0.35
		RealLandmarks._obox(shoe, Vector2(0.0, 0.12), Vector2.RIGHT, Vector2(0.14, 0.05), y, y + 0.1)
		RealLandmarks._obox(shoe, Vector2(0.0, -0.12), Vector2.RIGHT, Vector2(0.14, 0.05), y - 0.05, y + 0.05)
		RealLandmarks._obox(shoe, Vector2.ZERO, Vector2(0.0, 1.0), Vector2(0.15, 0.01), y + 0.1, y + 0.35)
		shoe.generate_normals()
		shoe.commit(m)
		_cache["sneaker"] = m
	return _cache["sneaker"]


static func _tool(material: Material) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	return st
