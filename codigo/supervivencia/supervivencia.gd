extends Node2D
## Escena de juego del modo Supervivencia: arma el mapa, conecta los sistemas por señales
## y decide el final de la partida.
##   Derrota: la vida del jugador llega a 0 (señal jugador.murio)  -> pantalla Game Over.
##   Victoria: se superan las 5 oleadas, la última con el jefe (gestor.todas_completadas) -> pantalla Victoria.

signal tiempo_cambiado(segundos: int)

const TEXTURA_SUELO: Texture2D = preload("res://assets/assets/Godot_Autotiles_16x16.png")
const TEXTURA_CAMPING: Texture2D = preload("res://assets/assets/11_Camping_16x16.png")
const COLUMNAS := 40
const FILAS := 26
const CELDA := 16
const TILE_PASTO := Vector2i(9, 54)
const REGION_TOCON := Rect2(311, 561, 17, 16)
const REGIONES_ROCA: Array[Rect2] = [
	Rect2(304, 592, 16, 16), Rect2(320, 592, 16, 16), Rect2(336, 592, 16, 16),
	Rect2(304, 608, 16, 16), Rect2(320, 608, 16, 16), Rect2(336, 608, 16, 16),
]
const REGIONES_DECORACION: Array[Rect2] = [
	Rect2(352, 608, 16, 16), Rect2(368, 608, 16, 16),
	Rect2(352, 624, 16, 16), Rect2(368, 624, 16, 16),
]
## Rocas puestas a mano (celdas de 16 px): cobertura contra los hechiceros sin encerrar al jugador.
const CELDAS_ROCAS: Array[Vector2i] = [
	Vector2i(8, 6), Vector2i(9, 6), Vector2i(8, 7),
	Vector2i(30, 6), Vector2i(31, 6), Vector2i(31, 7),
	Vector2i(8, 18), Vector2i(8, 19), Vector2i(9, 19),
	Vector2i(31, 18), Vector2i(30, 19), Vector2i(31, 19),
	Vector2i(17, 10), Vector2i(22, 10), Vector2i(17, 15), Vector2i(22, 15),
	Vector2i(13, 13), Vector2i(26, 12), Vector2i(4, 12), Vector2i(35, 13),
	Vector2i(20, 4), Vector2i(19, 21),
]
## Tamaño y posición de la hotbar dentro de userinterface (maquetada para 1152x648).
const LIMITES_HOTBAR := Rect2(296, 521, 563, 121)
## Vida que se recupera al superar cada oleada.
const CURACION_POR_OLEADA := 25

var segundos: int = 0
var _terminada: bool = false

@onready var suelo: TileMapLayer = $Suelo
@onready var decoracion: Node2D = $Decoracion
@onready var obstaculos: Node2D = $Mundo/Obstaculos
@onready var jugador: JugadorSupervivencia = $Mundo/Jugador
@onready var gestor: GestorOleadas = $GestorOleadas
@onready var hud: HUDSupervivencia = $HUD
@onready var menu_pausa: CanvasLayer = $MenuPausa
@onready var interfaz: CanvasLayer = $userinterface
@onready var reloj: Timer = $Reloj
@onready var timer_inicio: Timer = $TimerInicio

func _ready() -> void:
	get_tree().paused = false
	GameManager.nueva_partida()
	_preparar_inventario()
	_construir_mapa()
	_configurar_camara()
	get_viewport().size_changed.connect(_configurar_camara)
	get_viewport().size_changed.connect(_ubicar_hotbar)
	_ubicar_hotbar()

	# Conexiones entre sistemas (todas por señales).
	hud.conectar(jugador, gestor, self)
	jugador.murio.connect(_on_jugador_murio)
	gestor.todas_completadas.connect(_on_victoria)
	gestor.oleada_completada.connect(func(_numero: int, _bonus: int) -> void:
		jugador.curar(CURACION_POR_OLEADA))
	GameManager.puntos_ganados.connect(_on_puntos_ganados)
	reloj.timeout.connect(_on_reloj)

	AudioManager.reproducir_musica("juego")
	hud.mostrar_anuncio("¡Prepárate!", "Sobrevive 5 oleadas", 1.4)
	timer_inicio.timeout.connect(_empezar)
	timer_inicio.start()

func _empezar() -> void:
	reloj.start()
	gestor.iniciar()

## Atajo SOLO para desarrollo (no funciona en el ejecutable exportado en modo release):
## F9 elimina los enemigos actuales y pasa a la siguiente oleada. Útil para grabar el video.
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or _terminada:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		gestor.saltar_oleada()

func _preparar_inventario() -> void:
	PlayerInventory.clear_all()
	PlayerInventory.add_item_to_hotbar("espada de madera", 1)
	PlayerInventory.add_item_to_hotbar("arco inicial", 1)
	PlayerInventory.add_item_to_hotbar("mini poti", 2)
	PlayerInventory.select_hotbar_slot(0)

func _on_reloj() -> void:
	segundos += 1
	tiempo_cambiado.emit(segundos)

func _on_puntos_ganados(cantidad: int, posicion: Vector2) -> void:
	Efectos.texto_flotante(self, posicion, "+%d" % cantidad, Color(1.0, 0.85, 0.3))

# ------------------------------------------------------------ fin de partida

func _on_jugador_murio() -> void:
	if _terminada:
		return
	_terminada = true
	menu_pausa.permitir_pausa = false
	gestor.detener()
	reloj.stop()
	AudioManager.detener_musica(1.5)
	hud.mostrar_anuncio("Has caído...", "", 2.0)
	_terminar_despues_de(2.2, false)

func _on_victoria() -> void:
	if _terminada:
		return
	_terminada = true
	menu_pausa.permitir_pausa = false
	reloj.stop()
	hud.mostrar_anuncio("¡VICTORIA!", "El Rey Slime ha sido derrotado", 2.5)
	_terminar_despues_de(3.5, true)

func _terminar_despues_de(espera: float, victoria: bool) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = espera
	timer.timeout.connect(func() -> void:
		GameManager.terminar_partida(victoria, {
			"oleada": gestor.oleada_actual,
			"total_oleadas": gestor.total_oleadas(),
			"enemigos": gestor.enemigos_derrotados,
			"tiempo": segundos,
		}))
	add_child(timer)
	timer.start()

# ------------------------------------------------------------ mapa

func _construir_mapa() -> void:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(CELDA, CELDA)
	var fuente := TileSetAtlasSource.new()
	fuente.texture = TEXTURA_SUELO
	fuente.texture_region_size = Vector2i(CELDA, CELDA)
	fuente.create_tile(TILE_PASTO)
	var id_fuente := tile_set.add_source(fuente)
	suelo.tile_set = tile_set
	for y in range(FILAS):
		for x in range(COLUMNAS):
			suelo.set_cell(Vector2i(x, y), id_fuente, TILE_PASTO)

	# Tocones en el borde (los muros con colisión están en la escena: nodo Muros).
	for x in range(COLUMNAS):
		_sprite_region(decoracion, REGION_TOCON, _centro_celda(Vector2i(x, 0)), Color(0.8, 0.76, 0.72))
		_sprite_region(obstaculos, REGION_TOCON, _centro_celda(Vector2i(x, FILAS - 1)), Color(0.8, 0.76, 0.72))
	for y in range(1, FILAS - 1):
		_sprite_region(obstaculos, REGION_TOCON, _centro_celda(Vector2i(0, y)), Color(0.8, 0.76, 0.72))
		_sprite_region(obstaculos, REGION_TOCON, _centro_celda(Vector2i(COLUMNAS - 1, y)), Color(0.8, 0.76, 0.72))

	# Rocas con colisión (grupo "mundo": frenan flechas y orbes y tapan la visión del hechicero).
	for i in range(CELDAS_ROCAS.size()):
		var roca := StaticBody2D.new()
		roca.add_to_group("mundo")
		roca.collision_layer = 1
		roca.collision_mask = 0
		roca.position = _centro_celda(CELDAS_ROCAS[i])
		var forma := CollisionShape2D.new()
		var circulo := CircleShape2D.new()
		circulo.radius = 7.0
		forma.shape = circulo
		forma.position = Vector2(0, 1)
		roca.add_child(forma)
		_sprite_region(roca, REGIONES_ROCA[i % REGIONES_ROCA.size()], Vector2.ZERO, Color.WHITE)
		obstaculos.add_child(roca)

	# Flores y pasto decorativo (semilla fija: el mapa siempre se ve igual).
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	for i in range(70):
		var celda := Vector2i(rng.randi_range(1, COLUMNAS - 2), rng.randi_range(1, FILAS - 2))
		if celda in CELDAS_ROCAS:
			continue
		var adorno := _sprite_region(decoracion,
			REGIONES_DECORACION[rng.randi_range(0, REGIONES_DECORACION.size() - 1)],
			_centro_celda(celda) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)), Color.WHITE)
		adorno.modulate.a = 0.85

func _sprite_region(padre: Node, region: Rect2, posicion: Vector2, tinte: Color) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = TEXTURA_CAMPING
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.position = posicion
	sprite.modulate = tinte
	padre.add_child(sprite)
	return sprite

func _centro_celda(celda: Vector2i) -> Vector2:
	return Vector2(celda) * CELDA + Vector2.ONE * CELDA / 2.0

# ------------------------------------------------------------ cámara e interfaz

func _configurar_camara() -> void:
	var camara := jugador.player_camera
	# Zoom entero (pixel art nítido), un punto menos que la interfaz para ver más del mapa.
	var escala := maxf(2.0, EscaladorPixel.obtener_escala(get_viewport_rect().size) - 1.0)
	camara.zoom = Vector2.ONE * escala
	camara.limit_left = 0
	camara.limit_top = 0
	camara.limit_right = COLUMNAS * CELDA
	camara.limit_bottom = FILAS * CELDA
	camara.make_current()

func _ubicar_hotbar() -> void:
	var tamano := get_viewport_rect().size
	var hotbar := interfaz.get_node_or_null("hotbar") as Node2D
	var escala_hotbar := clampf(tamano.y / 900.0, 0.5, 2.0)
	var inventario := interfaz.get_node_or_null("inventory") as Node2D
	if inventario != null:
		inventario.scale = Vector2.ONE * (tamano.y / 648.0)
	if hotbar != null:
		hotbar.scale = Vector2.ONE * escala_hotbar
		hotbar.position = Vector2(
			tamano.x / 2.0 - escala_hotbar * LIMITES_HOTBAR.get_center().x,
			tamano.y - 6.0 - escala_hotbar * LIMITES_HOTBAR.end.y)
