class_name StoryInteractable
extends StaticBody3D

enum Kind { RARE_NOTE, DISPATCHER_CORNELIUS, QUEUE_COURIER_NPC, ROUTE_BUREAU_INSPECTOR, LORE_TERMINAL }

@export var interactable_kind: Kind = Kind.RARE_NOTE
@export var custom_title: String = "Записка на бетоне"
@export_multiline var custom_text: String = ""

var blast_gate_to_open: NodePath

func get_prompt_text() -> String:
	match interactable_kind:
		Kind.RARE_NOTE:
			return "[E] Прочитать короткую записку: «" + custom_title + "»"
		Kind.DISPATCHER_CORNELIUS:
			return "[E] Корнелий — окно выдачи"
		Kind.QUEUE_COURIER_NPC:
			return "[E] Спросить курьера в очереди"
		Kind.ROUTE_BUREAU_INSPECTOR:
			return "[E] Подойти к окну 14"
		Kind.LORE_TERMINAL:
			return "[E] Проверить терминал учёта: " + custom_title
	return "[E] Осмотреть"

func interact_with_courier() -> void:
	match interactable_kind:
		Kind.RARE_NOTE:
			var txt: String = custom_text if not custom_text.is_empty() else GameManager.RARE_SHORT_NOTES.pick_random()
			JournalManager.record_letter_read(txt)
			GameManager.open_dialogue("ЗАПИСКА // " + custom_title, [txt], ["[1 / E] Убрать"])

		Kind.LORE_TERMINAL:
			GameManager.open_dialogue("ТЕРМИНАЛ // " + custom_title, [custom_text], ["[1 / E] Отойти"])

		Kind.QUEUE_COURIER_NPC:
			GameManager.open_dialogue("КУРЬЕР В ОЧЕРЕДИ", [custom_text], ["[1 / E] Идти дальше"])

		Kind.DISPATCHER_CORNELIUS:
			_handle_cornelius_dialogue()

		Kind.ROUTE_BUREAU_INSPECTOR:
			_handle_inspector_dialogue()

func _handle_cornelius_dialogue() -> void:
	if GameManager.story_phase == GameManager.StoryPhase.ACT1_INTRO_DISPATCH:
		GameManager.open_dialogue(
			"СТАРШИЙ СМЕНЫ КОРНЕЛИЙ (ЯРУС 12-C)",
			[
				"— Проснулся? Хорошо. Я Корнелий. Окно не закрывается — значит, день ещё идёт.",
				"— Две коробки по ярусу. Первую в отсек 14. Дверь откроешь сам, паллет внутри. Не бросай с лестницы.",
				"— И не вздумай вскрывать. Здесь и так слишком много вещей, которые никто не должен был услышать."
			],
			["[1 / E] Взять 1-ю посылку (Жилой Отсек #14)"],
			func():
				GameManager.story_phase = GameManager.StoryPhase.ACT1_LOCAL_DELIVERY_1
				GameManager.story_phase_changed.emit(
					GameManager.story_phase,
					"ЗАДАЧА (1/2): Дойдите до двери «SECTOR 12-C // ОТСЕК #14», откройте её [E], войдите внутрь и бросьте посылку [ЛКМ / G] на приёмный паллет."
				)
				var player: Node = get_tree().get_first_node_in_group("player_courier")
				var p := GameManager.assign_parcel("LOC-101", Vector3i(1, 0, 0))
				if player and player.has_method("give_new_parcel_to_hands"):
					player.give_new_parcel_to_hands(p)
		)
	elif GameManager.story_phase == GameManager.StoryPhase.ACT1_RETURN_FOR_2:
		GameManager.open_dialogue(
			"СТАРШИЙ СМЕНЫ КОРНЕЛИЙ (ЯРУС 12-C)",
			[
			"— Уже обратно? Значит, отсек не проглотил тебя.",
			"— Вторая жёлтая. Камера 22, дальше по галерее. Поставь мягко. После неё тебя зовут вниз."
			],
			["[1 / E] Взять 2-ю посылку (Сортировочная Камера #22)"],
			func():
				GameManager.story_phase = GameManager.StoryPhase.ACT1_LOCAL_DELIVERY_2
				GameManager.story_phase_changed.emit(
					GameManager.story_phase,
					"ЗАДАЧА (2/2): Откройте дверь «SECTOR 12-C // КАМЕРА #22» [E], войдите внутрь и аккуратно положите жёлтую посылку [ЛКМ / G] в зону приёма."
				)
				var player: Node = get_tree().get_first_node_in_group("player_courier")
				var p := GameManager.assign_parcel("LOC-102", Vector3i(2, 0, 1))
				if player and player.has_method("give_new_parcel_to_hands"):
					player.give_new_parcel_to_hands(p)
		)
	elif int(GameManager.story_phase) >= int(GameManager.StoryPhase.ACT2_TAKE_ELEVATOR_DOWN):
		GameManager.open_dialogue(
			"СТАРШИЙ СМЕНЫ КОРНЕЛИЙ (ЯРУС 12-C)",
			[
			"— В нашем округе для тебя всё. Внизу ждёт бюро.",
			"— Лифт в конце. 884-й… если услышишь своё имя там, не отвечай сразу."
			],
			["[1 / E] Понятно. Иду к лифту."]
		)
	else:
		GameManager.open_dialogue(
			"СТАРШИЙ СМЕНЫ КОРНЕЛИЙ",
			["«Сначала отнеси выданную посылку внутрь нужного отсека и сбрось её [ЛКМ / G] на паллет приёма! Если уронил коробку по дороге — подними её клавишей [E].»"],
			["[1 / E] Продолжить смену"]
		)

func _handle_inspector_dialogue() -> void:
	GameManager.open_dialogue(
		"СТАРШИЙ ИНСПЕКТОР БЮРО МАРШРУТОВ (ОКНО №14)",
		[
			"— Номер? 884. Понятно. У тебя лицо человека, который ещё помнит обратную дорогу.",
			"— Дальний маршрут: DEEP ZONE 9. Дверь будет синей. Внутри ищи паллету, не человека.",
			"— На верхних ретрансляторах ищи синий почтовый крюк. Нажми [F], когда увидишь его маркер: служебный трос дотянется до площадки.",
			"— Ворота откроются. Если не вернёшься к концу смены, я отмечу «доставлено». Так проще для всех."
		],
		["[1 / E] Принять Посылку Дальнего Следования и выйти в DEEP ZONE 9"],
		func():
			GameManager.story_phase = GameManager.StoryPhase.ACT3_DEEP_MEGASTRUCTURE
			GameManager.reveal_grapple_hint("upper_relay_hint")
			var cm: Node = get_tree().get_first_node_in_group("chunk_manager")
			if cm and cm.has_method("unlock_deep_zone_gate_and_assign_order"):
				cm.unlock_deep_zone_gate_and_assign_order()
	)
