extends SceneTree
## Builds Remy's pistol, assets/models/weapons/remy_pistol.glb, from the "Sci-fi pistol" the owner supplied (art/source/sci_fi_pistol.glb, Eugen Vahrushin,
## CC BY 4.0, see docs/THIRD_PARTY.md). The source lies along X with the muzzle at -X and is in centimetres; the game's weapons point along +Z, are in
## metres, and are held by a grip point placed so that WeaponLibrary / RemyPlayerModel.PISTOL_IN_HAND puts the palm on the handle.
## Run headless:  godot --headless --path . --script tools/godot/build_remy_pistol.gd
## One mesh, "remy_pistol", a surface per material; WeaponLibrary.mesh("pistol", "remy") returns it.

const SRC := "res://art/source/sci_fi_pistol.glb"
const OUT := "res://assets/models/weapons/remy_pistol.glb"
const SCALE := 0.012   # 20% over true size: Remy's hands are big, so a true-size handle looked lost in them
## The palm's point on the handle in the source's own axes (x back along the slide, y up, z across): the back-strap, a third of the way down.
const GRIP := Vector3(4.2, -3.5, -2.91)
## Where that point goes in the game's gun space (up is y): 2 cm under the gun's middle, the same place the old pistol's grip had.
const GRIP_AT := Vector3(0.0, -0.02, 0.0)
const TEXTURE := 1024


func _shrink(t: Texture2D) -> Texture2D:
	if t == null:
		return null
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	if maxi(img.get_width(), img.get_height()) > TEXTURE:
		img.resize(TEXTURE, TEXTURE, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


func _to_game(p: Vector3) -> Vector3:
	var q := p - GRIP
	return Vector3(q.z, q.y, -q.x) * SCALE + GRIP_AT


func _initialize() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(SRC), state)
	var scene := doc.generate_scene(state)
	var tools := {}
	var mats := {}
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var nd: Node = mi
		while nd != null:
			if nd is Node3D:
				xf = (nd as Node3D).transform * xf
			nd = nd.get_parent()
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as StandardMaterial3D
			var key := src.resource_name if src else "m"
			if not mats.has(key):
				var m := StandardMaterial3D.new()
				m.resource_name = key
				m.albedo_color = src.albedo_color
				m.albedo_texture = _shrink(src.albedo_texture)
				if src.normal_texture != null:
					m.normal_enabled = true
					m.normal_texture = _shrink(src.normal_texture)
				m.metallic = 0.55
				m.roughness = 0.45
				mats[key] = m
				print("B material ", key, " tex ", src.albedo_texture != null, " normal ", src.normal_texture != null)
			if not tools.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[key] = st
			var st: SurfaceTool = tools[key]
			var arrays := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			for j: int in arrays[Mesh.ARRAY_INDEX]:
				var nn := xf.basis * n[j]
				st.set_normal(Vector3(nn.z, nn.y, -nn.x).normalized())
				st.set_uv(uv[j] if j < uv.size() else Vector2.ZERO)
				var g := _to_game(xf * v[j])
				st.add_vertex(g)
				box = AABB(g, Vector3.ZERO) if first else box.expand(g)
				first = false
	var mesh := ArrayMesh.new()
	for key in tools:
		var st: SurfaceTool = tools[key]
		st.index()
		st.generate_tangents()
		st.set_material(mats[key])
		st.commit(mesh)
	print("B box ", box)
	var root := Node3D.new()
	root.name = "remy_pistol_root"
	var out := MeshInstance3D.new()
	out.name = "remy_pistol"
	out.mesh = mesh
	root.add_child(out)
	out.owner = root
	var out_state := GLTFState.new()
	var out_doc := GLTFDocument.new()
	out_doc.append_from_scene(root, out_state)
	print("B wrote ", OUT, " err ", out_doc.write_to_filesystem(out_state, ProjectSettings.globalize_path(OUT)))
	quit()
