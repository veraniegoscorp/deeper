extends Node

signal inventory_updated
signal hotbar_selection_changed

var inventory: Dictionary = {}
var hotbar: Dictionary = {}
var selected_hotbar_slot: int = 0
var held_item: Node2D
var held_from_hotbar: bool = false
var held_from_index: int = -1

const NUM_INVENTORY_SLOTS: int = 12
const NUM_HOTBAR_SLOTS: int = 5

func add_item(item_name: String, item_quantity: int) -> void:
	if item_quantity <= 0 or not Jsondata.item_data.has(item_name):
		printerr("No se puede agregar el objeto: ", item_name)
		return

	var stack_size := int(Jsondata.item_data[item_name].get("stacksize", 1))
	var remaining := item_quantity
	var changed := false

	for slot_index in inventory:
		var slot_data: Array = inventory[slot_index]
		if slot_data[0] != item_name:
			continue

		var available := stack_size - int(slot_data[1])
		if available <= 0:
			continue

		var amount_to_add: int = min(available, remaining)
		slot_data[1] += amount_to_add
		remaining -= amount_to_add
		changed = true
		if remaining == 0:
			break

	for slot_index in range(NUM_INVENTORY_SLOTS):
		if remaining == 0:
			break
		if inventory.has(slot_index):
			continue

		var amount_to_add: int = min(stack_size, remaining)
		inventory[slot_index] = [item_name, amount_to_add]
		remaining -= amount_to_add
		changed = true

	if remaining > 0:
		printerr("Inventario lleno; quedaron ", remaining, " unidades de ", item_name)
	if changed:
		inventory_updated.emit()

func move_item(from_hotbar: bool, from_index: int, to_hotbar: bool, to_index: int) -> bool:
	var source: Dictionary = hotbar if from_hotbar else inventory
	var target: Dictionary = hotbar if to_hotbar else inventory
	var source_limit: int = NUM_HOTBAR_SLOTS if from_hotbar else NUM_INVENTORY_SLOTS
	var target_limit: int = NUM_HOTBAR_SLOTS if to_hotbar else NUM_INVENTORY_SLOTS

	if from_index < 0 or from_index >= source_limit or to_index < 0 or to_index >= target_limit:
		printerr("Índice de casilla inválido al mover un objeto.")
		return false
	if not source.has(from_index):
		return false
	if from_hotbar == to_hotbar and from_index == to_index:
		inventory_updated.emit()
		return true

	var source_data: Array = source[from_index].duplicate()
	if not target.has(to_index):
		target[to_index] = source_data
		source.erase(from_index)
	elif target[to_index][0] == source_data[0]:
		var stack_size := int(Jsondata.item_data[source_data[0]].get("stacksize", 1))
		var available := stack_size - int(target[to_index][1])
		if available > 0:
			var amount_to_move: int = min(available, int(source_data[1]))
			target[to_index][1] += amount_to_move
			source_data[1] -= amount_to_move
			if source_data[1] <= 0:
				source.erase(from_index)
			else:
				source[from_index] = source_data
		else:
			var target_data: Array = target[to_index].duplicate()
			target[to_index] = source_data
			source[from_index] = target_data
	else:
		var target_data: Array = target[to_index].duplicate()
		target[to_index] = source_data
		source[from_index] = target_data

	inventory_updated.emit()
	return true

func consume_hotbar_item(slot_index: int, amount: int = 1) -> bool:
	if slot_index < 0 or slot_index >= NUM_HOTBAR_SLOTS or amount <= 0:
		printerr("Índice o cantidad inválida al consumir un objeto.")
		return false
	if not hotbar.has(slot_index):
		return false

	hotbar[slot_index][1] -= amount
	if hotbar[slot_index][1] <= 0:
		hotbar.erase(slot_index)
	inventory_updated.emit()
	return true

## Vacía inventario y hotbar (la arena lo usa al empezar cada ronda).
func clear_all() -> void:
	if held_item != null and is_instance_valid(held_item):
		held_item.queue_free()
	held_item = null
	held_from_hotbar = false
	held_from_index = -1
	inventory.clear()
	hotbar.clear()
	selected_hotbar_slot = 0
	inventory_updated.emit()
	hotbar_selection_changed.emit()

## Como add_item, pero llena primero la hotbar para poder usar el objeto al instante.
## Devuelve la primera casilla de hotbar que recibió el objeto, o -1.
func add_item_to_hotbar(item_name: String, item_quantity: int) -> int:
	if item_quantity <= 0 or not Jsondata.item_data.has(item_name):
		printerr("No se puede agregar el objeto a la hotbar: ", item_name)
		return -1

	var stack_size := int(Jsondata.item_data[item_name].get("stacksize", 1))
	var remaining := item_quantity
	var first_slot := -1

	for slot_index in range(NUM_HOTBAR_SLOTS):
		if remaining == 0:
			break
		if not hotbar.has(slot_index) or hotbar[slot_index][0] != item_name:
			continue
		var available := stack_size - int(hotbar[slot_index][1])
		if available <= 0:
			continue
		var amount_to_add: int = min(available, remaining)
		hotbar[slot_index][1] += amount_to_add
		remaining -= amount_to_add
		if first_slot < 0:
			first_slot = slot_index

	for slot_index in range(NUM_HOTBAR_SLOTS):
		if remaining == 0:
			break
		if hotbar.has(slot_index):
			continue
		var amount_to_add: int = min(stack_size, remaining)
		hotbar[slot_index] = [item_name, amount_to_add]
		remaining -= amount_to_add
		if first_slot < 0:
			first_slot = slot_index

	if remaining > 0:
		add_item(item_name, remaining)
	if first_slot >= 0:
		inventory_updated.emit()
	return first_slot

func select_hotbar_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= NUM_HOTBAR_SLOTS:
		return
	if selected_hotbar_slot == slot_index:
		return

	selected_hotbar_slot = slot_index
	hotbar_selection_changed.emit()
