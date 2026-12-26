class_name PlaytestSound
extends RefCounted
## Gives a play-test room its sounds: steps, the T-01, what is knocked over or used, the room's
## own hum, and hearing that dulls with the wearer's age.


## Adds a director to [param room] and starts it. [param room] may be a place without objects
## (the street, the shaft); then only the wearer and the hum of [param bed] are heard.
static func attach(
	room: Node3D, player: PlayerController, aging: PlaytestAging, bed: StringName = &"bed_room"
) -> SfxDirector:
	var sfx: SfxDirector = SfxDirector.new()
	sfx.name = "Sound"
	sfx.bed = bed
	room.add_child(sfx)
	sfx.bind(player, room as StageRoot)
	aging.senescence.attach_hearing(SfxDirector.WORLD_BUS)
	for node: Node in room.get_tree().get_nodes_in_group(PlaytestLift.GROUP):
		if room.is_ancestor_of(node):
			_watch_lift(sfx, node as PlaytestLift)
	return sfx


## The lift's doors, and the hum of the shaft once it is on its way.
static func _watch_lift(sfx: SfxDirector, lift: PlaytestLift) -> void:
	var doors: Vector3 = lift.global_position + Vector3.UP * PlaytestLift.HEIGHT * 0.5
	lift.opening.connect(sfx.play_at.bind(&"door_open", doors, -5.0))
	lift.closing.connect(sfx.play_at.bind(&"door_close", doors, -5.0))
	lift.boarded.connect(sfx.set_bed.bind(&"bed_shaft", 0.8))
