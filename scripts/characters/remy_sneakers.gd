class_name RemySneakers
extends RefCounted
## Puts the supplied sneakers (assets/models/props/sneakers.glb, built by tools/godot/build_sneakers.gd) on Remy's feet: each shoe rides on its
## foot bone, sized to his foot (ankle to toe tip plus a heel and a little room) and laid on the floor in the rest pose. His own Mixamo shoes are hidden.
## Design: design/gdd/remy_sneakers.md.

const SOURCE := "res://assets/models/props/sneakers.glb"
const SIDES := {"L": ["mixamorig_LeftFoot", "mixamorig_LeftToe_End"], "R": ["mixamorig_RightFoot", "mixamorig_RightToe_End"]}
## Metres: how far the heel of the shoe sits behind the ankle bone, and the room a shoe has beyond the toe tip.
const HEEL_BEHIND := 0.065
const TOE_ROOM := 0.02
const NODE_PREFIX := "Sneaker"
## Metres above the floor: a short sock covers the ankle from the shoe's collar up, so no bare ankle shows above the high-tops.
const SOCK_BOTTOM := 0.05
const SOCK_TOP := 0.235
const SOCK_RADIUS := [0.043, 0.049]   # at the bottom and at the top
const SOCK_COLOUR := Color("#e9e6dd")


## The sock's cylinder, standing on the floor under the ankle (model frame), as {centre, height}.
static func sock_fit(foot: Vector3, floor_y: float) -> Dictionary:
	return {"centre": Vector3(foot.x, floor_y + (SOCK_BOTTOM + SOCK_TOP) * 0.5, foot.z), "height": SOCK_TOP - SOCK_BOTTOM}


static func make_sock() -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = SOCK_RADIUS[0]
	cyl.top_radius = SOCK_RADIUS[1]
	cyl.height = SOCK_TOP - SOCK_BOTTOM
	cyl.radial_segments = 16
	cyl.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SOCK_COLOUR
	mat.roughness = 1.0
	cyl.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Sock"
	mi.mesh = cyl
	return mi


## A shoe's size and place from the bones: {length, centre, forward} in the model's own frame (y up), the sole on y = floor.
static func fit(foot: Vector3, toe_end: Vector3, floor_y: float) -> Dictionary:
	var flat := Vector3(toe_end.x - foot.x, 0.0, toe_end.z - foot.z)
	var forward := flat.normalized()
	var length := flat.length() + HEEL_BEHIND + TOE_ROOM
	var centre := foot + forward * (length * 0.5 - HEEL_BEHIND)
	centre.y = floor_y
	return {"length": length, "centre": centre, "forward": forward}


## The shoe's transform in its foot bone's space for a fit, with `bone` the bone's rest transform in the model's frame.
static func local_transform(fitted: Dictionary, bone: Transform3D) -> Transform3D:
	var forward: Vector3 = fitted.forward
	var up := Vector3.UP
	var length: float = fitted.length
	var basis := Basis(up.cross(forward) * length, up * length, forward * length)
	return bone.affine_inverse() * Transform3D(basis, fitted.centre)


## Puts both sneakers on `skeleton` (a RemyModel's) and hides the Mixamo shoes. Returns the two shoe nodes, or [] if the file or bones are missing.
static func wear(model: Node3D, skeleton: Skeleton3D, floor_y := 0.0) -> Array[Node3D]:
	var worn: Array[Node3D] = []
	var scene := load(SOURCE) as PackedScene
	if scene == null or skeleton == null:
		return worn
	var pair := scene.instantiate()
	var rel := model.global_transform.affine_inverse() * skeleton.global_transform   # skeleton space -> the model's frame
	for side: String in SIDES:
		var foot_i := skeleton.find_bone(SIDES[side][0])
		var toe_i := skeleton.find_bone(SIDES[side][1])
		var shoe := pair.get_node_or_null("sneaker_" + side) as MeshInstance3D
		if foot_i < 0 or toe_i < 0 or shoe == null:
			continue
		var bone := rel * skeleton.get_bone_global_rest(foot_i)
		var toe := rel * skeleton.get_bone_global_rest(toe_i)
		var local := local_transform(fit(bone.origin, toe.origin, floor_y), bone)
		var attach := BoneAttachment3D.new()
		attach.name = NODE_PREFIX + side
		attach.bone_name = SIDES[side][0]
		skeleton.add_child(attach)
		pair.remove_child(shoe)
		shoe.owner = null
		shoe.transform = local
		shoe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		attach.add_child(shoe)
		var sock := make_sock()
		var sf := sock_fit(bone.origin, floor_y)
		sock.transform = bone.affine_inverse() * Transform3D(Basis(), sf.centre)
		attach.add_child(sock)
		worn.append(attach)
	pair.free()
	return worn
