extends SceneTree
## Builds Remy's sneakers, assets/models/props/sneakers.glb, from the pair the owner supplied (art/source/sneakers.glb, "sneakers" by abazibiz,
## CC BY 4.0, see docs/THIRD_PARTY.md): the pair is split into two shoes, each one 1 m long (the game scales it to Remy's foot), toes along +Z,
## the origin at the middle of the sole, the textures shrunk to 1024 px. Nodes: sneaker_L (for Remy's left foot) and sneaker_R.
## Run headless:  godot --headless --path . --script tools/godot/build_sneakers.gd
## Worn by RemySneakers (scripts/characters/remy_sneakers.gd).

const SRC := "res://art/source/sneakers.glb"
const OUT := "res://assets/models/props/sneakers.glb"
const TEXTURE := 1024


func _shrink(t: Texture2D) -> Texture2D:
	if t == null:
		return null
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(TEXTURE, TEXTURE, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


func _initialize() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(SRC), state)
	var mi: MeshInstance3D = doc.generate_scene(state).find_children("*", "MeshInstance3D", true, false)[0]
	var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.resource_name = "sneaker"
	mat.albedo_texture = _shrink(src.albedo_texture)
	if src.normal_texture != null:
		mat.normal_enabled = true
		mat.normal_texture = _shrink(src.normal_texture)
	mat.roughness = 0.8
	var arrays := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var root := Node3D.new()
	root.name = "sneakers"
	# the pair lies along X: x > 0 is the wearer's left (the shoes point along +Z, so their left is +X)
	for side in [["sneaker_L", 1.0], ["sneaker_R", -1.0]]:
		var tris: Array = []
		var box := AABB()
		var first := true
		for i in range(0, idx.size(), 3):
			var cx := (v[idx[i]].x + v[idx[i + 1]].x + v[idx[i + 2]].x) / 3.0
			if cx * float(side[1]) <= 0.0:
				continue
			tris.append(i)
			for k in 3:
				if first:
					box = AABB(v[idx[i + k]], Vector3.ZERO)
					first = false
				else:
					box = box.expand(v[idx[i + k]])
		var length := box.size.z
		var centre := Vector3(box.get_center().x, box.position.y, box.get_center().z)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in tris:
			for k in 3:
				var j := idx[i + k]
				st.set_normal(n[j])
				st.set_uv(uv[j])
				st.add_vertex((v[j] - centre) / length)
		st.index()
		st.generate_tangents()
		st.set_material(mat)
		var out := MeshInstance3D.new()
		out.name = side[0]
		out.mesh = st.commit()
		root.add_child(out)
		out.owner = root
		print("B ", side[0], " tris ", tris.size(), " size ", box.size / length, " length_units ", length)
	var out_state := GLTFState.new()
	var out_doc := GLTFDocument.new()
	out_doc.append_from_scene(root, out_state)
	print("B wrote ", OUT, " err ", out_doc.write_to_filesystem(out_state, ProjectSettings.globalize_path(OUT)))
	quit()
