class_name PostalBiome
extends RefCounted
## Назначение района и характерные детали на уровне курьера.

const Grid := preload("res://world/gen/WorldGrid.gd")

enum Kind { LIVING, SORTING, ARCHIVE, INCIDENT, PNEUMATIC, GHOST, MACHINE, MONOLITH, WELL }
enum Surface { CONCRETE, STEEL, DARK, SIGNAL }

const NAMES := [
	"ЖИЛОЙ ЯРУС", "ГРУЗОВАЯ СОРТИРОВКА", "КАРАНТИННЫЙ АРХИВ",
	"ОТДЕЛ ПРОИСШЕСТВИЙ", "ПНЕВМОМАГИСТРАЛЬ", "ТОЧКА ИСЧЕЗНОВЕНИЯ",
	"МАШИННЫЙ ЗАЛ", "МОНОЛИТ", "ТРАНЗИТНЫЙ КОЛОДЕЦ",
]
const TINTS := [
	Color("#777681"), Color("#7d7563"), Color("#737e86"),
	Color("#655d65"), Color("#586d73"), Color("#534d62"),
	Color("#726b64"), Color("#555a65"), Color("#6e737c"),
]
const SIGNALS := [
	Color("#d7a572"), Color("#efaa52"), Color("#8fbcca"),
	Color("#db6755"), Color("#68baa9"), Color("#b497c5"),
	Color("#e99a69"), Color("#757c94"), Color("#b7b893"),
]


static func at_cell(cell: Vector3i, district: String) -> Kind:
	var sample := Grid.hash3(Grid.macroblock(cell), 913)
	match district:
		"АРХИВ":
			return Kind.INCIDENT if sample % 4 == 0 else Kind.ARCHIVE
		"СОРТИРОВКА":
			return Kind.SORTING
		"ПНЕВМОМАГИСТРАЛЬ":
			return Kind.GHOST if sample % 4 == 0 else Kind.PNEUMATIC
		"МАШИННЫЙ ЗАЛ":
			return Kind.MACHINE
		Grid.DISTRICT_MONOLITH:
			return Kind.MONOLITH
		Grid.DISTRICT_WELL:
			return Kind.WELL
	return Kind.LIVING


# Модули крепятся к стене по оси Z. Выступ от стены не превышает 0.5 м.
static func wall(id: Kind) -> Array[Array]:
	var pieces: Array[Array] = []
	match id:
		Kind.LIVING:
			for row in 3:
				for col in 4:
					var front := Vector3((col - 1.5) * 0.63, 1.05 + row * 0.39, 0.20)
					pieces.append([front, Vector3(0.54, 0.34, 0.38), Surface.STEEL])
					pieces.append([front + Vector3(0, 0.065, 0.197), Vector3(0.22, 0.045, 0.018),
						Surface.SIGNAL if (row + col) % 4 == 0 else Surface.DARK])
		Kind.SORTING:
			pieces.append([Vector3(0, 1.24, 0.16), Vector3(3.45, 0.60, 0.31), Surface.DARK])
			for i in 6:
				pieces.append([Vector3((i - 2.5) * 0.51, 1.29, 0.347),
					Vector3(0.33, 0.19, 0.065), Surface.STEEL])
			pieces.append([Vector3(0, 1.66, 0.21), Vector3(3.23, 0.115, 0.36), Surface.SIGNAL])
		Kind.ARCHIVE, Kind.INCIDENT:
			for i in 3:
				var x := (i - 1.0) * 0.83
				pieces.append([Vector3(x, 1.5, 0.16), Vector3(0.73, 2.74, 0.30), Surface.DARK])
				for y in [0.58, 1.15, 1.72, 2.29]:
					pieces.append([Vector3(x, y, 0.31), Vector3(0.58, 0.48, 0.07), Surface.STEEL])
					pieces.append([Vector3(x, y + 0.12, 0.35), Vector3(0.20, 0.047, 0.02),
						Surface.SIGNAL if id == Kind.INCIDENT and i == 1 else Surface.CONCRETE])
			if id == Kind.INCIDENT:
				for x in [-0.47, -0.16, 0.16, 0.47]:
					pieces.append([Vector3(x, 1.50, 0.43), Vector3(0.053, 2.8, 0.07), Surface.DARK])
		Kind.PNEUMATIC, Kind.MACHINE:
			for x in [-0.66, 0.66]:
				pieces.append([Vector3(x, 1.81, 0.19), Vector3(0.29, 2.75, 0.39), Surface.STEEL])
				for y in [0.92, 1.83, 2.64]:
					pieces.append([Vector3(x, y, 0.2), Vector3(0.43, 0.16, 0.48), Surface.DARK])
			pieces.append([Vector3(0.0, 1.57, 0.25), Vector3(0.86, 0.48, 0.40), Surface.DARK])
			pieces.append([Vector3(0.0, 1.57, 0.456), Vector3(0.46, 0.11, 0.022), Surface.SIGNAL])
		Kind.GHOST:
			pieces.append([Vector3(0, 1.78, 0.12), Vector3(1.83, 2.49, 0.24), Surface.DARK])
			for x in [-0.92, 0.92]:
				pieces.append([Vector3(x, 1.74, 0.27), Vector3(0.22, 2.63, 0.42), Surface.STEEL])
			for y in [2.48, 2.59, 2.70]:
				pieces.append([Vector3(0, y, 0.268), Vector3(1.20, 0.06, 0.06), Surface.SIGNAL])
			for y in [0.88, 1.37]:
				pieces.append([Vector3(0, y, 0.33), Vector3(1.35, 0.12, 0.28), Surface.STEEL])
			for x in [-0.64, 0.64]:
				pieces.append([Vector3(x, 1.12, 0.32), Vector3(0.10, 0.43, 0.26), Surface.STEEL])
			pieces.append([Vector3(0, 0.74, 0.36), Vector3(1.41, 0.17, 0.28), Surface.DARK])
	return pieces
