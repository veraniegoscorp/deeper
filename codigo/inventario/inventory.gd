extends Node2D

const ItemClass = preload("res://escenas/inventario/items.tscn")

@onready var inventory_slots: GridContainer = $GridContainer

func _ready() -> void:
	var ui_manager := get_parent()
	for i in range(inventory_slots.get_child_count()):
		var inv_slot := inventory_slots.get_child(i)
		inv_slot.gui_input.connect(ui_manager.slot_gui_input.bind(inv_slot, false, i))

	PlayerInventory.inventory_updated.connect(update_inventory_ui)
	update_inventory_ui()

func update_inventory_ui() -> void:
	var slots := inventory_slots.get_children()
	for i in range(slots.size()):
		var current_slot = slots[i]
		if PlayerInventory.inventory.has(i):
			var data: Array = PlayerInventory.inventory[i]
			if current_slot.item == null:
				var new_item = ItemClass.instantiate()
				current_slot.putintoslot(new_item)
			current_slot.item.item_name = data[0]
			current_slot.item.item_quantity = data[1]
		else:
			if current_slot.item != null:
				current_slot.item.queue_free()
				current_slot.pickfromslot()
