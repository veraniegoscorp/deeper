extends Area2D

@export var speed: float = 420.0
@export var lifetime: float = 2.0

var direction: Vector2 = Vector2.RIGHT
var damage: int = 1
var shooter: Node

func _ready() -> void:
	direction = direction.normalized()
	rotation = direction.angle()
	$ArrowSprite.rotation = PI / 4.0
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	_try_hit(body)

func _on_area_entered(area: Area2D) -> void:
	_try_hit(area)

func _try_hit(target: Node) -> void:
	if target == shooter or target.is_in_group("player"):
		return
	if not target.has_method("take_damage"):
		return

	target.call("take_damage", damage)
	queue_free()
