extends SceneTree
## Step 2 of the dog build (step 1 is tools/godot/dog_textures.gd, then `godot --headless --import`):
## turns the two supplied static dog models (art/source/dog_supplied.glb, rottweiler_supplied.glb) into rigged, animated game dogs
## assets/models/animals/dogs/lab.scn and rottweiler.scn.
##
## The supplied files have no skeleton and no animation, so this script
##   1. merges each model's meshes into one, bakes the UV transform, and cuts the triangle count (ImporterMesh LODs),
##   2. lays a quadruped skeleton over it (joint positions below, read off the silhouettes) and skins the vertices to it by distance,
##   3. for the Rottweiler (caught mid-stride) bakes a standing pose into the mesh so every dog stands on four straight legs,
##   4. scales and moves the dog to the game's frame (faces +Z, feet on y = 0, centred),
##   5. writes the animations the game uses: idle, walk, trot, lie and bark.
## Design: design/gdd/fauna_flora.md ("Dog models").
## Run: godot --headless --path . --script tools/godot/build_dogs.gd

const OUT_DIR := "res://assets/models/animals/dogs/"
const TARGET_TRIANGLES := {"lab": 9000, "rottweiler": 11000}
const UP := Vector3.UP

## Per model: the source file, the colour texture, the final scale and the skeleton, in the SOURCE model's own coordinates (metres-ish raw units,
## +Z the dog's front, +Y up, +X its left). Each bone is [name, parent, head, tail, radius]: the segment head->tail is what vertices are skinned to,
## the radius softens the blend. `stand` lists, for a mid-stride source, the legs to straighten (upper bone, lower bone).
const MODELS := {
	"lab": {
		"src": "res://art/source/dog_supplied.glb", "tex": "res://assets/models/animals/dogs/lab.png", "scale": 1.0,
		"bones": [
			["root", "", Vector3(0, -0.256, 0.45), Vector3(0, -0.256, 0.45), 0.0],
			["pelvis", "root", Vector3(0, 0.03, 0.33), Vector3(0, 0.05, 0.45), 0.11],
			["spine", "pelvis", Vector3(0, 0.05, 0.45), Vector3(0, 0.06, 0.62), 0.11],
			["chest", "spine", Vector3(0, 0.06, 0.62), Vector3(0, 0.08, 0.75), 0.11],
			["neck", "chest", Vector3(0, 0.08, 0.75), Vector3(0, 0.15, 0.83), 0.07],
			["head", "neck", Vector3(0, 0.15, 0.83), Vector3(0, 0.15, 0.93), 0.07],
			["tail1", "pelvis", Vector3(0, 0.11, 0.27), Vector3(0, 0.10, 0.14), 0.03],
			["tail2", "tail1", Vector3(0, 0.10, 0.14), Vector3(0, 0.07, 0.0), 0.03],
			["fL_up", "chest", Vector3(0.078, 0.02, 0.72), Vector3(0.078, -0.20, 0.71), 0.05],
			["fL_lo", "fL_up", Vector3(0.078, -0.20, 0.71), Vector3(0.078, -0.25, 0.70), 0.04],
			["fR_up", "chest", Vector3(-0.078, 0.02, 0.72), Vector3(-0.078, -0.20, 0.71), 0.05],
			["fR_lo", "fR_up", Vector3(-0.078, -0.20, 0.71), Vector3(-0.078, -0.25, 0.70), 0.04],
			["rL_up", "pelvis", Vector3(0.078, 0.03, 0.34), Vector3(0.078, -0.16, 0.27), 0.05],
			["rL_lo", "rL_up", Vector3(0.078, -0.16, 0.27), Vector3(0.078, -0.25, 0.29), 0.04],
			["rR_up", "pelvis", Vector3(-0.078, 0.03, 0.34), Vector3(-0.078, -0.16, 0.27), 0.05],
			["rR_lo", "rR_up", Vector3(-0.078, -0.16, 0.27), Vector3(-0.078, -0.25, 0.29), 0.04],
		],
		"stand": [],
	},
	"rottweiler": {
		"src": "res://art/source/rottweiler_supplied.glb", "tex": "res://assets/models/animals/dogs/rottweiler.png", "scale": 0.56,
		"bones": [
			["root", "", Vector3(0, -0.632, -0.0), Vector3(0, -0.632, -0.0), 0.0],
			["pelvis", "root", Vector3(0, 0.12, -0.55), Vector3(0, 0.15, -0.2), 0.2],
			["spine", "pelvis", Vector3(0, 0.15, -0.2), Vector3(0, 0.16, 0.2), 0.2],
			["chest", "spine", Vector3(0, 0.16, 0.2), Vector3(0, 0.18, 0.4), 0.2],
			["neck", "chest", Vector3(0, 0.18, 0.4), Vector3(0, 0.40, 0.62), 0.13],
			["head", "neck", Vector3(0, 0.40, 0.62), Vector3(0, 0.40, 0.93), 0.13],
			["tail1", "pelvis", Vector3(0, 0.35, -0.78), Vector3(0, 0.40, -0.95), 0.05],
			["fL_up", "chest", Vector3(0.16, -0.03, 0.30), Vector3(0.16, -0.45, 0.22), 0.09],
			["fL_lo", "fL_up", Vector3(0.16, -0.45, 0.22), Vector3(0.16, -0.62, 0.20), 0.07],
			["fR_up", "chest", Vector3(-0.17, -0.03, 0.34), Vector3(-0.17, -0.46, 0.54), 0.09],
			["fR_lo", "fR_up", Vector3(-0.17, -0.46, 0.54), Vector3(-0.17, -0.62, 0.62), 0.07],
			["rL_up", "pelvis", Vector3(0.12, 0.0, -0.62), Vector3(0.12, -0.42, -0.80), 0.1],
			["rL_lo", "rL_up", Vector3(0.12, -0.42, -0.80), Vector3(0.12, -0.62, -0.88), 0.07],
			["rR_up", "pelvis", Vector3(-0.16, 0.0, -0.62), Vector3(-0.16, -0.42, -0.55), 0.1],
			["rR_lo", "rR_up", Vector3(-0.16, -0.42, -0.55), Vector3(-0.16, -0.62, -0.58), 0.07],
		],
		"stand": ["fL", "fR", "rL", "rR"],
	},
}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for key: String in MODELS:
		_build(key, MODELS[key])
	quit()


# --- source geometry --------------------------------------------------------------------------------------------------

## Every mesh of the source file merged into one set of arrays, in the file's world space, with the material's UV transform baked in.
func _load_source(path: String) -> Dictionary:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		return {}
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
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var mat := m.mesh.surface_get_material(s) as BaseMaterial3D
			var us := Vector2.ONE
			var uo := Vector2.ZERO
			if mat:
				us = Vector2(mat.uv1_scale.x, mat.uv1_scale.y)
				uo = Vector2(mat.uv1_offset.x, mat.uv1_offset.y)
			var base := verts.size()
			for i in v.size():
				verts.append(gt * v[i])
				norms.append((gt.basis * n[i]).normalized())
				uvs.append(uv[i] * us + uo)
			for i in ix:
				idx.append(base + i)
	root3.free()
	return {"v": verts, "n": norms, "uv": uvs, "i": idx}


## Cuts the triangle count to about `target` with the importer's LOD generator, returning compact arrays.
func _decimate(src: Dictionary, target: int) -> Dictionary:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = src.v
	arrays[Mesh.ARRAY_NORMAL] = src.n
	arrays[Mesh.ARRAY_TEX_UV] = src.uv
	arrays[Mesh.ARRAY_INDEX] = src.i
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	im.generate_lods(25.0, 25.0, [])
	var pick := -1
	var best := 0
	for l in im.get_surface_lod_count(0):
		var tris := im.get_surface_lod_indices(0, l).size() / 3
		print("B   lod ", l, " triangles ", tris)
		if tris <= target and tris > best:
			best = tris
			pick = l
	var full := im.get_surface_arrays(0)
	var ix: PackedInt32Array = im.get_surface_lod_indices(0, pick) if pick >= 0 else full[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = full[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = full[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = full[Mesh.ARRAY_TEX_UV]
	var remap := {}
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var nuv := PackedVector2Array()
	var nix := PackedInt32Array()
	for i in ix:
		if not remap.has(i):
			remap[i] = nv.size()
			nv.append(v[i])
			nn.append(n[i])
			nuv.append(uv[i])
		nix.append(remap[i])
	print("B   kept ", nix.size() / 3, " triangles, ", nv.size(), " vertices")
	return {"v": nv, "n": nn, "uv": nuv, "i": nix}


# --- skeleton, skinning and the standing pose -----------------------------------------------------------------------

static func _segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.000001:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))


## Up to four bones per vertex, weighted by closeness to the bone's segment.
func _skin(verts: PackedVector3Array, bones: Array) -> Dictionary:
	var ids := PackedInt32Array()
	var wts := PackedFloat32Array()
	for p in verts:
		var cand: Array = []
		for bi in bones.size():
			var b: Array = bones[bi]
			if float(b[4]) <= 0.0:
				continue
			var d := _segment_distance(p, b[2], b[3])
			cand.append([1.0 / pow(d * d + float(b[4]) * float(b[4]), 2.5), bi])
		cand.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		var total := 0.0
		for k in 4:
			total += float(cand[k][0])
		for k in 4:
			ids.append(int(cand[k][1]))
			wts.append(float(cand[k][0]) / total)
	return {"ids": ids, "wts": wts}


## Rotation about the X axis (the dog's side-to-side axis) that turns the direction `d` (y, z) to point straight down.
static func _down_angle(d: Vector3) -> float:
	return wrapf(PI - atan2(d.z, d.y), -PI, PI)


## Bakes a standing pose into the mesh: the legs named in `legs` are straightened to hang vertically from their joints.
## Returns the skeleton with its leg joints moved along with the legs (the bones keep their segments in the new, standing pose).
func _stand(verts: PackedVector3Array, norms: PackedVector3Array, skin: Dictionary, bones: Array, legs: Array) -> Array:
	var index := {}
	for bi in bones.size():
		index[bones[bi][0]] = bi
	var mats: Array = []
	mats.resize(bones.size())
	for bi in bones.size():
		mats[bi] = Transform3D()
	for leg: String in legs:
		var up: Array = bones[index[leg + "_up"]]
		var lo: Array = bones[index[leg + "_lo"]]
		var a_up := _down_angle(up[3] - up[2])
		var a_lo := _down_angle(lo[3] - lo[2])
		var m_up := _about(up[2], a_up)
		mats[index[leg + "_up"]] = m_up
		# the lower bone turns about its own joint, after its parent has carried it along
		mats[index[leg + "_lo"]] = m_up * _about(lo[2], a_lo - a_up)
	var ids: PackedInt32Array = skin.ids
	var wts: PackedFloat32Array = skin.wts
	for i in verts.size():
		var pos := Vector3.ZERO
		var nrm := Vector3.ZERO
		for k in 4:
			var m: Transform3D = mats[ids[i * 4 + k]]
			pos += (m * verts[i]) * wts[i * 4 + k]
			nrm += (m.basis * norms[i]) * wts[i * 4 + k]
		verts[i] = pos
		norms[i] = nrm.normalized()
	var moved: Array = []
	for bi in bones.size():
		var b: Array = bones[bi]
		var parent_m: Transform3D = mats[index[b[1]]] if b[1] != "" else Transform3D()
		moved.append([b[0], b[1], parent_m * (b[2] as Vector3), (mats[bi] as Transform3D) * (b[3] as Vector3), b[4]])
	return moved


static func _about(pivot: Vector3, angle: float) -> Transform3D:
	var r := Basis(Vector3.RIGHT, angle)
	return Transform3D(r, pivot - r * pivot)


# --- animation -------------------------------------------------------------------------------------------------------

static func _swing(forward_deg: float) -> Quaternion:   # forward positive: a leg hanging down swings toward +Z
	return Quaternion(Vector3.RIGHT, deg_to_rad(-forward_deg))


static func _pitch_up(deg: float) -> Quaternion:   # nose up positive
	return Quaternion(Vector3.RIGHT, deg_to_rad(-deg))


static func _yaw(deg: float) -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(deg))


func _track(anim: Animation, bone: String, rot: bool = true) -> int:
	var t := anim.add_track(Animation.TYPE_ROTATION_3D if rot else Animation.TYPE_POSITION_3D)
	anim.track_set_path(t, NodePath("Skeleton3D:" + bone))
	return t


## `fn` is called with (time fraction 0..1) and returns {bone: Quaternion} (and optionally "root_y": float).
func _bake(anim: Animation, names: Array, length: float, keys: int, fn: Callable) -> void:
	anim.length = length
	var tracks := {}
	for n: String in names:
		tracks[n] = _track(anim, n)
	var root_t := _track(anim, "root", false)
	for k in keys + 1:
		var f := float(k) / keys
		var pose: Dictionary = fn.call(f)
		for n: String in names:
			var q: Quaternion = pose.get(n, Quaternion.IDENTITY)
			anim.rotation_track_insert_key(tracks[n], f * length, q)
		anim.position_track_insert_key(root_t, f * length, Vector3(0, float(pose.get("root_y", 0.0)), 0))


## A leg's pose at gait phase `ph` (0..1): the upper bone swings forward and back, the lower one tucks while the leg is coming forward.
func _leg(pose: Dictionary, leg: String, ph: float, swing: float, tuck: float) -> void:
	var s := sin(TAU * ph)
	var lift := maxf(0.0, cos(TAU * ph))
	pose[leg + "_up"] = _swing(swing * s)
	pose[leg + "_lo"] = _swing(-tuck * lift)


## Gait speeds the cycles are timed for (m/s): a foot travels 2 L sin(A) back during the stance half of a cycle of period T, so the body moves at 4 L sin(A) / T.
const WALK_SPEED := 1.0
const TROT_SPEED := 2.4


func _make_animations(player: AnimationPlayer, names: Array, height: float, leg: float) -> void:
	var lib := AnimationLibrary.new()
	var k := 1.0
	var walk_period := 4.0 * leg * sin(deg_to_rad(28.0)) / WALK_SPEED
	var trot_period := maxf(0.3, 4.0 * leg * sin(deg_to_rad(38.0)) / TROT_SPEED)
	print("B   leg ", leg, " walk period ", walk_period, " trot period ", trot_period)
	# idle: breathing, a slow tail wag, the head turning a little
	var idle := Animation.new()
	_bake(idle, names, 3.0, 12, func(f: float) -> Dictionary:
		var p := {}
		p["chest"] = _pitch_up(0.8 * sin(TAU * f))
		p["head"] = _yaw(6.0 * sin(TAU * f)) * _pitch_up(2.0 * sin(TAU * f * 2.0))
		p["tail1"] = _yaw(10.0 * sin(TAU * f * 2.0))
		p["tail2"] = _yaw(14.0 * sin(TAU * f * 2.0 - 0.8))
		return p)
	idle.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation("idle", idle)
	# walk: a four-beat gait, left hind, left fore, right hind, right fore
	var walk := Animation.new()
	_bake(walk, names, walk_period, 20, func(f: float) -> Dictionary:
		var p := {}
		_leg(p, "rL", f + 0.0, 26.0 * k, 32.0)
		_leg(p, "fL", f + 0.25, 28.0 * k, 32.0)
		_leg(p, "rR", f + 0.5, 26.0 * k, 32.0)
		_leg(p, "fR", f + 0.75, 28.0 * k, 32.0)
		p["pelvis"] = _pitch_up(1.5 * sin(TAU * f * 2.0)) * _yaw(2.5 * sin(TAU * f))
		p["spine"] = _yaw(-3.0 * sin(TAU * f))
		p["neck"] = _pitch_up(2.5 * sin(TAU * f * 2.0 + 1.0))
		p["head"] = _pitch_up(-2.0 * sin(TAU * f * 2.0 + 1.0))
		p["tail1"] = _yaw(12.0 * sin(TAU * f + 0.6))
		p["tail2"] = _yaw(16.0 * sin(TAU * f - 0.2))
		p["root_y"] = 0.008 * k * (1.0 - absf(sin(TAU * f * 2.0)))
		return p)
	walk.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation("walk", walk)
	# trot: diagonal pairs together, faster and wider, a little spring in the body
	var trot := Animation.new()
	_bake(trot, names, trot_period, 16, func(f: float) -> Dictionary:
		var p := {}
		_leg(p, "fL", f + 0.0, 38.0 * k, 46.0)
		_leg(p, "rR", f + 0.0, 36.0 * k, 46.0)
		_leg(p, "fR", f + 0.5, 38.0 * k, 46.0)
		_leg(p, "rL", f + 0.5, 36.0 * k, 46.0)
		p["pelvis"] = _pitch_up(2.5 * sin(TAU * f * 2.0 + 0.5))
		p["spine"] = _pitch_up(-1.5 * sin(TAU * f * 2.0 + 0.5))
		p["neck"] = _pitch_up(3.0 * sin(TAU * f * 2.0 + 1.5))
		p["head"] = _pitch_up(-3.0 * sin(TAU * f * 2.0 + 1.5))
		p["tail1"] = _yaw(8.0 * sin(TAU * f))
		p["tail2"] = _yaw(10.0 * sin(TAU * f - 0.5))
		p["root_y"] = 0.014 * k * absf(sin(TAU * f * 2.0))
		return p)
	trot.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation("trot", trot)
	# lie: down on its belly, forepaws out in front, hind legs tucked, head up and breathing
	var lie := Animation.new()
	_bake(lie, names, 3.0, 12, func(f: float) -> Dictionary:
		var p := {}
		p["root_y"] = -height * 0.27
		p["fL_up"] = _swing(72.0)
		p["fR_up"] = _swing(72.0)
		p["fL_lo"] = _swing(8.0)
		p["fR_lo"] = _swing(8.0)
		p["rL_up"] = _swing(62.0)
		p["rR_up"] = _swing(62.0)
		p["rL_lo"] = _swing(-135.0)
		p["rR_lo"] = _swing(-135.0)
		p["pelvis"] = _pitch_up(-4.0)
		p["chest"] = _pitch_up(0.8 * sin(TAU * f))
		p["neck"] = _pitch_up(8.0)
		p["head"] = _pitch_up(-6.0 + 2.0 * sin(TAU * f))
		p["tail1"] = _yaw(8.0 * sin(TAU * f * 1.0))
		return p)
	lie.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation("lie", lie)
	# bark: the head snaps up and back down
	var bark := Animation.new()
	_bake(bark, names, 0.45, 9, func(f: float) -> Dictionary:
		var s := sin(PI * f)
		var p := {}
		p["neck"] = _pitch_up(16.0 * s)
		p["head"] = _pitch_up(14.0 * s)
		p["chest"] = _pitch_up(-3.0 * s)
		p["spine"] = _pitch_up(-2.0 * s)
		p["tail1"] = _pitch_up(15.0 * s)
		return p)
	bark.loop_mode = Animation.LOOP_NONE
	lib.add_animation("bark", bark)
	player.add_animation_library("", lib)


# --- assembly ----------------------------------------------------------------------------------------------------------

func _build(key: String, def: Dictionary) -> void:
	print("B == ", key)
	var src := _load_source(def.src)
	if src.is_empty():
		printerr("B cannot read ", def.src)
		return
	print("B   source ", src.i.size() / 3, " triangles")
	var mesh_data := _decimate(src, int(TARGET_TRIANGLES[key]))
	var verts: PackedVector3Array = mesh_data.v
	var norms: PackedVector3Array = mesh_data.n
	var bones: Array = def.bones
	var skin := _skin(verts, bones)
	if not (def.stand as Array).is_empty():
		bones = _stand(verts, norms, skin, bones, def.stand)
	# game frame: feet on y = 0, centred on x and z, scaled
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	var s := float(def.scale)
	var pivot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for i in verts.size():
		verts[i] = (verts[i] - pivot) * s
	# bone positions in the same frame (the standing pose moved the legs' heads only along their own pivots, which stay put)
	var heads: Array[Vector3] = []
	for b: Array in bones:
		heads.append(((b[2] as Vector3) - pivot) * s)
	var height := box.size.y * s
	print("B   size ", box.size * s)
	# the skeleton
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	var index := {}
	for bi in bones.size():
		var b: Array = bones[bi]
		skel.add_bone(b[0])
		index[b[0]] = bi
	var names: Array = []
	for bi in bones.size():
		var b: Array = bones[bi]
		if b[1] != "":
			skel.set_bone_parent(bi, index[b[1]])
		var parent_head := heads[index[b[1]]] if b[1] != "" else Vector3.ZERO
		skel.set_bone_rest(bi, Transform3D(Basis(), heads[bi] - parent_head))
		if bi > 0:
			names.append(b[0])
	skel.reset_bone_poses()
	# the mesh, skinned
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = mesh_data.uv
	arrays[Mesh.ARRAY_INDEX] = mesh_data.i
	arrays[Mesh.ARRAY_BONES] = skin.ids
	arrays[Mesh.ARRAY_WEIGHTS] = skin.wts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(def.tex)
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	mesh.custom_aabb = AABB(Vector3(-0.8, -0.1, -1.0), Vector3(1.6, height + 0.4, 2.0))
	var skin_res := Skin.new()
	for bi in bones.size():
		skin_res.add_bind(bi, Transform3D(Basis(), heads[bi]).affine_inverse())
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	mi.skin = skin_res
	var root := Node3D.new()
	root.name = "Dog"
	root.add_child(skel)
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	_make_animations(player, names, height, heads[index["fL_up"]].y)
	for n in [skel, mi, player]:
		(n as Node).owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	var path := OUT_DIR + key + ".scn"
	print("B   wrote ", path, " err ", ResourceSaver.save(packed, path))
	root.free()
