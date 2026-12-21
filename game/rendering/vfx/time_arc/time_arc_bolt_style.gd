class_name TimeArcBoltStyle
extends Resource
## Shape parameters of the bolts a [TimeArcBoltGenerator] builds. Ranges are inclusive; a
## [code]held_*[/code] / [code]transfer_*[/code] pair is blended by the arc's charge (0 while
## the arc is only held, 1 at full transfer).

@export_group("Main strand")
## Midpoint subdivision levels of the main strand: 2^levels segments.
@export_range(3, 6) var main_levels: int = 5
## Levels used from [member long_bolt_metres] on, so long arcs keep fine detail.
@export_range(3, 6) var long_main_levels: int = 6
## Arc length from which [member long_main_levels] applies.
@export var long_bolt_metres: float = 6.5
## First sideways offset as a share of the arc length.
@export var displacement: float = 0.085
## Cap of the first sideways offset in metres, for long arcs.
@export var max_displacement_metres: float = 0.34
## Each subdivision level scales the offset by this factor (0.5 = smooth, 0.7 = very jagged).
@export_range(0.3, 0.9) var roughness: float = 0.58
## Charge from which a second, thinner main strand braids along the first.
@export_range(0.0, 1.0) var second_main_charge: float = 0.35
## Width of the second main strand as a share of the first.
@export_range(0.1, 1.0) var second_main_width: float = 0.5

@export_group("Branches")
## Branches while held (x = min, y = max).
@export var held_branches: Vector2i = Vector2i(2, 4)
## Branches at full transfer.
@export var transfer_branches: Vector2i = Vector2i(4, 7)
## Subdivision levels of a branch.
@export_range(1, 4) var branch_levels: int = 3
## Branch length as a share of the arc length (x = min, y = max).
@export var branch_length: Vector2 = Vector2(0.07, 0.22)
## Cap of a branch length in metres.
@export var max_branch_metres: float = 1.1
## Angle between a branch and the main strand, degrees (x = min, y = max).
@export var branch_angle: Vector2 = Vector2(18.0, 55.0)
## First sideways offset of a branch as a share of its own length.
@export var branch_displacement: float = 0.2
## Share of the branches that fork back towards the muzzle instead of on towards the port.
@export_range(0.0, 1.0) var backward_branches: float = 0.25
## Width of a branch at its root as a share of the main strand (it tapers to its tip).
@export_range(0.05, 1.0) var branch_width: float = 0.42
## Twigs per branch while held.
@export var held_twigs: Vector2i = Vector2i(0, 1)
## Twigs per branch at full transfer.
@export var transfer_twigs: Vector2i = Vector2i(1, 2)

@export_group("Grips")
## Tendrils around the port while held.
@export var held_grips: Vector2i = Vector2i(2, 3)
## Tendrils around the port at full transfer.
@export var transfer_grips: Vector2i = Vector2i(3, 5)
## Grip length in metres (x = min, y = max).
@export var grip_metres: Vector2 = Vector2(0.1, 0.3)
## Tendrils at the muzzle (x = min, y = max).
@export var muzzle_grips: Vector2i = Vector2i(1, 2)
## Muzzle tendril length in metres.
@export var muzzle_grip_metres: Vector2 = Vector2(0.03, 0.08)


## Subdivision levels of the main strand of an arc [param length_m] long.
func main_levels_for(length_m: float) -> int:
	return long_main_levels if length_m >= long_bolt_metres else main_levels


## Branch count range for [param charge].
func branches_for(charge: float) -> Vector2i:
	return _blend(held_branches, transfer_branches, charge)


## Twig-per-branch range for [param charge].
func twigs_for(charge: float) -> Vector2i:
	return _blend(held_twigs, transfer_twigs, charge)


## Port grip range for [param charge].
func grips_for(charge: float) -> Vector2i:
	return _blend(held_grips, transfer_grips, charge)


## Problems that would make the generator misbehave; empty when the style is usable.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	var ranges: Array[Vector2i] = [
		held_branches,
		transfer_branches,
		held_twigs,
		transfer_twigs,
		held_grips,
		transfer_grips,
		muzzle_grips,
	]
	for pair: Vector2i in ranges:
		if pair.x < 0 or pair.y < pair.x:
			problems.append("count range %s must satisfy 0 <= min <= max" % pair)
	if long_main_levels < main_levels:
		problems.append("long_main_levels must not be below main_levels")
	if branch_length.x <= 0.0 or branch_length.y < branch_length.x:
		problems.append("branch_length must satisfy 0 < min <= max")
	if branch_angle.x < 0.0 or branch_angle.y < branch_angle.x:
		problems.append("branch_angle must satisfy 0 <= min <= max")
	if grip_metres.x <= 0.0 or grip_metres.y < grip_metres.x:
		problems.append("grip_metres must satisfy 0 < min <= max")
	if muzzle_grip_metres.x <= 0.0 or muzzle_grip_metres.y < muzzle_grip_metres.x:
		problems.append("muzzle_grip_metres must satisfy 0 < min <= max")
	if worst_case_points() > TimeArcBolt.MAX_POINTS:
		problems.append("the largest bolt needs more than %d points" % TimeArcBolt.MAX_POINTS)
	if worst_case_strands() > TimeArcBolt.MAX_STRANDS:
		problems.append("the largest bolt needs more than %d strands" % TimeArcBolt.MAX_STRANDS)
	return problems


## Points of the largest bolt this style can ask for (a long arc at full transfer).
func worst_case_points() -> int:
	var main: int = (1 << long_main_levels) + 1
	var branch: int = (1 << branch_levels) + 1
	var twig: int = (1 << twig_levels()) + 1
	var branches: int = maxi(held_branches.y, transfer_branches.y)
	var twigs: int = branches * maxi(held_twigs.y, transfer_twigs.y)
	var grips: int = maxi(held_grips.y, transfer_grips.y)
	return main * 2 + branches * branch + (twigs + grips) * twig + muzzle_grips.y * 3


## Strands of the largest bolt this style can ask for.
func worst_case_strands() -> int:
	var branches: int = maxi(held_branches.y, transfer_branches.y)
	var twigs: int = branches * maxi(held_twigs.y, transfer_twigs.y)
	return 2 + branches + twigs + maxi(held_grips.y, transfer_grips.y) + muzzle_grips.y


## Subdivision levels of twigs and grips: one below the branches, at least 1.
func twig_levels() -> int:
	return maxi(branch_levels - 1, 1)


static func _blend(held: Vector2i, transfer: Vector2i, charge: float) -> Vector2i:
	var k: float = clampf(charge, 0.0, 1.0)
	return Vector2i(
		roundi(lerpf(float(held.x), float(transfer.x), k)),
		roundi(lerpf(float(held.y), float(transfer.y), k))
	)
