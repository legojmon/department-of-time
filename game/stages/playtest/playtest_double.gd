class_name PlaytestDouble
extends Node3D
## The wearer as a mirror shows them: the ageing body in the bureau's suit, as tall and as old
## as the wearer is now, with the T-01 on the forearm. It copies the player every frame and
## is drawn only on [constant LAYER], which the eyes leave out.

const RIG: PackedScene = preload("res://entities/player/aging/player_aging_rig.tscn")
const TOOL: PackedScene = preload("res://entities/t01_tool/art/t01_art_rig.tscn")
## Render layer 8 `mirror_double`: seen by mirrors only.
const LAYER: int = 1 << 7
## Height of the model in metres, and how far down the forearm the wrist is on the tool.
const MODEL_STATURE_M: float = 1.74
const WRIST_M: float = 0.05
const WALK_FROM: float = 0.25
const STRIDE_SPEED: float = 1.35

var body: PlayerAgingRig

var _player: PlayerController
var _aging: PlaytestAging
var _skeleton: Skeleton3D
var _arm: ToolArmModifier
var _tool: Node3D
var _link: T01RigLink
var _motion: AnimationPlayer


## Becomes the double of [param player], whose body is [param aging].
func bind(player: PlayerController, aging: PlaytestAging) -> void:
	_player = player
	_aging = aging
	top_level = true
	body = RIG.instantiate() as PlayerAgingRig
	add_child(body)
	_skeleton = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_motion = body.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_arm = ToolArmModifier.new()
	_arm.name = "ToolArm"
	_skeleton.add_child(_arm)
	_tool = TOOL.instantiate() as Node3D
	_tool.set(&"first_person", false)
	_skeleton.add_child(_tool)
	(_tool.find_child("Arm", true, false) as Node3D).visible = false
	_link = T01RigLink.new(_tool)
	T01ModelBuilder.apply_layers(self, LAYER, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	# The eyes see the hands and the tool themselves, not the body around them.
	player.camera().cull_mask &= ~LAYER
	copy()


## Takes over where the player stands, looks and how old they are.
func copy() -> void:
	var eye: Camera3D = _player.camera()
	var ahead: Vector3 = -eye.global_basis.z
	var size: float = _aging.senescence.stature_m / MODEL_STATURE_M
	global_transform = Transform3D(
		Basis(Vector3.UP, atan2(ahead.x, ahead.z)).scaled(Vector3.ONE * size),
		_player.global_position
	)
	_arm.pitch = asin(clampf(ahead.y, -1.0, 1.0))
	if absf(body.age_years - _aging.age_years()) > 0.05:
		body.set_age_years(_aging.age_years())
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	var clip: StringName = &"walk" if speed > WALK_FROM else &"idle"
	if _motion.current_animation != clip:
		_motion.play(clip, 0.25)
	_motion.speed_scale = maxf(speed / STRIDE_SPEED, 0.5) if clip == &"walk" else 1.0
	_tool.transform = _arm.wrist.translated_local(Vector3(0.0, 0.0, WRIST_M))
	_link.sync(_player.t01())
