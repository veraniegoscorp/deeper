extends Area2D

var item_name = "mini poti"
var item_quantity = 1
var player = null
var begin_picked_up: bool = false
var velocity: Vector2 = Vector2.ZERO
var max_speed: float = 225.0
var acceleration: float = 460.0

func _physics_process(delta: float) -> void:
	if not begin_picked_up:
		return 
		
	if player:
		var direction = global_position.direction_to(player.global_position)
		velocity = velocity.move_toward(direction * max_speed, acceleration * delta)
		
		var distance = global_position.distance_to(player.global_position)
		if distance < 15:
			# ---> AQUÍ CONECTAMOS CON EL GLOBAL SCRIPT <---
			PlayerInventory.add_item(item_name, item_quantity)
			
			queue_free() # Desaparece al llegar al jugador
			
		position += velocity * delta

# Esta función la llamará el jugador cuando presione la tecla F
func pick_up_item(body) -> void:
	player = body
	begin_picked_up = true
	# Desactivamos las colisiones para que no siga detectando zonas mientras vuela
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
