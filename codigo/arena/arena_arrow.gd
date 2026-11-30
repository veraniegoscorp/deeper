class_name ArenaArrow
extends Area2D
## Flecha de la arena. Todos los peers la mueven en línea recta; solo el servidor aplica el impacto
## y la borra (el MultiplayerSpawner la quita en los clientes).

const ARROW_TEXTURE: Texture2D = preload("res://assets/items/105.png")

var direction: Vector2 = Vector2.RIGHT
var speed: float = 320.0
var lifetime: float = 1.6
var damage: int = 0
var shooter_peer_id: int = 0
var _done: bool = false

func setup(new_direction: Vector2, new_damage: int, new_shooter_peer_id: int) -> void:
	direction = new_direction.normalized()
	damage = new_damage
	shooter_peer_id = new_shooter_peer_id
	rotation = direction.angle()
	collision_layer = 0
	collision_mask = 3
	# No usar monitorable = false: el motor trataría el área como estática y
	# nunca la compararía con cuerpos estáticos (la flecha atravesaría paredes y rocas).

	var shape := CapsuleShape2D.new()
	shape.radius = 2.0
	shape.height = 14.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.rotation = PI / 2.0
	add_child(collision)

	var sprite := Sprite2D.new()
	sprite.texture = ARROW_TEXTURE
	sprite.rotation = PI / 4.0
	add_child(sprite)

func _ready() -> void:
	if multiplayer.is_server():
		body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _done:
		return
	global_position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0 and multiplayer.is_server():
		_finish()

func _on_body_entered(body: Node2D) -> void:
	if _done:
		return
	var knight := body as ArenaKnight
	if knight != null and knight.peer_id == shooter_peer_id:
		return
	if body.has_method("receive_hit"):
		body.call("receive_hit", damage, shooter_peer_id, global_position - direction * 8.0)
	_finish()

func _finish() -> void:
	_done = true
	queue_free()
