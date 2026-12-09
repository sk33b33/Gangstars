class_name AimPose
extends RefCounted
## The numbers behind Remy's aim stance (design/gdd/aim_pose.md): how far to twist the torso so the gun arm points the way the
## character faces, and how to share a turn between the three spine bones. Plain maths, no scene: AimPoseModifier applies it.

const SPINE_BONES: Array[String] = ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]
const ARM_BONE := "mixamorig_RightArm"
const HAND_BONE := "mixamorig_RightHand"
const NECK_BONES: Array[String] = ["mixamorig_Neck", "mixamorig_Head"]


## The signed angle (radians, about `up`) that turns `dir` (flattened onto the ground) to point along `forward`.
## Positive turns counter-clockwise seen from above. 0 when `dir` is straight up or down (no heading to correct).
static func yaw_to_forward(dir: Vector3, forward: Vector3, up: Vector3 = Vector3.UP) -> float:
	var flat := dir - up * dir.dot(up)
	var fwd := forward - up * forward.dot(up)
	if flat.length() < 0.001 or fwd.length() < 0.001:
		return 0.0
	return flat.normalized().signed_angle_to(fwd.normalized(), up)


## The elevation (radians, positive up) of `dir` above the ground plane whose normal is `up`.
static func elevation(dir: Vector3, up: Vector3 = Vector3.UP) -> float:
	if dir.length() < 0.001:
		return 0.0
	return asin(clampf(dir.normalized().dot(up), -1.0, 1.0))


## `angle` limited to +-`limit`, then scaled by `weight` (0 = not aiming, 1 = fully aiming).
static func limited(angle: float, limit: float, weight: float) -> float:
	return clampf(angle, -limit, limit) * clampf(weight, 0.0, 1.0)
