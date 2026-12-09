class_name GestorOleadas
extends Node
## Controla la aparición (spawn) de enemigos por OLEADAS, definidas en data/oleadas.json.
##
## - TimerSpawn hace aparecer un enemigo de la cola en cada tick (respetando max_vivos).
## - Dificultad creciente:
##     * entre oleadas: más enemigos, tipos nuevos, más vida y velocidad (aumento_*_por_oleada);
##     * dentro de una oleada: cada aparición acorta el intervalo del Timer (reduccion_intervalo_por_aparicion).
## - Al morir todos los enemigos de la oleada se da un bonus de puntos y, tras TimerDescanso, empieza la siguiente.
## - En la última oleada aparece el jefe: al derrotarlo se gana la partida (señal todas_completadas).
## El HUD y el nivel se enteran de todo por señales.

signal oleada_iniciada(numero: int, total: int, nombre: String)
signal oleada_completada(numero: int, bonus: int)
signal enemigos_restantes_cambiado(cantidad: int)
signal jefe_aparecio(jefe: EnemigoBase)
signal todas_completadas

const RUTA_DATOS := "res://data/oleadas.json"
const ESCENA_RECOGIBLE: PackedScene = preload("res://escenas/supervivencia/recogible.tscn")
const ESCENAS_ENEMIGOS := {
	"slime": preload("res://escenas/supervivencia/enemigos/slime.tscn"),
	"murcielago": preload("res://escenas/supervivencia/enemigos/murcielago.tscn"),
	"hechicero": preload("res://escenas/supervivencia/enemigos/hechicero.tscn"),
	"rey_slime": preload("res://escenas/supervivencia/enemigos/rey_slime.tscn"),
}
const TEXTURA_MARCA: Texture2D = preload("res://assets/efectos/sombra.png")
const AVISO_APARICION := 0.7
const DISTANCIA_MINIMA_JUGADOR := 130.0

@export var contenedor_enemigos: Node2D
@export var contenedor_objetos: Node2D
## Rectángulo jugable (dentro de los muros) donde pueden aparecer enemigos.
@export var area_juego: Rect2 = Rect2(24, 24, 592, 368)

var datos: Dictionary = {}
var oleadas: Array = []
var oleada_actual: int = 0
var enemigos_derrotados: int = 0
var activo: bool = false

var _cola: Array[String] = []
## Enemigos en escena + los que están por aparecer (marca de aviso).
var _vivos: int = 0
var _max_vivos: int = 5
var _jefe: EnemigoBase
var _es_oleada_jefe: bool = false

@onready var timer_spawn: Timer = $TimerSpawn
@onready var timer_descanso: Timer = $TimerDescanso

func _ready() -> void:
	datos = Jsondata.loadData(RUTA_DATOS)
	oleadas = datos.get("oleadas", [])
	if oleadas.is_empty():
		printerr("No hay oleadas definidas en ", RUTA_DATOS)
	timer_spawn.timeout.connect(_on_timer_spawn)
	timer_descanso.timeout.connect(_on_descanso_terminado)

func total_oleadas() -> int:
	return oleadas.size()

func iniciar() -> void:
	activo = true
	enemigos_derrotados = 0
	_comenzar_oleada(1)

func detener() -> void:
	activo = false
	timer_spawn.stop()
	timer_descanso.stop()

## Atajo de desarrollo: termina la oleada actual al instante (ver supervivencia.gd, tecla F9).
func saltar_oleada() -> void:
	if not activo or oleada_actual == 0:
		return
	if not timer_descanso.is_stopped():
		# Estaba en el descanso entre oleadas: empieza la siguiente ya.
		timer_descanso.stop()
		_comenzar_oleada(oleada_actual + 1)
		return
	_cola.clear()
	for enemigo in get_tree().get_nodes_in_group("enemigos"):
		if enemigo is EnemigoBase and enemigo != _jefe:
			enemigo.desvanecer()
	_vivos = 0
	if _jefe != null and is_instance_valid(_jefe):
		_jefe.morir()  # da sus puntos y dispara la victoria por la vía normal
	else:
		_completar_oleada()

func enemigos_restantes() -> int:
	return _cola.size() + _vivos

# ------------------------------------------------------------ oleadas

func _comenzar_oleada(numero: int) -> void:
	if not activo:
		return
	oleada_actual = numero
	var oleada: Dictionary = oleadas[numero - 1]
	_cola.clear()
	var enemigos: Dictionary = oleada.get("enemigos", {})
	for tipo in enemigos:
		for i in range(int(enemigos[tipo])):
			_cola.append(str(tipo))
	_cola.shuffle()
	_max_vivos = int(oleada.get("max_vivos", 5))
	timer_spawn.wait_time = float(oleada.get("intervalo", 1.5))
	timer_spawn.start()
	_es_oleada_jefe = oleada.has("jefe")
	oleada_iniciada.emit(numero, total_oleadas(), str(oleada.get("nombre", "")))
	AudioManager.reproducir_sfx("oleada", 0.0)
	if _es_oleada_jefe:
		AudioManager.reproducir_musica("jefe", 1.5)
		_aparecer_jefe(str(oleada["jefe"]))
	else:
		AudioManager.reproducir_musica("juego")
	enemigos_restantes_cambiado.emit(enemigos_restantes())

func _on_timer_spawn() -> void:
	if not activo:
		return
	if _cola.is_empty():
		timer_spawn.stop()
		return
	if _vivos >= _max_vivos:
		return  # se espera al siguiente tick
	_preparar_aparicion(_cola.pop_back(), Vector2.INF)
	# Dificultad dentro de la oleada: el intervalo entre apariciones se va acortando.
	var reduccion := float(datos.get("reduccion_intervalo_por_aparicion", 0.96))
	var minimo := float(datos.get("intervalo_minimo", 0.45))
	timer_spawn.wait_time = maxf(minimo, timer_spawn.wait_time * reduccion)

func _completar_oleada() -> void:
	timer_spawn.stop()
	var bonus := int(datos.get("bonus_por_oleada", 50)) * oleada_actual
	var jugador := get_tree().get_first_node_in_group("jugador") as Node2D
	GameManager.sumar_puntos(bonus, jugador.global_position + Vector2(0, -26) if jugador != null else null)
	oleada_completada.emit(oleada_actual, bonus)
	var oleada: Dictionary = oleadas[oleada_actual - 1]
	if oleada.has("recompensa") and jugador != null:
		_soltar(_tipo_de_objeto(str(oleada["recompensa"])), str(oleada["recompensa"]),
			jugador.global_position + Vector2(0, -28), true)
	if oleada_actual >= total_oleadas():
		activo = false
		todas_completadas.emit()
	else:
		timer_descanso.wait_time = float(datos.get("descanso_entre_oleadas", 4.0))
		timer_descanso.start()

func _on_descanso_terminado() -> void:
	_comenzar_oleada(oleada_actual + 1)

# ------------------------------------------------------------ aparición

## Muestra una marca en el suelo y, tras un aviso, crea el enemigo (así el jugador no recibe sorpresas injustas).
func _preparar_aparicion(tipo: String, posicion: Vector2) -> void:
	if posicion == Vector2.INF:
		posicion = _posicion_aleatoria()
	_vivos += 1
	var marca := Sprite2D.new()
	marca.texture = TEXTURA_MARCA
	marca.modulate = Color(0.8, 0.2, 0.9, 0.0)
	marca.scale = Vector2(0.4, 0.6)
	contenedor_objetos.add_child(marca)
	marca.global_position = posicion + Vector2(0, 6)
	var tween := marca.create_tween()
	tween.set_parallel(true)
	tween.tween_property(marca, "modulate:a", 0.9, AVISO_APARICION)
	tween.tween_property(marca, "scale", Vector2(1.2, 1.4), AVISO_APARICION)
	tween.chain().tween_callback(func() -> void:
		marca.queue_free()
		if activo:
			_crear_enemigo(tipo, posicion)
		else:
			_vivos = maxi(0, _vivos - 1))

func _crear_enemigo(tipo: String, posicion: Vector2) -> EnemigoBase:
	if not ESCENAS_ENEMIGOS.has(tipo):
		printerr("Tipo de enemigo desconocido: ", tipo)
		_vivos = maxi(0, _vivos - 1)
		return null
	var enemigo := ESCENAS_ENEMIGOS[tipo].instantiate() as EnemigoBase
	# Dificultad entre oleadas: más vida y velocidad (el jefe ya viene ajustado).
	if tipo != "rey_slime":
		var nivel := oleada_actual - 1
		enemigo.mult_vida = 1.0 + float(datos.get("aumento_vida_por_oleada", 0.12)) * nivel
		enemigo.mult_velocidad = 1.0 + float(datos.get("aumento_velocidad_por_oleada", 0.07)) * nivel
	enemigo.position = posicion
	enemigo.murio.connect(_on_enemigo_murio)
	contenedor_enemigos.add_child(enemigo)
	return enemigo

func _aparecer_jefe(tipo: String) -> void:
	_vivos += 1
	var centro := area_juego.get_center() + Vector2(0, -60)
	var jefe := _crear_enemigo(tipo, centro)
	if jefe == null:
		return
	_jefe = jefe
	if jefe.has_signal("invocar"):
		jefe.connect("invocar", _on_jefe_invoca)
	jefe_aparecio.emit(jefe)

func _on_jefe_invoca(tipo: String, posicion: Vector2) -> void:
	if not activo:
		return
	posicion.x = clampf(posicion.x, area_juego.position.x, area_juego.end.x)
	posicion.y = clampf(posicion.y, area_juego.position.y, area_juego.end.y)
	_preparar_aparicion(tipo, posicion)
	enemigos_restantes_cambiado.emit(enemigos_restantes())

func _posicion_aleatoria() -> Vector2:
	var jugador := get_tree().get_first_node_in_group("jugador") as Node2D
	var espacio := contenedor_enemigos.get_world_2d().direct_space_state
	var consulta := PhysicsPointQueryParameters2D.new()
	consulta.collision_mask = 1
	var candidato := area_juego.get_center()
	for intento in range(30):
		candidato = Vector2(
			randf_range(area_juego.position.x, area_juego.end.x),
			randf_range(area_juego.position.y, area_juego.end.y))
		if jugador != null and candidato.distance_to(jugador.global_position) < DISTANCIA_MINIMA_JUGADOR:
			continue
		consulta.position = candidato
		if espacio.intersect_point(consulta, 1).is_empty():
			return candidato
	return candidato

# ------------------------------------------------------------ muertes y botín

func _on_enemigo_murio(enemigo: EnemigoBase) -> void:
	_vivos = maxi(0, _vivos - 1)
	enemigos_derrotados += 1
	_soltar_botin(enemigo)
	if enemigo == _jefe:
		_jefe = null
		# Al caer el jefe se esfuman los demás enemigos y se gana la oleada.
		_cola.clear()
		for otro in get_tree().get_nodes_in_group("enemigos"):
			if otro != enemigo and otro is EnemigoBase:
				otro.desvanecer()
		_vivos = 0
		enemigos_restantes_cambiado.emit(0)
		_completar_oleada()
		return
	enemigos_restantes_cambiado.emit(enemigos_restantes())
	if activo and not _es_oleada_jefe and _cola.is_empty() and _vivos == 0:
		_completar_oleada()
	elif activo and _es_oleada_jefe and _cola.is_empty():
		# En la oleada del jefe los secuaces vuelven a aparecer mientras el jefe siga vivo.
		var oleada: Dictionary = oleadas[oleada_actual - 1]
		var enemigos: Dictionary = oleada.get("enemigos", {})
		_cola.append(str(enemigos.keys().pick_random()))
		if timer_spawn.is_stopped():
			timer_spawn.start()

func _soltar_botin(enemigo: EnemigoBase) -> void:
	var botin: Dictionary = datos.get("botin", {})
	var origen := enemigo.global_position
	for i in range(enemigo.monedas):
		_soltar("moneda", "", origen + Vector2(randf_range(-10, 10), randf_range(-6, 6)))
	var tirada := randf()
	var p_corazon := float(botin.get("probabilidad_corazon", 0.1))
	var p_mejora := float(botin.get("probabilidad_mejora", 0.06))
	var p_pocion := float(botin.get("probabilidad_pocion", 0.04))
	if tirada < p_corazon:
		_soltar("corazon", "corazon", origen)
	elif tirada < p_corazon + p_mejora:
		var mejoras: Array = botin.get("mejoras", [])
		if not mejoras.is_empty():
			_soltar("mejora", str(mejoras.pick_random()), origen)
	elif tirada < p_corazon + p_mejora + p_pocion:
		_soltar("item", "mini poti", origen)

func _tipo_de_objeto(item_id: String) -> String:
	var categoria := str(Jsondata.item_data.get(item_id, {}).get("itemcategory", ""))
	return "mejora" if categoria == "powerup" else "item"

func _soltar(tipo: String, item_id: String, posicion: Vector2, permanente: bool = false) -> void:
	var objeto := ESCENA_RECOGIBLE.instantiate()
	objeto.tipo = tipo
	objeto.item_id = item_id
	objeto.permanente = permanente
	objeto.position = posicion
	# Diferido: se llama desde callbacks de física (muerte de enemigos).
	contenedor_objetos.add_child.call_deferred(objeto)
