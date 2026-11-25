extends StaticBody2D

const ITEM_DROP_SCENE: PackedScene = preload("res://escenas/items/itemdrop.tscn")

@export var mineral_id: String = "ruby"

var health: float = 0.0
var is_broken: bool = false
var hit_tween: Tween

@onready var mineral_sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
var hit_material: ShaderMaterial

func _ready() -> void:
	if not Jsondata.item_data.has(mineral_id):
		printerr("El mineral '", mineral_id, "' no existe en los datos de items.")
		return

	var mineral_data: Dictionary = Jsondata.item_data[mineral_id]
	if str(mineral_data.get("itemcategory", "")) != "mineral":
		printerr("El ítem '", mineral_id, "' no tiene la categoría mineral.")
		return
	health = float(mineral_data.get("health", 0.0))
	if health <= 0.0:
		printerr("El mineral '", mineral_id, "' necesita health mayor que cero.")
		return

	var icon_path := str(mineral_data.get("icon_path", ""))
	var texture := load(icon_path) as Texture2D if not icon_path.is_empty() else null
	if texture == null:
		printerr("No se pudo cargar el sprite del mineral '", mineral_id, "' desde: ", icon_path)
		return
	mineral_sprite.texture = texture
	var world_scale := float(mineral_data.get("world_scale", 0.8))
	mineral_sprite.scale = Vector2.ONE * world_scale
	var circle_shape := collision_shape.shape.duplicate() as CircleShape2D
	if circle_shape == null:
		printerr("El mineral '", mineral_id, "' necesita una colisión circular.")
		return
	var collision_radius := float(mineral_data.get("collision_radius", 6.0))
	if collision_radius <= 0.0:
		printerr("El mineral '", mineral_id, "' necesita collision_radius mayor que cero.")
		return
	circle_shape.radius = collision_radius
	collision_shape.shape = circle_shape
	var shared_material := mineral_sprite.material as ShaderMaterial
	if shared_material == null:
		printerr("El mineral '", mineral_id, "' necesita un ShaderMaterial para el efecto de daño.")
		return
	hit_material = shared_material.duplicate() as ShaderMaterial
	mineral_sprite.material = hit_material
	add_to_group("mineable")

func take_damage(amount: int) -> void:
	if is_broken or health <= 0.0 or amount <= 0:
		return
	health = maxf(0.0, health - amount)
	var feedback := _play_hit_feedback()
	if health == 0.0 and _spawn_drop():
		is_broken = true
		if feedback != null:
			feedback.finished.connect(queue_free)
		else:
			queue_free()

func _play_hit_feedback() -> Tween:
	if hit_tween != null and hit_tween.is_running():
		hit_tween.kill()
	mineral_sprite.position = Vector2.ZERO
	hit_material.set_shader_parameter("flash_amount", 1.0)
	hit_tween = create_tween()
	hit_tween.tween_property(hit_material, "shader_parameter/flash_amount", 0.0, 0.12)
	hit_tween.parallel().tween_property(mineral_sprite, "position:x", 2.0, 0.025)
	hit_tween.tween_property(mineral_sprite, "position:x", -2.0, 0.05)
	hit_tween.tween_property(mineral_sprite, "position:x", 0.0, 0.025)
	return hit_tween

func _spawn_drop() -> bool:
	var drop := ITEM_DROP_SCENE.instantiate()
	if drop == null:
		printerr("No se pudo crear el drop del mineral '", mineral_id, "'.")
		return false

	var scene := get_tree().current_scene
	if scene == null:
		drop.free()
		printerr("No se puede soltar el mineral sin una escena activa.")
		return false

	drop.set("item_id", mineral_id)
	drop.set("item_quantity", int(Jsondata.item_data[mineral_id].get("drop_quantity", 1)))
	call_deferred("_add_drop_to_scene", scene, drop, global_position)
	return true

func _add_drop_to_scene(scene: Node, drop: Node2D, drop_position: Vector2) -> void:
	if not is_instance_valid(scene) or not is_instance_valid(drop):
		if is_instance_valid(drop):
			drop.free()
		return
	scene.add_child(drop)
	drop.global_position = drop_position
