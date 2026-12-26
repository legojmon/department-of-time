extends GdUnitTestSuite
## The lift behind every room: it opens for who walks up, leaves with them once, and its
## mirror shows them only while they can see it.

const PLAYER: PackedScene = preload("res://entities/player/player.tscn")
const LOBBY: Vector3 = Vector3(4.0, 3.8, 4.6)

var _place: Node3D
var _lift: PlaytestLift
var _player: PlayerController
var _aging: PlaytestAging
var _boarded: int = 0


func before_test() -> void:
	_boarded = 0
	_place = auto_free(Node3D.new())
	add_child(_place)
	_lift = PlaytestLobby.build(_place, Vector3.ZERO, LOBBY)
	_player = PLAYER.instantiate() as PlayerController
	_place.add_child(_player)
	_aging = PlaytestAging.new()
	_place.add_child(_aging)
	_aging.bind(_player)
	_lift.watch(_player, _aging)
	_lift.boarded.connect(func() -> void: _boarded += 1)
	_stand(-0.2)


func test_waits_shut_while_nobody_is_near() -> void:
	_player.global_position = Vector3(0.0, 0.0, 9.0)
	_run(3.0)
	assert_bool(_lift.is_open()).is_false()
	assert_bool(_mirror().active).is_false()


func test_opens_for_who_walks_up_and_shuts_behind_them() -> void:
	_stand(-3.0)
	_run(PlaytestLift.ARRIVE_S + PlaytestLift.DOOR_S + 0.1)
	assert_bool(_lift.is_open()).is_true()
	assert_bool(_mirror().active).is_true()
	_stand(3.0)
	_run(PlaytestLift.DOOR_S + 0.1)
	assert_bool(_lift.is_open()).is_false()
	assert_int(_boarded).is_equal(0)


func test_leaves_once_with_who_stands_inside() -> void:
	_stand(-3.0)
	_run(2.0)
	_stand(-LOBBY.z - 1.2)
	_run(PlaytestLift.DWELL_S * 0.5)
	assert_int(_boarded).is_equal(0)
	_run(PlaytestLift.DWELL_S + PlaytestLift.DOOR_S + 2.0)
	assert_int(_boarded).is_equal(1)
	assert_bool(_lift.is_open()).is_false()


func test_opens_again_for_who_steps_back_out() -> void:
	_stand(-3.0)
	_run(2.0)
	_stand(-LOBBY.z - 1.2)
	_run(PlaytestLift.DWELL_S + PlaytestLift.DOOR_S * 0.5)
	assert_bool(_lift.is_open()).is_false()
	_stand(-3.6)
	_run(PlaytestLift.DOOR_S + 0.1)
	assert_bool(_lift.is_open()).is_true()
	assert_int(_boarded).is_equal(0)


func test_the_double_is_as_old_as_the_wearer_and_hidden_from_their_eyes() -> void:
	_stand(-3.0)
	_run(2.0)
	_aging.set_age(72.0, true)
	var twin: PlaytestDouble = _mirror().get_node(^"Double") as PlaytestDouble
	twin.copy()
	assert_float(twin.body.age_years).is_equal_approx(72.0, 0.1)
	assert_int(_player.camera().cull_mask & PlaytestDouble.LAYER).is_equal(0)


func _stand(z: float) -> void:
	_player.global_position = Vector3(0.0, 0.0, z)


## Steps the lift alone for [param seconds], so the player stays where the test put them.
func _run(seconds: float) -> void:
	for step: int in ceili(seconds * 60.0):
		_lift._physics_process(1.0 / 60.0)


func _mirror() -> PlaytestMirror:
	return _lift.get_node(^"Mirror") as PlaytestMirror
