extends RefCounted
## The caller owns each generated room and its transform.

const MODULES := {
	"ribwell": preload("modules/Ribwell.gd"),
	"transfer": preload("modules/Transfer.gd"),
}
const TITLES := {
	"ribwell":"Арочный лестничный колодец",
	"transfer":"Крытый пересадочный атриум",
}


static func generate(id: String, seed_value: int, with_collision := true) -> Node3D:
	var builder: GDScript = MODULES.get(id)
	if builder == null:
		push_error("Unknown MegaPost interior: %s" % id)
		return null
	var room := Node3D.new()
	room.name = id.capitalize().replace(" ","")
	room.set_meta("interior_id", id)
	room.set_meta("layout_seed",seed_value)
	builder.build(room,seed_value,with_collision)
	return room
