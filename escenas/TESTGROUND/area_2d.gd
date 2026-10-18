extends Area2D

enum ResourceType { HEALTH, ENERGY }

@export var damage: int = 15
@export var resource_type: ResourceType = ResourceType.HEALTH

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return

	if resource_type == ResourceType.ENERGY:
		if body.has_method("consume_energy"):
			body.consume_energy(damage)
	elif body.has_method("take_damage"):
		body.take_damage(damage)
