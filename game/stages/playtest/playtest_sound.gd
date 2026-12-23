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
	return sfx
