extends Area2D

# Escribe el nombre exacto de la llave del JSON (ej: "mini poti" o "pico de madera")
@export var item_id: String = "mini poti"
@export var item_quantity: int = 1

var player = null
var begin_picked_up: bool = false
var velocity: Vector2 = Vector2.ZERO
var max_speed: float = 225.0
var acceleration: float = 460.0

func _ready() -> void:
	# Verificamos si el item existe en el diccionario global JsonData
	if JsonData.item_data.has(item_id):
		var data = JsonData.item_data[item_id]
		
		# Si tiene la propiedad 'icon_path' y el nodo Sprite2D existe, cambiamos la textura
		if has_node("Sprite2D") and data.has("icon_path"):
			var texture_loaded = load(data["icon_path"])
			if texture_loaded:
				$Sprite2D.texture = texture_loaded
			else:
				printerr("No se pudo cargar la textura en la ruta: ", data["icon_path"])
	else:
		printerr("El ítem '", item_id, "' no se encontró en el JSON de datos.")

func _physics_process(delta: float) -> void:
	if not begin_picked_up:
		return 
		
	if player:
		var direction = global_position.direction_to(player.global_position)
		velocity = velocity.move_toward(direction * max_speed, acceleration * delta)
		
		var distance = global_position.distance_to(player.global_position)
		if distance < 15:
			# Se lo pasamos a tu inventario global
			PlayerInventory.add_item(item_id, item_quantity)
			queue_free() # Desaparece al llegar al jugador
			
		position += velocity * delta

func pick_up_item(body) -> void:
	player = body
	begin_picked_up = true
	# Desactivamos las colisiones para que no siga detectando zonas mientras vuela
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
