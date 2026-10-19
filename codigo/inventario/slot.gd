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
	add_child(item)
	var item_icon := item.get_node_or_null("TextureRect") as Control
	if item_icon != null:
		item.position = (size - item_icon.size) / 2.0
	else:
		item.position = Vector2.ZERO
