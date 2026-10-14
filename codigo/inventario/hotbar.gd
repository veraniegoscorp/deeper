extends Node2D

const ItemClass = preload("res://escenas/inventario/items.tscn")

@onready var hotbar_slots: GridContainer = $hotbar_slots

func _ready() -> void:
	var ui_manager := get_parent()
	for i in range(hotbar_slots.get_child_count()):
		var hotbar_slot := hotbar_slots.get_child(i)
		hotbar_slot.gui_input.connect(ui_manager.slot_gui_input.bind(hotbar_slot, true, i))

	PlayerInventory.inventory_updated.connect(update_hotbar_ui)
	PlayerInventory.hotbar_selection_changed.connect(update_hotbar_selection)
	update_hotbar_ui()

func update_hotbar_ui() -> void:
	var slots := hotbar_slots.get_children()
	for i in range(slots.size()):
		var current_slot = slots[i]
		if PlayerInventory.hotbar.has(i):
			var data: Array = PlayerInventory.hotbar[i]
			if current_slot.item == null:
				current_slot.putintoslot(ItemClass.instantiate())
			current_slot.item.item_name = data[0]
			current_slot.item.item_quantity = data[1]
		elif current_slot.item != null:
			current_slot.item.queue_free()
			current_slot.pickfromslot()

	update_hotbar_selection()

func update_hotbar_selection() -> void:
	for i in range(hotbar_slots.get_child_count()):
		var slot: Panel = hotbar_slots.get_child(i)
		slot.modulate = Color(1.25, 1.1, 0.7) if i == PlayerInventory.selected_hotbar_slot else Color.WHITE
