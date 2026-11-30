class_name ArenaPickup
extends Area2D
## Objeto en el suelo de la arena: arma, consumible o mejora. Se recoge al pisarlo.
## Lo crea el MultiplayerSpawner de la arena; solo el servidor decide quién lo recoge.

const ICON_SIZE := 14.0

var arena: ArenaGame
var item_id: String = ""
var quantity: int = 1
var _claimed: bool = false

func setup(new_arena: ArenaGame, new_item_id: String, new_quantity: int) -> void:
	arena = new_arena
	item_id = new_item_id
	quantity = new_quantity
	collision_layer = 0
	collision_mask = 1
	monitorable = false

	var shape := CircleShape2D.new()
	shape.radius = 10.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)

	var shadow := Polygon2D.new()
	shadow.color = Color(0, 0, 0, 0.25)
	var points := PackedVector2Array()
	for i in range(12):
		var angle := TAU * i / 12.0
		points.append(Vector2(cos(angle) * 6.0, sin(angle) * 2.5 + 7.0))
	shadow.polygon = points
	add_child(shadow)

	var sprite := Sprite2D.new()
	sprite.name = "Icon"
	var data: Dictionary = Jsondata.item_data.get(item_id, {})
	var icon_path := str(data.get("icon_path", ""))
	var texture := load(icon_path) as Texture2D if not icon_path.is_empty() else null
	if texture == null:
		printerr("Pickup de arena sin icono válido: ", item_id)
	else:
		sprite.texture = texture
		var largest := maxf(texture.get_width(), texture.get_height())
		sprite.scale = Vector2.ONE * (ICON_SIZE / largest)
	add_child(sprite)

	if str(data.get("itemcategory", "")) == "powerup":
		var glow := sprite.duplicate() as Sprite2D
		glow.modulate = Color(1.4, 1.3, 0.8, 0.35)
		glow.scale = Vector2.ONE * 1.35
		glow.show_behind_parent = true
		glow.position = Vector2.ZERO
		sprite.add_child(glow)

func _ready() -> void:
	var sprite := get_node_or_null("Icon") as Sprite2D
	if sprite != null:
		sprite.scale *= 0.2
		var pop := create_tween()
		pop.tween_property(sprite, "scale", sprite.scale * 5.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var bob := create_tween().set_loops()
		bob.tween_property(sprite, "position:y", -3.0, 0.6).set_trans(Tween.TRANS_SINE)
		bob.tween_property(sprite, "position:y", 0.0, 0.6).set_trans(Tween.TRANS_SINE)
	if multiplayer.is_server():
		body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if _claimed or arena == null:
		return
	var knight := body as ArenaKnight
	if knight != null and knight.is_alive and knight.controls_enabled:
		_claimed = arena.server_claim_pickup(self, knight)
