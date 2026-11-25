extends Area2D

@export var item_id: String = "mini poti"
@export var item_quantity: int = 1
@export var additional_items: Array[Dictionary] = []

var player = null
var begin_picked_up: bool = false
var velocity: Vector2 = Vector2.ZERO
var max_speed: float = 225.0
var acceleration: float = 460.0

func _ready() -> void:
	if not Jsondata.item_data.has(item_id):
		printerr("El ítem '", item_id, "' no se encontró en el JSON de datos.")
		return

	var icon_path: String = str(Jsondata.item_data[item_id].get("icon_path", ""))
	var texture: Texture2D = load(icon_path) if not icon_path.is_empty() else null
	if texture == null:
		printerr("No se pudo cargar el icono del ítem '", item_id, "' desde: ", icon_path)
		return
	$Sprite2D.texture = texture
	var item_category := str(Jsondata.item_data[item_id].get("itemcategory", ""))
	if item_category == "picaxe":
		$Sprite2D.scale = Vector2(1.275, 1.275) * 0.7
	elif item_category in ["melee", "range"]:
		$Sprite2D.scale = Vector2(1.275, 1.275)
	else:
		$Sprite2D.scale = Vector2(0.5, 0.5)

func _physics_process(delta: float) -> void:
	if not begin_picked_up:
		return 
		
	if player:
		var direction = global_position.direction_to(player.global_position)
		velocity = velocity.move_toward(direction * max_speed, acceleration * delta)
		
		var distance = global_position.distance_to(player.global_position)
		if distance < 15:
			for drop in get_drop_items():
				PlayerInventory.add_item(drop["item_id"], drop["quantity"])
			queue_free()
			
		position += velocity * delta

func pick_up_item(body) -> void:
	player = body
	begin_picked_up = true
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)

func get_drop_items() -> Array[Dictionary]:
	var drops: Array[Dictionary] = [{"item_id": item_id, "quantity": item_quantity}]
	for additional_item in additional_items:
		var additional_id: String = str(additional_item.get("item_id", ""))
		var quantity: int = int(additional_item.get("quantity", 0))
		if additional_id.is_empty() or quantity <= 0:
			printerr("Drop adicional inválido: se requiere item_id y quantity positivo.")
			continue
		if not Jsondata.item_data.has(additional_id):
			printerr("El ítem adicional '", additional_id, "' no se encontró en el JSON de datos.")
			continue
		drops.append({"item_id": additional_id, "quantity": quantity})
	return drops
