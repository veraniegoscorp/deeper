extends EnemigoBase
## MURCIÉLAGO: rápido y frágil. Detecta al jugador por DISTANCIA (radio_deteccion), vuela hacia él
## en zigzag y cuando está cerca se detiene un instante y embiste en línea recta.
##
## Transiciones:
##   APARECER     -> PATRULLA       al terminar la aparición.
##   PATRULLA     -> PERSECUCION    el jugador está a menos de radio_deteccion.
##   PERSECUCION  -> ATAQUE         el jugador está a menos de distancia_embestida.
##   PERSECUCION  -> PATRULLA       el jugador se aleja a más de 1.5 x radio_deteccion (o muere).
##   ATAQUE       -> RECUPERACION   termina la embestida (aviso 0.3 s + embestida 0.4 s).
##   RECUPERACION -> PERSECUCION    tras alejarse 0.7 s.

@export var distancia_embestida: float = 75.0
@export var velocidad_embestida: float = 250.0

const AVISO := 0.3
const DURACION_EMBESTIDA := 0.4
const DURACION_RECUPERACION := 0.7

var _direccion_embestida: Vector2
var _fase_zigzag: float = 0.0
var _centro_patrulla: Vector2

func _ready() -> void:
	super()
	_fase_zigzag = randf() * TAU
	_centro_patrulla = global_position

func _estado_inicial() -> Estado:
	return Estado.PATRULLA

func _procesar_patrulla(delta: float) -> void:
	# Vuela en círculos alrededor de donde apareció.
	_fase_zigzag += delta * 2.0
	var objetivo := _centro_patrulla + Vector2.from_angle(_fase_zigzag) * 30.0
	velocity = global_position.direction_to(objetivo) * velocidad * 0.6
	# PATRULLA -> PERSECUCION (detección por distancia)
	if distancia_al_jugador() < radio_deteccion:
		cambiar_estado(Estado.PERSECUCION)

func _procesar_persecucion(delta: float) -> void:
	# Zigzag: se suma un vaivén perpendicular a la dirección hacia el jugador.
	_fase_zigzag += delta * 7.0
	var direccion := direccion_al_jugador()
	var lateral := direccion.orthogonal() * sin(_fase_zigzag) * 0.7
	velocity = (direccion + lateral).normalized() * velocidad
	var distancia := distancia_al_jugador()
	if distancia > radio_deteccion * 1.5:
		# PERSECUCION -> PATRULLA
		_centro_patrulla = global_position
		cambiar_estado(Estado.PATRULLA)
	elif distancia < distancia_embestida:
		# PERSECUCION -> ATAQUE
		cambiar_estado(Estado.ATAQUE)

func _procesar_ataque(_delta: float) -> void:
	if tiempo_en_estado < AVISO:
		# Aviso: tiembla en el aire.
		velocity = Vector2.ZERO
		sprite.position.x = sin(tiempo_en_estado * 80.0) * 1.0
	elif tiempo_en_estado < AVISO + DURACION_EMBESTIDA:
		sprite.position.x = 0.0
		velocity = _direccion_embestida * velocidad_embestida
	else:
		# ATAQUE -> RECUPERACION
		cambiar_estado(Estado.RECUPERACION)

func _procesar_recuperacion(_delta: float) -> void:
	# Se aleja del jugador para volver a intentarlo.
	velocity = -direccion_al_jugador() * velocidad * 0.7
	if tiempo_en_estado >= DURACION_RECUPERACION:
		# RECUPERACION -> PERSECUCION
		cambiar_estado(Estado.PERSECUCION)

func _al_entrar_estado(nuevo: Estado) -> void:
	super(nuevo)
	match nuevo:
		Estado.ATAQUE:
			_direccion_embestida = direccion_al_jugador()
			sprite.modulate = Color(1.0, 0.6, 0.6)
			sprite.speed_scale = 2.5
		_:
			sprite.modulate = Color.WHITE
			sprite.speed_scale = 1.0
			sprite.position.x = 0.0

func _fuerza_retroceso() -> float:
	return 220.0
