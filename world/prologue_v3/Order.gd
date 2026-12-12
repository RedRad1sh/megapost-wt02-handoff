extends Node
## Scene-owned clock. Neither the receiver, nor the player, nor a streamed
## chunk can issue a second parcel or advance time a second time.
signal changed
signal accepted
const ID := "884/12-C/6-B"
const ADDRESS := "6-Б · Приёмная"
const NEXT := "Зона 9 · Следующий адрес"
const END := 20.0 # includes the last optional line
var state := "counter"
var elapsed := 0.0
var checkpoint := &"Start"
var events := {}
var active_seconds := 0.0
var site_id := ""
var path := ""
var courier: CharacterBody3D
var parcel := ParcelData.new()
var _last_write := 0.0

func setup(actor: CharacterBody3D, location: String, slot: String, resume: bool) -> void:
	courier = actor
	site_id = location
	path = slot
	parcel.id = ID
	parcel.target_address = ADDRESS
	if resume and FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		var data: Variant = file.get_var(false) if file else null
		if data is Dictionary and data.get("site") == site_id and data.get("id") == ID:
			if data.get("state") in ["counter","ready","intake","done"]:
				state = data.state
				elapsed = clampf(float(data.get("intake_elapsed_s",0)),0,END)
				if state in ["intake","done"]:
					state = "done" if elapsed >= 8.0 else "intake"
				checkpoint = StringName(data.get("checkpoint","Start"))
				events = data.get("events",{})
				active_seconds = data.get("active",0.0)
	if state == "ready":
		courier.give_new_parcel_to_hands(parcel)
	_last_write = elapsed

func snapshot() -> Dictionary:
	return {"id":ID,"site":site_id,"state":state,"intake_elapsed_s":elapsed,
		"checkpoint":checkpoint,"events":events.duplicate(),"active":active_seconds}

func save() -> void:
	if path.is_empty():
		return
	var file := FileAccess.open(path + ".tmp",FileAccess.WRITE)
	if not file:
		push_error("V3: cannot open scenario save")
		return
	file.store_var(snapshot())
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		push_error("V3: cannot commit scenario save")
	else:
		_last_write = elapsed

func _exit_tree() -> void:
	save()

func mark(key: String) -> bool:
	if events.has(key):
		return false
	events[key] = true
	save()
	return true

func take() -> bool:
	if state != "counter" or courier.is_holding_something:
		return false
	state = "ready"
	courier.give_new_parcel_to_hands(parcel)
	save()
	changed.emit()
	return true

func can_place(receiver: StringName) -> bool:
	return receiver == &"6-B" and state == "ready" and courier.held_parcel_data == parcel

func place_at_receiver(receiver: StringName) -> bool:
	if not can_place(receiver):
		return false
	state = "intake"
	elapsed = 0.0
	courier.release_at_tray()
	checkpoint = &"Receiver"
	save()
	changed.emit()
	return true

func tick(delta: float) -> void:
	if state not in ["intake","done"] or elapsed >= END or delta <= 0.0:
		return
	elapsed = minf(END, elapsed + delta)
	if elapsed >= 8.0 and state == "intake":
		state = "done"
		save()
		changed.emit()
		accepted.emit()
	elif elapsed - _last_write >= 0.25 or elapsed >= END:
		save()

func address() -> String:
	match state:
		"counter": return "12-С · Выдача"
		"done": return NEXT
		_: return ADDRESS
