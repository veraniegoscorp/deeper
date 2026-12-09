extends Area2D
## Orbe mágico de los enemigos (hechicero y jefe). Avanza en línea recta, daña al jugador al tocarlo
## y desaparece al chocar con el mundo o al acabarse su tiempo.

var direccion: Vector2 = Vector2.RIGHT
var velocidad: float = 90.0
var dano: int = 10
var color: Color = Color(0.55, 0.9, 1.0)
var duracion: float = 4.0

var _tiempo: float = 0.0

@onready var sprite: Sprite2D = $Sprite

func _ready() -> void:
	direccion = direccion.normalized()
	sprite.modulate = color
	body_entered.connect(_on_cuerpo_entra)

func _physics_process(delta: float) -> void:
	global_position += direccion * velocidad * delta
	_tiempo += delta
	# Animación de 2 cuadros (hframes = 2).
	sprite.frame = int(_tiempo * 10.0) % 2
	if _tiempo >= duracion:
		_desaparecer()
	elif _tiempo > duracion - 0.5:
		sprite.modulate.a = (duracion - _tiempo) / 0.5

func _on_cuerpo_entra(cuerpo: Node2D) -> void:
	if cuerpo is JugadorSupervivencia:
		cuerpo.take_damage(dano, global_position - direccion * 8.0)
		_desaparecer()
	elif cuerpo.is_in_group("mundo"):
		_desaparecer()

func _desaparecer() -> void:
	if is_queued_for_deletion():
		return
	Efectos.explosion(self, global_position, color, 6)
	queue_free()
