extends EnemigoBase
## HECHICERO: enemigo a distancia. Detecta al jugador con un RayCast2D (línea de visión: no lo ve
## a través de rocas), se acerca hasta su rango de disparo y lanza orbes mágicos.
## El sonido del disparo es POSICIONAL (AudioStreamPlayer2D "SonidoDisparo"): se oye según dónde esté.
##
## Transiciones:
##   APARECER     -> PATRULLA       al terminar la aparición.
##   PATRULLA     -> PERSECUCION    el RayCast2D ve al jugador dentro de radio_deteccion.
##   PERSECUCION  -> ATAQUE         lo ve y está a menos de distancia_disparo.
##   PERSECUCION  -> PATRULLA       lleva 2 s sin verlo.
##   ATAQUE       -> RECUPERACION   después de lanzar el orbe.
##   RECUPERACION -> PERSECUCION    pasado el tiempo de recarga (si el jugador está muy cerca, huye).

const PROYECTIL: PackedScene = preload("res://escenas/supervivencia/proyectil_enemigo.tscn")
const PREPARACION := 0.55
const DURACION_ATAQUE := 0.8

@export var distancia_disparo: float = 120.0
@export var distancia_huida: float = 55.0
@export var recarga: float = 1.4
@export var velocidad_proyectil: float = 95.0
@export var dano_proyectil: int = 10

var _ha_disparado: bool = false
var _tiempo_sin_ver: float = 0.0
var _destino_patrulla: Vector2

@onready var vision: RayCast2D = $Vision
@onready var sonido_disparo: AudioStreamPlayer2D = $SonidoDisparo

func _ready() -> void:
	super()
	_destino_patrulla = global_position

func _estado_inicial() -> Estado:
	return Estado.PATRULLA

## Línea de visión: el rayo va hacia el jugador y solo choca con el mundo (capa 1).
func puede_ver_jugador() -> bool:
	if not jugador_vivo() or distancia_al_jugador() > radio_deteccion:
		return false
	vision.target_position = to_local(jugador.global_position)
	vision.force_raycast_update()
	return not vision.is_colliding()

func _procesar_patrulla(_delta: float) -> void:
	# Camina a puntos cercanos al azar.
	if global_position.distance_to(_destino_patrulla) < 4.0 or tiempo_en_estado > 2.5:
		_destino_patrulla = global_position + Vector2.from_angle(randf() * TAU) * 40.0
		tiempo_en_estado = 0.0
	velocity = global_position.direction_to(_destino_patrulla) * velocidad * 0.5
	# PATRULLA -> PERSECUCION
	if puede_ver_jugador():
		cambiar_estado(Estado.PERSECUCION)

func _procesar_persecucion(delta: float) -> void:
	var lo_ve := puede_ver_jugador()
	_tiempo_sin_ver = 0.0 if lo_ve else _tiempo_sin_ver + delta
	velocity = direccion_al_jugador() * velocidad
	if lo_ve and distancia_al_jugador() <= distancia_disparo:
		# PERSECUCION -> ATAQUE
		cambiar_estado(Estado.ATAQUE)
	elif _tiempo_sin_ver > 2.0:
		# PERSECUCION -> PATRULLA
		cambiar_estado(Estado.PATRULLA)

func _procesar_ataque(_delta: float) -> void:
	velocity = Vector2.ZERO
	if jugador_vivo():
		sprite.flip_h = jugador.global_position.x < global_position.x
	if not _ha_disparado and tiempo_en_estado >= PREPARACION:
		_ha_disparado = true
		_disparar()
	if tiempo_en_estado >= DURACION_ATAQUE:
		# ATAQUE -> RECUPERACION
		cambiar_estado(Estado.RECUPERACION)

func _procesar_recuperacion(_delta: float) -> void:
	# Si el jugador se acerca demasiado, huye; si no, espera la recarga.
	if distancia_al_jugador() < distancia_huida:
		velocity = -direccion_al_jugador() * velocidad
	else:
		velocity = Vector2.ZERO
	if tiempo_en_estado >= recarga:
		# RECUPERACION -> PERSECUCION
		cambiar_estado(Estado.PERSECUCION)

func _al_entrar_estado(nuevo: Estado) -> void:
	super(nuevo)
	match nuevo:
		Estado.ATAQUE:
			_ha_disparado = false
			sprite.play("lanzar")
		Estado.PERSECUCION:
			_tiempo_sin_ver = 0.0
			sprite.play("quieto")
		_:
			if sprite.animation != &"quieto":
				sprite.play("quieto")

func _disparar() -> void:
	if not jugador_vivo():
		return
	var orbe := PROYECTIL.instantiate()
	var origen := global_position + Vector2(5 if not sprite.flip_h else -5, -9)
	orbe.direccion = origen.direction_to(jugador.global_position + Vector2(0, 6))
	orbe.velocidad = velocidad_proyectil
	orbe.dano = dano_proyectil
	orbe.color = Color(0.55, 0.9, 1.0)
	var contenedor := get_tree().get_first_node_in_group("contenedor_proyectiles")
	if contenedor == null:
		contenedor = get_tree().current_scene
	contenedor.add_child(orbe)
	orbe.global_position = origen
	sonido_disparo.pitch_scale = randf_range(0.9, 1.1)
	sonido_disparo.play()
