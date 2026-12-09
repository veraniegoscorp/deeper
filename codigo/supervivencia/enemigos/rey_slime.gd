extends EnemigoBase
## REY SLIME (jefe final, oleada 5). Tiene un patrón de ataques propio que repite en ciclo:
##   CARGA -> DISPARO_RADIAL -> CARGA -> INVOCACION -> ...
## y entre ataque y ataque persigue al jugador. Con menos de la mitad de vida entra en FASE 2:
## se pone rojo, ruge, se mueve más rápido y dispara más proyectiles.
##
## Transiciones:
##   APARECER       -> PERSECUCION     tras la entrada (1.5 s, rugido y sacudida de cámara).
##   PERSECUCION    -> siguiente ataque del ciclo, después de tiempo_persecucion.
##   CARGA          -> RECUPERACION    tras el aviso (0.7 s) y la embestida (hasta 0.9 s o chocar con un muro).
##   DISPARO_RADIAL -> RECUPERACION    tras lanzar el/los anillos de orbes.
##   INVOCACION     -> RECUPERACION    tras llamar a sus slimes.
##   RECUPERACION   -> PERSECUCION     pasado tiempo_recuperacion (la ventana para golpearlo).

## Avisa al GestorOleadas de que hay que crear un enemigo (así lo cuenta como los demás).
signal invocar(tipo: String, posicion: Vector2)
signal fase_cambiada(fase: int)

const PROYECTIL: PackedScene = preload("res://escenas/supervivencia/proyectil_enemigo.tscn")
const CICLO_ATAQUES: Array[Estado] = [Estado.CARGA, Estado.DISPARO_RADIAL, Estado.CARGA, Estado.INVOCACION]
const DURACION_ENTRADA := 1.5
const AVISO_CARGA := 0.7
const DURACION_CARGA := 0.9

@export var velocidad_carga: float = 230.0
@export var tiempo_persecucion: float = 2.2
@export var tiempo_recuperacion: float = 1.1
@export var dano_proyectil: int = 10

var fase: int = 1
var _indice_ataque: int = 0
var _direccion_carga: Vector2
var _ya_actuo: bool = false
var _choco: bool = false

func _ready() -> void:
	super()
	add_to_group("jefe")

func _procesar_aparecer(_delta: float) -> void:
	velocity = Vector2.ZERO
	if tiempo_en_estado >= DURACION_ENTRADA:
		cambiar_estado(Estado.PERSECUCION)

func _procesar_persecucion(_delta: float) -> void:
	velocity = direccion_al_jugador() * velocidad
	if tiempo_en_estado >= tiempo_persecucion and jugador_vivo():
		# PERSECUCION -> siguiente ataque del ciclo
		var siguiente := CICLO_ATAQUES[_indice_ataque % CICLO_ATAQUES.size()]
		_indice_ataque += 1
		cambiar_estado(siguiente)

func _procesar_carga(_delta: float) -> void:
	if tiempo_en_estado < AVISO_CARGA:
		# Aviso: tiembla y parpadea en rojo; la dirección se fija al final del aviso.
		velocity = Vector2.ZERO
		sprite.position.x = sin(tiempo_en_estado * 90.0) * 1.5
		sprite.modulate = Color(1, 0.4, 0.4) if int(tiempo_en_estado * 12.0) % 2 == 0 else _color_fase()
		_direccion_carga = direccion_al_jugador()
		return
	sprite.position.x = 0.0
	sprite.modulate = _color_fase()
	velocity = _direccion_carga * velocidad_carga * (1.2 if fase == 2 else 1.0)
	if not _choco and is_on_wall() and tiempo_en_estado > AVISO_CARGA + 0.1:
		_choco = true
		_golpe_contra_muro()
	if _choco or tiempo_en_estado >= AVISO_CARGA + DURACION_CARGA:
		# CARGA -> RECUPERACION
		cambiar_estado(Estado.RECUPERACION)

func _procesar_disparo_radial(_delta: float) -> void:
	velocity = Vector2.ZERO
	if not _ya_actuo and tiempo_en_estado >= 0.45:
		_ya_actuo = true
		_anillo_de_orbes(12 if fase == 1 else 16, 0.0)
		if fase == 2:
			# Segundo anillo desfasado, un poco después.
			var timer := get_tree().create_timer(0.35, false)
			timer.timeout.connect(func() -> void:
				if estado != Estado.MUERTO and is_inside_tree():
					_anillo_de_orbes(16, PI / 16.0))
	if tiempo_en_estado >= 0.9:
		# DISPARO_RADIAL -> RECUPERACION
		cambiar_estado(Estado.RECUPERACION)

func _procesar_invocacion(_delta: float) -> void:
	velocity = Vector2.ZERO
	sprite.position.y = -absf(sin(tiempo_en_estado * 10.0)) * 3.0
	if not _ya_actuo and tiempo_en_estado >= 0.6:
		_ya_actuo = true
		var cantidad := 2 if fase == 1 else 3
		for i in range(cantidad):
			var angulo := TAU * i / cantidad + randf() * 0.5
			invocar.emit("slime", global_position + Vector2.from_angle(angulo) * 36.0)
		AudioManager.reproducir_sfx_en("oleada", global_position)
	if tiempo_en_estado >= 1.0:
		sprite.position.y = 0.0
		# INVOCACION -> RECUPERACION
		cambiar_estado(Estado.RECUPERACION)

func _procesar_recuperacion(_delta: float) -> void:
	velocity = Vector2.ZERO
	if tiempo_en_estado >= tiempo_recuperacion * (0.6 if fase == 2 else 1.0):
		# RECUPERACION -> PERSECUCION
		cambiar_estado(Estado.PERSECUCION)

func _al_entrar_estado(nuevo: Estado) -> void:
	super(nuevo)
	_ya_actuo = false
	_choco = false
	match nuevo:
		Estado.APARECER:
			AudioManager.reproducir_sfx("jefe_rugido", 0.0)
			if jugador_vivo():
				jugador.sacudir_camara(5.0, 1.0)
		Estado.DISPARO_RADIAL:
			var tween := create_tween()
			tween.tween_property(sprite, "scale", Vector2(1.25, 0.75), 0.4)
			tween.tween_property(sprite, "scale", Vector2.ONE, 0.15)
		Estado.RECUPERACION:
			sprite.modulate = _color_fase()
			sprite.position = Vector2(0, sprite.position.y)

func _anillo_de_orbes(cantidad: int, desfase: float) -> void:
	var contenedor := get_tree().get_first_node_in_group("contenedor_proyectiles")
	if contenedor == null:
		contenedor = get_tree().current_scene
	for i in range(cantidad):
		var orbe := PROYECTIL.instantiate()
		orbe.direccion = Vector2.from_angle(TAU * i / cantidad + desfase)
		orbe.velocidad = 80.0 if fase == 1 else 100.0
		orbe.dano = dano_proyectil
		orbe.color = Color(1.0, 0.45, 0.75)
		contenedor.add_child(orbe)
		orbe.global_position = global_position + orbe.direccion * 14.0
	AudioManager.reproducir_sfx_en("disparo_enemigo", global_position, 0.0)

func _golpe_contra_muro() -> void:
	AudioManager.reproducir_sfx("jefe_golpe", 0.05)
	if jugador_vivo():
		jugador.sacudir_camara(4.0, 0.35)
	Efectos.explosion(self, global_position + _direccion_carga * 12.0, Color(0.8, 0.7, 0.6), 18)
	if fase == 2:
		_anillo_de_orbes(8, 0.0)

func take_damage(cantidad: int, desde: Variant = null) -> void:
	super(cantidad, desde)
	if fase == 1 and vida > 0 and vida <= vida_maxima * 0.5:
		_entrar_fase_2()

func _entrar_fase_2() -> void:
	fase = 2
	velocidad *= 1.3
	sprite.modulate = _color_fase()
	sprite.speed_scale = 1.6
	AudioManager.reproducir_sfx("jefe_rugido", 0.0, 1.2)
	if jugador_vivo():
		jugador.sacudir_camara(4.0, 0.6)
	Efectos.texto_flotante(self, global_position + Vector2(0, -30), "¡FURIA!", Color(1, 0.3, 0.3), true)
	fase_cambiada.emit(2)

func _color_fase() -> Color:
	return Color(1.0, 0.65, 0.65) if fase == 2 else Color.WHITE

## El jefe no sale volando con cada golpe.
func _fuerza_retroceso() -> float:
	return 25.0

func morir() -> void:
	if jugador_vivo():
		jugador.sacudir_camara(7.0, 0.8)
	AudioManager.reproducir_sfx("jefe_rugido", 0.0, 0.7)
	Efectos.explosion(self, global_position, Color(1.0, 0.5, 0.8), 40)
	Efectos.explosion(self, global_position, Color(1.0, 0.85, 0.3), 24)
	super()
