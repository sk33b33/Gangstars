class_name AimPoseModifier
extends SkeletonModifier3D
## Runs after the animation (design/gdd/aim_pose.md). The Mixamo Pistol_Aim clip stands the gun arm across the chest, about 40
## degrees off the way the body faces, so the arms, hands and the crosshair pointed in different directions.
## While aiming this twists the spine so the gun arm points along `frame`'s forward, and tilts it up or down with the camera.
##
## `frame` is the node whose forward (`forward`, in its own space) and up the character should aim along; the RemyModel itself.

## 0 = walking (nothing changes), 1 = fully aiming. RemyModel eases it with its aim blend.
var weight := 0.0
## The camera's pitch in radians, positive looking up.
var pitch := 0.0
var frame: Node3D
var forward := Vector3(0, 0, -1)
## Tuning (the largest twist and tilt, and how much of the twist the head gives back so it keeps looking ahead).
@export_range(0.0, 90.0) var max_twist_degrees := 75.0
@export_range(0.0, 60.0) var max_pitch_degrees := 40.0
@export_range(0.0, 1.0) var head_keeps_looking := 0.8
## How much of the camera's pitch the torso takes (the gun itself follows the full pitch, see RemyPlayerModel).
@export_range(0.0, 1.0) var pitch_follow := 1.0

var _spine: PackedInt32Array
var _neck: PackedInt32Array
var _arm := -1
var _hand := -1


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null or frame == null or weight <= 0.001:
		return
	if _arm < 0:
		_find_bones(skel)
		if _arm < 0:
			return
	var to_skel := skel.global_transform.affine_inverse().basis * frame.global_basis   # frame axes expressed in skeleton space
	var up := (to_skel * Vector3.UP).normalized()
	var fwd := (to_skel * forward).normalized()
	var side := fwd.cross(up).normalized()   # the character's right, whichever way the skeleton is scaled or turned
	var arm_dir := skel.get_bone_global_pose(_hand).origin - skel.get_bone_global_pose(_arm).origin
	var twist := AimPose.limited(AimPose.yaw_to_forward(arm_dir, fwd, up), deg_to_rad(max_twist_degrees), weight)
	var tilt := AimPose.limited(pitch * pitch_follow, deg_to_rad(max_pitch_degrees), weight)
	var n := _spine.size()
	for bone in _spine:
		_turn(skel, bone, up, twist / n)
		_turn(skel, bone, side, tilt / n)
	for bone in _neck:   # the head gives the twist and tilt back so it still looks where the gun points
		_turn(skel, bone, up, -twist * head_keeps_looking / _neck.size())
		_turn(skel, bone, side, -tilt * head_keeps_looking / _neck.size())


## Turns a bone about the skeleton-space `axis` through its own origin, keeping its children attached (they follow the chain).
func _turn(skel: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	if is_zero_approx(angle):
		return
	var global := skel.get_bone_global_pose(bone)
	var turned := Transform3D(Basis(axis, angle) * global.basis, global.origin)
	var parent := skel.get_bone_parent(bone)
	var parent_global := skel.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
	var local := parent_global.affine_inverse() * turned
	skel.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())


func _find_bones(skel: Skeleton3D) -> void:
	_arm = skel.find_bone(AimPose.ARM_BONE)
	_hand = skel.find_bone(AimPose.HAND_BONE)
	_spine = PackedInt32Array()
	for name in AimPose.SPINE_BONES:
		var i := skel.find_bone(name)
		if i >= 0:
			_spine.append(i)
	_neck = PackedInt32Array()
	for name in AimPose.NECK_BONES:
		var i := skel.find_bone(name)
		if i >= 0:
			_neck.append(i)
	if _spine.is_empty() or _hand < 0:
		_arm = -1
