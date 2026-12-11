class_name ParkedCarBatcher
extends RefCounted
## Static batching for parked cars (design/gdd/performance.md, "Merging parked cars").
## A parked car is ~20 MeshInstance3D draws (body surfaces, 4 wheels, lamps, details), and a
## street has a hundred of them. This folds every opaque mesh of the parked cars under a chunk
## into one mesh per (40 m cell, material, shadow mode, view range). Cars that move (traffic,
## the player's car) are never passed here: they animate wheels, steering and lights.
## Left alone: other transparent meshes (shadow blobs, windscreen rain), labels, particles,
## skinned meshes and hidden nodes.

const CELL := 80.0
## Materials that something changes at runtime (rain, night lamps): merged by identity only.
const KEEP_NAMES := ["ScreenDrops", "DashGlow", "Blob", "BrakeGlow"]


## Merges the parked cars that are direct children of `root`. Returns {cars, from, into}.
static func merge(root: Node3D) -> Dictionary:
	var groups := {}
	var cars := 0
	var from := 0
	var sigs := {}   # signature -> the material that stands for it
	for child in root.get_children():
		if not _is_car(child):
			continue
		var pivot := child as Node3D
		cars += 1
		var cell := Vector2i(floori(pivot.position.x / CELL), floori(pivot.position.z / CELL))
		var stack: Array = [pivot]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			var mi := n as MeshInstance3D
			if mi == null or not _mergeable(mi):
				continue
			var xf := _relative(mi, root)
			var any := false
			for s in mi.mesh.get_surface_count():
				var mat := _material_of(mi, s)
				if mat == null or _transparent(mat):
					continue
				var key := [cell, _canonical(mat, sigs), mi.cast_shadow, mi.visibility_range_end]
				groups.get_or_add(key, []).append([mi.mesh, s, xf])
				any = true
				from += 1
			if any:
				mi.set_meta("_batched", mi.mesh.get_surface_count())
	var into := 0
	for key in groups:
		var list: Array = groups[key]
		var st := SurfaceTool.new()
		for item: Array in list:
			st.append_from(item[0], item[1], item[2])
		var merged := MeshInstance3D.new()
		merged.name = "ParkedCars_%d" % into
		merged.mesh = st.commit()
		merged.material_override = key[1]
		merged.cast_shadow = key[2]
		merged.visibility_range_end = key[3]
		root.add_child(merged)
		into += 1
	_drop_merged(root)
	return {"cars": cars, "from": from, "into": into}


## Takes the merged surfaces out of the source meshes: a mesh left with nothing is removed, one
## that still has glass (transparent) is rebuilt with only those surfaces, so nothing draws twice.
static func _drop_merged(root: Node3D) -> void:
	for child in root.get_children():
		if not _is_car(child):
			continue
		for node in child.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if not mi.has_meta("_batched"):
				continue
			var keep: Array[int] = []
			for s in mi.mesh.get_surface_count():
				var mat := _material_of(mi, s)
				if mat == null or _transparent(mat):
					keep.append(s)
			if keep.is_empty():
				mi.get_parent().remove_child(mi)
				mi.free()
				continue
			mi.remove_meta("_batched")
			if keep.size() == mi.mesh.get_surface_count():
				continue
			var rest := ArrayMesh.new()
			var mats: Array = []
			for s in keep:
				var m := mi.mesh
				rest.add_surface_from_arrays(m.surface_get_primitive_type(s), m.surface_get_arrays(s))
				mats.append(_material_of(mi, s))
			mi.mesh = rest
			for i in mats.size():
				if mi.material_override == null:
					mi.set_surface_override_material(i, mats[i])


## A car pivot from VehicleLibrary.build (its name is only "Body_<model>" for the first one: Godot renames repeats).
static func _is_car(node: Node) -> bool:
	return node is Node3D and node.has_meta("model") and node.has_meta("tilt")


static func _mergeable(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or not mi.visible or mi.skin != null:
		return false
	return not KEEP_NAMES.has(String(mi.name))


static func _material_of(mi: MeshInstance3D, surface: int) -> Material:
	if mi.material_override != null:
		return mi.material_override
	var over := mi.get_surface_override_material(surface)
	return over if over != null else mi.mesh.surface_get_material(surface)


## True for a see-through material that must stay a separate draw. The shared car glass never
## changes at runtime, so it merges too (one blended mesh per cell instead of one per car).
static func _transparent(mat: Material) -> bool:
	if mat == VehicleLibrary.glass() or mat == VehicleLibrary.tint():
		return false
	var b := mat as BaseMaterial3D
	return b != null and b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


## The transform of `node` relative to `root`, without needing either to be in the tree.
static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Plain per-car materials with the same look are one material. Shared and runtime-changing
## ones (rain, lamps) have a resource path or a texture and stay as they are.
static func _canonical(mat: Material, sigs: Dictionary) -> Material:
	var b := mat as StandardMaterial3D
	if b == null or b.albedo_texture != null or b.resource_path != "" or b.emission_texture != null:
		return mat
	var sig := "%s|%s|%s|%.3f|%.3f|%.3f|%.3f|%s|%d|%d|%d" % [b.albedo_color, b.emission_enabled, b.emission, b.emission_energy_multiplier, b.roughness, b.metallic, b.clearcoat, b.vertex_color_use_as_albedo, b.shading_mode, b.cull_mode, b.transparency]
	if not sigs.has(sig):
		sigs[sig] = mat
	return sigs[sig]
