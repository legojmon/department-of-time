class_name ToolArmModifier
extends SkeletonModifier3D
## Holds the right forearm out in front, the way the T-01 is carried, and turns the head to
## where the wearer looks, on top of whatever animation plays. The elbow stays by the ribs
## and the forearm follows [member pitch]. Belongs after [AgingPoseModifier], whose stoop it
## keeps. The skeleton faces +Z, so the wearer's right is -X.

## From the shoulder to the elbow, and the forearm at a level look.
const ELBOW: Vector3 = Vector3(-0.3, -0.93, -0.12)
const FOREARM: Vector3 = Vector3(0.16, 0.1, 1.0)
## Shares of the look's pitch that the forearm, the neck and the head take.
const FOREARM_SHARE: float = 0.85
const NECK_SHARE: float = 0.3
const HEAD_SHARE: float = 0.45

## Up and down look in radians, up positive.
var pitch: float = 0.0
## Turn of the forearm about its own length in radians: the back of the hand up.
var roll: float = 0.0
## Where the wrist is, in skeleton space, looking along -Z down the forearm.
var wrist: Transform3D = Transform3D.IDENTITY

var _upper: int = -1
var _lower: int = -1
var _hand: int = -1
var _neck: int = -1
var _head: int = -1


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if _upper < 0:
		_upper = skeleton.find_bone("upperarm_r")
		_lower = skeleton.find_bone("lowerarm_r")
		_hand = skeleton.find_bone("hand_r")
		_neck = skeleton.find_bone("neck_01")
		_head = skeleton.find_bone("head")
	if mini(mini(_upper, _lower), mini(_hand, _head)) < 0:
		return
	_turn(skeleton, _neck, -pitch * NECK_SHARE)
	_turn(skeleton, _head, -pitch * HEAD_SHARE)
	_aim(skeleton, _upper, _lower, ELBOW.normalized(), 0.0)
	var along: Vector3 = FOREARM.normalized().rotated(Vector3.RIGHT, -pitch * FOREARM_SHARE)
	_aim(skeleton, _lower, _hand, along, roll)
	var at: Vector3 = skeleton.get_bone_global_pose(_hand).origin
	wrist = Transform3D(Basis.looking_at(along, Vector3.UP), at)


## Points [param bone] so that its [param child] lies along [param direction].
static func _aim(
	skeleton: Skeleton3D, bone: int, child: int, direction: Vector3, twist: float
) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	var now: Vector3 = (skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	pose.basis = Basis(direction, twist) * Basis(Quaternion(now, direction)) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)


static func _turn(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.RIGHT, angle) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
