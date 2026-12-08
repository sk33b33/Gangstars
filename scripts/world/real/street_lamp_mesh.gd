class_name StreetLampMesh
extends RefCounted
## The street light of the real map as one reusable mesh (a pole, its arm and the lamp head), so each lamp is a MultiMesh
## instance that can be knocked down (RealScenery). Same shape as it had when it was part of the chunk's mesh.

const POLE_HEIGHT := 5.0
const HEAD_Y := 4.85

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = ArrayMesh.new()
		var steel := SurfaceTool.new()
		steel.begin(Mesh.PRIMITIVE_TRIANGLES)
		RealChunkBuilder._box(steel, Vector3(0, 2.5, 0), Vector3(0.14, POLE_HEIGHT, 0.14))
		RealChunkBuilder._box(steel, Vector3(0, 4.95, 0), Vector3(0.9, 0.1, 0.1))
		steel.generate_normals()
		steel.set_material(PixelMaterials.flat(Color("#7d828c")))
		steel.commit(_mesh)
		var head := SurfaceTool.new()
		head.begin(Mesh.PRIMITIVE_TRIANGLES)
		RealChunkBuilder._box(head, Vector3(0, HEAD_Y, 0), Vector3(0.4, 0.12, 0.3))
		head.generate_normals()
		head.set_material(PixelMaterials.lamp())
		head.commit(_mesh)
	return _mesh
