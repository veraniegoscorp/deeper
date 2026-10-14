extends Panel

var item: Node2D

func pickfromslot() -> Node2D:
	if item != null:
		var picked_item := item
		remove_child(picked_item)
		item = null
		return picked_item
	return null

func putintoslot(new_item: Node2D) -> void:
	item = new_item
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	# Lo agrega como hijo de este slot y lo centra
	add_child(item)
	item.position = Vector2.ZERO
