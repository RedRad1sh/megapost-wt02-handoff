class_name WorldGrid
extends RefCounted
## Pure, scene-free description of the MegaPost lattice world.
## Everything is a deterministic function of (WORLD_SEED, coordinates); no RNG state.
##
## Cell: 24 x 8 x 24 m. Backbone node: x % 4 == 0, z % 4 == 0, y % 3 == 0 (floor-based, negatives ok).
## Macroblock (district): 4 x 6 x 4 cells.

const WORLD_SEED: int = 418273
const CELL_SIZE: Vector3 = Vector3(24, 8, 24)
const BACKBONE_STEP: Vector3i = Vector3i(4, 3, 4)
const MACRO_SIZE: Vector3i = Vector3i(4, 6, 4)
const MIN_BACKBONE_TIER_Y := -150
const MAX_BACKBONE_TIER_Y := 75

const DISTRICT_HOME := "ЖИЛОЙ"
const DISTRICT_WELL := "КОЛОДЕЦ"
const DISTRICT_MONOLITH := "МОНОЛИТ"
## Non-well districts, ordered so neighbouring noise values give related moods.
const NOISE_DISTRICTS: Array[String] = ["ЖИЛОЙ", "АРХИВ", "СОРТИРОВКА", "ПНЕВМОМАГИСТРАЛЬ", "МАШИННЫЙ ЗАЛ", "МОНОЛИТ"]
const HORIZONTAL_EDGE_KINDS: Array[String] = ["gallery", "bridge", "tunnel", "pipe"]

const _MASK31: int = 0x7FFFFFFF

static var _noise: FastNoiseLite = null


# ---------------------------------------------------------------- hashing

static func _mix(h: int) -> int:
	h = h & _MASK31
	h = (((h >> 16) ^ h) * 0x45d9f3b) & _MASK31
	h = (((h >> 16) ^ h) * 0x45d9f3b) & _MASK31
	h = ((h >> 16) ^ h) & _MASK31
	return h


## Deterministic non-negative 31-bit hash of a coordinate and salt.
static func hash3(v: Vector3i, salt: int) -> int:
	var h := _mix(WORLD_SEED ^ (salt * 0x9E3779B1))
	h = _mix(h ^ (v.x & _MASK31))
	h = _mix(h ^ ((v.y * 0x27d4eb2d) & _MASK31))
	h = _mix(h ^ ((v.z * 0x165667b1) & _MASK31))
	return h


# ---------------------------------------------------------------- lattice

static func _fdiv(v: int, step: int) -> int:
	return floori(float(v) / float(step))


static func _fsnap(v: int, step: int) -> int:
	return _fdiv(v, step) * step


static func is_backbone(cell: Vector3i) -> bool:
	return posmod(cell.x, 4) == 0 and posmod(cell.z, 4) == 0 and posmod(cell.y, 3) == 0


## Backbone node at the floor-snapped corner of the cell's macro step.
static func snap_backbone(cell: Vector3i) -> Vector3i:
	return Vector3i(_fsnap(cell.x, 4), _fsnap(cell.y, 3), _fsnap(cell.z, 4))


## World position of the floor surface of a cell.
static func node_pos(cell: Vector3i) -> Vector3:
	return Vector3(cell.x * CELL_SIZE.x, cell.y * CELL_SIZE.y, cell.z * CELL_SIZE.z)


static func vertical_backbone_bounds() -> Vector2i:
	return Vector2i(MIN_BACKBONE_TIER_Y, MAX_BACKBONE_TIER_Y)


static func vertical_tier_count() -> int:
	return int((MAX_BACKBONE_TIER_Y - MIN_BACKBONE_TIER_Y) / BACKBONE_STEP.y) + 1


static func is_vertical_boundary(cell: Vector3i) -> bool:
	return cell.y == MIN_BACKBONE_TIER_Y or cell.y == MAX_BACKBONE_TIER_Y


## Backbone cell: its 6 backbone neighbours (always present, never removed).
## Other cell: backbone attachments (snapped corner + next along X + next along Z).
static func edges(cell: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	if is_backbone(cell):
		out.append(cell + Vector3i(4, 0, 0))
		out.append(cell + Vector3i(-4, 0, 0))
		out.append(cell + Vector3i(0, 0, 4))
		out.append(cell + Vector3i(0, 0, -4))
		out.append(cell + Vector3i(0, 3, 0))
		out.append(cell + Vector3i(0, -3, 0))
	else:
		var base := snap_backbone(cell)
		out.append(base)
		out.append(base + Vector3i(4, 0, 0))
		out.append(base + Vector3i(0, 0, 4))
	return out


## "shaft" for vertical edges; horizontal: gallery/bridge/tunnel/pipe by hash of the unordered pair.
## КОЛОДЕЦ forces "bridge", МОНОЛИТ forces "tunnel" (КОЛОДЕЦ wins on a boundary).
static func edge_kind(a: Vector3i, b: Vector3i) -> String:
	if a.x == b.x and a.z == b.z:
		return "shaft"
	var lo := a if a < b else b
	var hi := b if a < b else a
	var da := district(lo)
	var db := district(hi)
	if da == DISTRICT_WELL or db == DISTRICT_WELL:
		return "bridge"
	if da == DISTRICT_MONOLITH or db == DISTRICT_MONOLITH:
		return "tunnel"
	var h := hash3(lo, hash3(hi, 3))
	return HORIZONTAL_EDGE_KINDS[h % HORIZONTAL_EDGE_KINDS.size()]


# ---------------------------------------------------------------- districts

static func macroblock(cell: Vector3i) -> Vector3i:
	return Vector3i(_fdiv(cell.x, MACRO_SIZE.x), _fdiv(cell.y, MACRO_SIZE.y), _fdiv(cell.z, MACRO_SIZE.z))


static func macro_connector_cells(m: Vector3i) -> Array[Vector3i]:
	var h := hash3(m, 173)
	if h % 8 != 0:
		return []
	var along_x := (h >> 3) % 2 == 0
	var a := m * MACRO_SIZE + Vector3i(3, 1 + ((h >> 4) % 2) * 3, 2) if along_x else m * MACRO_SIZE + Vector3i(2, 1 + ((h >> 4) % 2) * 3, 3)
	var b := a + (Vector3i.RIGHT if along_x else Vector3i.BACK)
	if a.y < MIN_BACKBONE_TIER_Y or a.y + 1 >= MAX_BACKBONE_TIER_Y:
		return []
	if district(a) in [DISTRICT_WELL, DISTRICT_MONOLITH] or district(b) in [DISTRICT_WELL, DISTRICT_MONOLITH]:
		return []
	return [a, b]


static func has_macro_connector(cell: Vector3i, step: Vector3i) -> bool:
	var owner := macroblock(cell if step.x > 0 or step.z > 0 else cell + step)
	var pair := macro_connector_cells(owner)
	return pair.size() == 2 and ((pair[0] == cell and pair[1] == cell + step) or (pair[1] == cell and pair[0] == cell + step))


static func _get_noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = WORLD_SEED
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.18
		_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	return _noise


static func district(cell: Vector3i) -> String:
	var m := macroblock(cell)
	if m == Vector3i.ZERO:
		return DISTRICT_HOME
	if hash3(m, 7) % 3 == 0:
		return DISTRICT_WELL
	var n := _get_noise().get_noise_3d(float(m.x), float(m.y) * 1.5, float(m.z))
	var t := clampf(n * 0.8 + 0.5, 0.0, 0.9999)
	var jitter := (float(hash3(m, 11) % 1000) / 1000.0 - 0.5) * 0.6
	var idx := clampi(int(floor(t * NOISE_DISTRICTS.size() + jitter)), 0, NOISE_DISTRICTS.size() - 1)
	return NOISE_DISTRICTS[idx]


# ---------------------------------------------------------------- postal zones


static func postal_zone(cell: Vector3i) -> String:
	var tier := snap_backbone(cell).y
	if tier <= -135:
		return "LOWER_TRANSIT"
	if tier <= -60:
		return "HEAVY_SORTING"
	if tier <= 0:
		return "RESIDENTIAL_SERVICE"
	if tier <= 36:
		return "MACHINE_CORE"
	if tier <= 60:
		return "ARCHIVE_ADMIN"
	if tier < MAX_BACKBONE_TIER_Y:
		return "HIGH_RISE_EXCHANGE"
	return "UPPER_NETWORK"


static func postal_zone_profile(cell: Vector3i) -> Dictionary:
	var zone := postal_zone(cell)
	var m := macroblock(cell)
	var horizontal := hash3(Vector3i(m.x, 0, m.z), 211)
	var density := 0.65 + float(horizontal % 7) * 0.06
	var infrastructure: String = {
		"LOWER_TRANSIT": "deep-route bridges, freight lifts and transit pylons",
		"HEAVY_SORTING": "sorting conveyors, parcel cranes and bulk transfer decks",
		"RESIDENTIAL_SERVICE": "courier housing, service counters and inhabited courts",
		"MACHINE_CORE": "pneumatic power halls, turbines and maintenance galleries",
		"ARCHIVE_ADMIN": "records stacks, registry offices and archive atriums",
		"HIGH_RISE_EXCHANGE": "skybridges, aerial sorting relays and suspended mail exchanges",
		"UPPER_NETWORK": "antenna relays, upper mail depots and observation decks",
	}.get(zone, "postal service infrastructure")
	var profiles: Array[String] = ["exchange_tower", "truss_tower", "archive_stack", "machine_spine", "service_stack", "void_bridge"]
	var mass_profile: String = profiles[int((hash3(cell, 219) + horizontal) % profiles.size())]
	return {
		"name": zone,
		"district": district(cell),
		"vertical_band": snap_backbone(cell).y,
		"density": density,
		"mass_profile": mass_profile,
		"infrastructure": infrastructure,
	}


static func zone_transition_kind(a: Vector3i, b: Vector3i) -> String:
	var za := postal_zone(a)
	var zb := postal_zone(b)
	if za == zb:
		return "same_postal_zone"
	if a.x == b.x and a.z == b.z:
		return "vertical_postal_boundary"
	return "horizontal_postal_boundary"


# ---------------------------------------------------------------- addressing

## "БП-<block 4>/<tier signed 5>-<cell 5>", e.g. "БП-0417/-0007-28391".
static func address(cell: Vector3i) -> String:
	var m := macroblock(cell)
	var block := hash3(Vector3i(m.x, 0, m.z), 13) % 10000
	var number := hash3(cell, 17) % 100000
	return "БП-%04d/%+05d-%05d" % [block, cell.y, number]


# ---------------------------------------------------------------- routing

## BFS over backbone nodes from snap(a) to snap(b), bounded to their AABB grown by one backbone step.
## Returns backbone cells inclusive of both endpoints, or [] if unreachable.
static func find_path(a: Vector3i, b: Vector3i) -> Array[Vector3i]:
	var start := snap_backbone(a)
	var goal := snap_backbone(b)
	if start.y < MIN_BACKBONE_TIER_Y or start.y > MAX_BACKBONE_TIER_Y or goal.y < MIN_BACKBONE_TIER_Y or goal.y > MAX_BACKBONE_TIER_Y:
		return []
	var result: Array[Vector3i] = []
	var lo := Vector3i(mini(start.x, goal.x), mini(start.y, goal.y), mini(start.z, goal.z)) - BACKBONE_STEP
	var hi := Vector3i(maxi(start.x, goal.x), maxi(start.y, goal.y), maxi(start.z, goal.z)) + BACKBONE_STEP
	var parent := {start: start}
	var queue: Array[Vector3i] = [start]
	var head := 0
	var found := start == goal
	while head < queue.size() and not found:
		var cur: Vector3i = queue[head]
		head += 1
		for nxt in edges(cur):
			if parent.has(nxt):
				continue
			if nxt.x < lo.x or nxt.y < lo.y or nxt.z < lo.z or nxt.x > hi.x or nxt.y > hi.y or nxt.z > hi.z:
				continue
			parent[nxt] = cur
			if nxt == goal:
				found = true
				break
			queue.append(nxt)
	if not found:
		return result
	var c := goal
	while c != start:
		result.append(c)
		c = parent[c]
	result.append(start)
	result.reverse()
	return result


## Deterministic backbone destination 600–1500 m from origin, tier within ±20.
static func choose_destination(seed_value: int) -> Vector3i:
	for attempt in range(64):
		var key := Vector3i(seed_value & _MASK31, attempt, 0)
		var tier := (hash3(key, 21) % 76 - 50) * 3  # -150..75, multiple of 3
		var radius := 650.0 + float(hash3(key, 22) % 10000) / 10000.0 * 750.0
		var angle := float(hash3(key, 23) % 100000) / 100000.0 * TAU
		var cx := roundi(cos(angle) * radius / CELL_SIZE.x / 4.0) * 4
		var cz := roundi(sin(angle) * radius / CELL_SIZE.z / 4.0) * 4
		var cell := Vector3i(cx, tier, cz)
		var dist := node_pos(cell).length()
		if dist >= 600.0 and dist <= 1500.0 and cell.y >= MIN_BACKBONE_TIER_Y and cell.y <= MAX_BACKBONE_TIER_Y:
			return cell
	return Vector3i(48, 0, 0)  # 1152 m along +X
