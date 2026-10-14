extends CanvasLayer

const HOTBAR_KEYS: Array[int] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]

func _ready() -> void:
	PlayerInventory.inventory_updated.connect(equip_selected_hotbar_item)
	PlayerInventory.hotbar_selection_changed.connect(equip_selected_hotbar_item)
	equip_selected_hotbar_item()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		var inv = $inventory
		var anim_player = inv.get_node_or_null("AnimationPlayer")
		
		if not inv.visible:
			# Hacemos visible el inventario y reproducimos la animación "openbook"
			inv.visible = true
			if anim_player and anim_player.has_animation("openbook"):
				anim_player.play("openbook")
		else:
			inv.visible = false
			
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var slot_index := HOTBAR_KEYS.find(event.keycode)
		if slot_index >= 0:
			PlayerInventory.select_hotbar_slot(slot_index)
			return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		use_selected_hotbar_item()

func slot_gui_input(event: InputEvent, slot: Panel, is_hotbar: bool, slot_index: int) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return

	if PlayerInventory.held_item != null:
		var moved: bool = PlayerInventory.move_item(
			PlayerInventory.held_from_hotbar,
			PlayerInventory.held_from_index,
			is_hotbar,
			slot_index
		)
		if moved:
			PlayerInventory.held_item.queue_free()
			PlayerInventory.held_item = null
			if is_hotbar:
				PlayerInventory.select_hotbar_slot(slot_index)
		else:
			cancel_item_drag()
		return

	if is_hotbar and not event.shift_pressed:
		PlayerInventory.select_hotbar_slot(slot_index)
		return

	var source_data: Dictionary = PlayerInventory.hotbar if is_hotbar else PlayerInventory.inventory
	if not source_data.has(slot_index) or slot.item == null:
		return

	PlayerInventory.held_from_hotbar = is_hotbar
	PlayerInventory.held_from_index = slot_index
	PlayerInventory.held_item = slot.pickfromslot()
	add_child(PlayerInventory.held_item)
	PlayerInventory.held_item.position = get_viewport().get_mouse_position()

func _process(_delta: float) -> void:
	if PlayerInventory.held_item != null:
		PlayerInventory.held_item.position = get_viewport().get_mouse_position()

func _unhandled_input(event: InputEvent) -> void:
	if PlayerInventory.held_item != null and event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			cancel_item_drag()

func cancel_item_drag() -> void:
	if PlayerInventory.held_item == null:
		return
	PlayerInventory.held_item.queue_free()
	PlayerInventory.held_item = null
	PlayerInventory.inventory_updated.emit()

func use_selected_hotbar_item() -> void:
	if PlayerInventory.held_item != null:
		return

	var slot_index: int = PlayerInventory.selected_hotbar_slot
	if not PlayerInventory.hotbar.has(slot_index):
		return

	var item_name: String = PlayerInventory.hotbar[slot_index][0]
	if not Jsondata.item_data.has(item_name):
		printerr("No hay datos JSON para el objeto: ", item_name)
		return

	var item_data: Dictionary = Jsondata.item_data[item_name]
	if item_data.get("itemcategory", "") != "consumable":
		return

	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.has_method("apply_consumable"):
		printerr("No se encontró un jugador capaz de usar consumibles.")
		return
	if player.apply_consumable(item_data):
		PlayerInventory.consume_hotbar_item(slot_index)

func equip_selected_hotbar_item() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not player.has_method("equip_item"):
		return

	var slot_index: int = PlayerInventory.selected_hotbar_slot
	if PlayerInventory.hotbar.has(slot_index):
		var item_name: String = PlayerInventory.hotbar[slot_index][0]
		if Jsondata.item_data.has(item_name):
			player.equip_item(item_name, Jsondata.item_data[item_name])
			return
	player.equip_item("", {})
