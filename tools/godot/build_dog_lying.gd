extends SceneTree
## Builds the lying Labrador (assets/models/animals/dogs/lab_lying.scn) from the supplied static model
## (art/source/lab_lying_supplied.glb, "Golden Labrador (Laying Down)", CC BY-NC 4.0): moved so it lies on y = 0, centred, facing +Z, scaled to
## the standing Labrador's size. DogModel shows it in place of the standing rig while a Labrador lies down.
## Run after tools/godot/dog_textures.gd and `godot --headless --import`. Design: design/gdd/fauna_flora.md ("Dog models").
const SRC := "res://art/source/lab_lying_supplied.glb"
const TEX := "res://assets/models/animals/dogs/lab_lying.png"
const OUT := "res://assets/models/animals/dogs/lab_lying.scn"
const SCALE := 1.4   # the supplied dog is about 0.5 m long, a smaller dog than the standing Labrador


func _initialize() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(SRC, st) != OK:
		printerr("L cannot read ", SRC)
		quit()
		return
	var root3 := doc.generate_scene(st)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for mi in root3.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var gt := Transform3D()
		var nd: Node = m
		while nd != null and nd != root3.get_parent():
			if nd is Node3D:
				gt = (nd as Node3D).transform * gt
			nd = nd.get_parent()
		var arr := m.mesh.surface_get_arrays(0)
		var base := verts.size()
		for i in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			verts.append(gt * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
			norms.append((gt.basis * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i]).normalized())
			uvs.append((arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i])
		for i in arr[Mesh.ARRAY_INDEX] as PackedInt32Array:
			idx.append(base + i)
	root3.free()
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	var pivot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for i in verts.size():
		verts[i] = (verts[i] - pivot) * SCALE
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(TEX)
	mat.roughness = 0.9
	mesh.surface_set_material(0, mat)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh
	var root := Node3D.new()
	root.name = "DogLying"
	root.add_child(body)
	body.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	print("L size ", box.size * SCALE, " triangles ", idx.size() / 3, " wrote ", ResourceSaver.save(packed, OUT))
	root.free()
	quit()
