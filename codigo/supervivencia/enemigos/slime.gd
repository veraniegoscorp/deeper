extends EnemigoBase
## SLIME: patrulla entre dos puntos y, si el jugador entra en su Area2D de detección, lo persigue
## y le salta encima.
##
## Transiciones:
##   APARECER     -> PATRULLA       al terminar la aparición.
##   PATRULLA     -> PERSECUCION    el jugador entra en el Area2D "Deteccion".
##   (En PATRULLA va y viene entre punto_a y punto_b; cada 3 tramos corre la ruta hacia el jugador.)
##   PERSECUCION  -> ATAQUE         el jugador está a menos de distancia_salto.
##   PERSECUCION  -> PATRULLA       el jugador sale del área de detección (o muere).
##   ATAQUE       -> RECUPERACION   termina el salto (aviso 0.35 s + salto 0.3 s).
##   RECUPERACION -> PERSECUCION    pasados 0.6 s si sigue viendo al jugador; si no, -> PATRULLA.

@export var distancia_patrulla: float = 60.0
@export var distancia_salto: float = 38.0
@export var velocidad_salto: float = 200.0

const AVISO_SALTO := 0.35
const DURACION_SALTO := 0.3
const DURACION_RECUPERACION := 0.6

var punto_a: Vector2
var punto_b: Vector2
var _destino: Vector2
var _direccion_salto: Vector2
var _jugador_en_area: bool = false
var _llegadas: int = 0

@onready var deteccion: Area2D = $Deteccion

func _ready() -> void:
	super()
	(deteccion.get_node("Forma").shape as CircleShape2D).radius = radio_deteccion
	deteccion.body_entered.connect(_on_deteccion_entra)
	deteccion.body_exited.connect(_on_deteccion_sale)
	_fijar_ruta_patrulla()

func _estado_inicial() -> Estado:
	return Estado.PATRULLA

func _fijar_ruta_patrulla() -> void:
	punto_a = global_position
	punto_b = punto_a + Vector2.from_angle(randf() * TAU) * distancia_patrulla
	_destino = punto_b

func _on_deteccion_entra(cuerpo: Node2D) -> void:
	if cuerpo is JugadorSupervivencia:
		_jugador_en_area = true

func _on_deteccion_sale(cuerpo: Node2D) -> void:
	if cuerpo is JugadorSupervivencia:
		_jugador_en_area = false

func _procesar_patrulla(_delta: float) -> void:
	# Va y vuelve entre punto_a y punto_b, más lento que al perseguir.
	velocity = global_position.direction_to(_destino) * velocidad * 0.5
	if global_position.distance_to(_destino) < 4.0 or (is_on_wall() and tiempo_en_estado > 0.3):
		_llegadas += 1
		tiempo_en_estado = 0.0
		if _llegadas % 3 == 0 and jugador_vivo():
			# Cada 3 tramos la ruta se corre hacia el jugador ("lo olfatea"): así no se queda lejos para siempre.
			punto_a = global_position
			punto_b = punto_a + direccion_al_jugador().rotated(randf_range(-0.6, 0.6)) * distancia_patrulla
			_destino = punto_b
		else:
			_destino = punto_a if _destino == punto_b else punto_b
	# PATRULLA -> PERSECUCION
	if _jugador_en_area and jugador_vivo():
		cambiar_estado(Estado.PERSECUCION)

func _procesar_persecucion(_delta: float) -> void:
	velocity = direccion_al_jugador() * velocidad
	if not _jugador_en_area or not jugador_vivo():
		# PERSECUCION -> PATRULLA (nueva ruta desde donde quedó)
		_fijar_ruta_patrulla()
		cambiar_estado(Estado.PATRULLA)
	elif distancia_al_jugador() < distancia_salto:
		# PERSECUCION -> ATAQUE
		cambiar_estado(Estado.ATAQUE)

func _procesar_ataque(_delta: float) -> void:
	if tiempo_en_estado < AVISO_SALTO:
		# Fase de aviso: se queda quieto y se aplasta (el jugador tiene tiempo de esquivar).
		velocity = Vector2.ZERO
	elif tiempo_en_estado < AVISO_SALTO + DURACION_SALTO:
		velocity = _direccion_salto * velocidad_salto
	else:
		# ATAQUE -> RECUPERACION
		cambiar_estado(Estado.RECUPERACION)

func _procesar_recuperacion(_delta: float) -> void:
	velocity = Vector2.ZERO
	if tiempo_en_estado >= DURACION_RECUPERACION:
		# RECUPERACION -> PERSECUCION o PATRULLA
		if _jugador_en_area and jugador_vivo():
			cambiar_estado(Estado.PERSECUCION)
		else:
			_fijar_ruta_patrulla()
			cambiar_estado(Estado.PATRULLA)

func _al_entrar_estado(nuevo: Estado) -> void:
	super(nuevo)
	match nuevo:
		Estado.ATAQUE:
			# Fija la dirección del salto al empezar el aviso.
			_direccion_salto = direccion_al_jugador()
			var tween := create_tween()
			tween.tween_property(sprite, "scale", Vector2(1.35, 0.7), AVISO_SALTO)
			tween.tween_property(sprite, "scale", Vector2(0.8, 1.25), 0.08)
			tween.tween_property(sprite, "scale", Vector2.ONE, DURACION_SALTO)
		Estado.PERSECUCION:
			sprite.speed_scale = 1.6
		Estado.PATRULLA:
			sprite.speed_scale = 1.0
