extends Area2D

var items_in_range = {}

func _on_area_entered(area: Area2D) -> void:
	# Verificamos que la zona que entra sea un ítem (puedes verificar si tiene la función o un grupo)
	if area.has_method("pick_up_item"):
		items_in_range[area] = area


func _on_area_exited(area: Area2D) -> void:
	if items_in_range.has(area):
		items_in_range.erase(area)
