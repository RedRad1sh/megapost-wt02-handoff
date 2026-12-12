class_name ParcelData
extends Resource
## Одна посылка без классов и таймеров: куда (ячейка мира) и что напечатано на квитанции.

## Цвет картона для руки, физической коробки и HUD.
const CARDBOARD := Color(0.68, 0.56, 0.38)

@export var id: String = "PKG-000"
@export var target_cell: Vector3i = Vector3i.ZERO
@export var target_address: String = ""
@export_multiline var note: String = ""
