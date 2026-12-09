extends Node
## GameManager (Autoload): puntaje, combo, récord y cambio de escenas.
##
## El puntaje NO vive en el jugador: cualquier sistema llama a sumar_puntos() y el HUD
## se entera por la señal score_changed (nunca consulta el valor en _process).
## El récord (high score) se guarda en disco en user://records.cfg con ConfigFile
## y se carga al iniciar, así se conserva al cerrar el juego.

signal score_changed(nuevo_valor: int)
signal high_score_changed(nuevo_valor: int)
## combo = enemigos seguidos sin dejar pasar TIEMPO_COMBO; multiplicador = puntos x1, x2 o x3.
signal combo_changed(combo: int, multiplicador: int)
## Para los números flotantes: cuántos puntos se ganaron y dónde (en coordenadas del mundo).
signal puntos_ganados(cantidad: int, posicion: Vector2)

const RUTA_RECORDS := "user://records.cfg"
const RUTA_OPCIONES := "user://opciones.cfg"
const TIEMPO_COMBO := 2.5

const ESCENA_MENU := "res://escenas/ui/menu_principal.tscn"
const ESCENA_JUEGO := "res://escenas/supervivencia/supervivencia.tscn"
const ESCENA_GAME_OVER := "res://escenas/ui/game_over.tscn"
const ESCENA_VICTORIA := "res://escenas/ui/victoria.tscn"

var score: int = 0
## Récord histórico (cargado del disco). También sirve de récord de la sesión.
var high_score: int = 0
## Mejor puntaje conseguido desde que se abrió el juego (en memoria).
var high_score_sesion: int = 0
var combo: int = 0
## Resumen de la última partida para la pantalla de Game Over / Victoria.
var ultimo_resultado: Dictionary = {}
var nuevo_record: bool = false

var _timer_combo: Timer
var _capa_fundido: CanvasLayer
var _fundido: ColorRect
var _cambiando_escena: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_timer_combo = Timer.new()
	_timer_combo.one_shot = true
	_timer_combo.wait_time = TIEMPO_COMBO
	# El combo se congela con el juego en pausa.
	_timer_combo.process_mode = Node.PROCESS_MODE_PAUSABLE
	_timer_combo.timeout.connect(_reiniciar_combo)
	add_child(_timer_combo)
	_crear_fundido()
	cargar_record()
	_aplicar_pantalla_completa_guardada()

# ------------------------------------------------------------ puntaje

func nueva_partida() -> void:
	score = 0
	nuevo_record = false
	ultimo_resultado = {}
	_reiniciar_combo()
	score_changed.emit(score)
	high_score_changed.emit(high_score)

## Suma puntos. Si se pasa una posición, se muestra un número flotante en ese punto.
func sumar_puntos(cantidad: int, posicion: Variant = null) -> void:
	if cantidad <= 0:
		return
	score += cantidad
	score_changed.emit(score)
	if posicion is Vector2:
		puntos_ganados.emit(cantidad, posicion)
	if score > high_score:
		high_score = score
		nuevo_record = true
		high_score_changed.emit(high_score)
	if score > high_score_sesion:
		high_score_sesion = score

## Cada enemigo vale distinto; matar seguido sube el combo y multiplica los puntos.
func registrar_enemigo_derrotado(puntos_base: int, posicion: Vector2) -> void:
	combo += 1
	_timer_combo.start()
	var multiplicador := obtener_multiplicador()
	combo_changed.emit(combo, multiplicador)
	sumar_puntos(puntos_base * multiplicador, posicion)

func obtener_multiplicador() -> int:
	if combo >= 8:
		return 3
	if combo >= 4:
		return 2
	return 1

func _reiniciar_combo() -> void:
	if combo == 0:
		return
	combo = 0
	combo_changed.emit(0, 1)

# ------------------------------------------------------------ fin de partida

## Guarda el resumen, el récord en disco y cambia a la pantalla de victoria o de derrota.
func terminar_partida(victoria: bool, datos: Dictionary = {}) -> void:
	ultimo_resultado = datos.duplicate()
	ultimo_resultado["victoria"] = victoria
	ultimo_resultado["score"] = score
	_reiniciar_combo()
	guardar_record()
	cambiar_escena(ESCENA_VICTORIA if victoria else ESCENA_GAME_OVER)

func guardar_record() -> void:
	var archivo := ConfigFile.new()
	archivo.load(RUTA_RECORDS)
	archivo.set_value("records", "high_score", high_score)
	var error := archivo.save(RUTA_RECORDS)
	if error != OK:
		printerr("No se pudo guardar el récord: ", error_string(error))

func cargar_record() -> void:
	var archivo := ConfigFile.new()
	if archivo.load(RUTA_RECORDS) != OK:
		high_score = 0
		return
	high_score = int(archivo.get_value("records", "high_score", 0))

# ------------------------------------------------------------ escenas

## Cambia de escena con un fundido a negro. Quita la pausa por si se sale desde el menú de pausa.
func cambiar_escena(ruta: String) -> void:
	if _cambiando_escena:
		return
	_cambiando_escena = true
	var tween := create_tween()
	tween.tween_property(_fundido, "color:a", 1.0, 0.3)
	await tween.finished
	get_tree().paused = false
	var error := get_tree().change_scene_to_file(ruta)
	if error != OK:
		printerr("No se pudo cambiar a la escena: ", ruta)
	# Espera a que la nueva escena esté en el árbol antes de aclarar.
	await get_tree().process_frame
	await get_tree().process_frame
	var tween_salida := create_tween()
	tween_salida.tween_property(_fundido, "color:a", 0.0, 0.35)
	_cambiando_escena = false

func ir_al_menu() -> void:
	cambiar_escena(ESCENA_MENU)

func jugar() -> void:
	cambiar_escena(ESCENA_JUEGO)

func salir_del_juego() -> void:
	guardar_record()
	get_tree().quit()

func _crear_fundido() -> void:
	_capa_fundido = CanvasLayer.new()
	_capa_fundido.layer = 100
	add_child(_capa_fundido)
	_fundido = ColorRect.new()
	_fundido.color = Color(0, 0, 0, 0)
	_fundido.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fundido.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capa_fundido.add_child(_fundido)

# ------------------------------------------------------------ pantalla completa

func es_pantalla_completa() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func fijar_pantalla_completa(activa: bool) -> void:
	if not Engine.is_embedded_in_editor():
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if activa else DisplayServer.WINDOW_MODE_WINDOWED)
	var archivo := ConfigFile.new()
	archivo.load(RUTA_OPCIONES)
	archivo.set_value("video", "pantalla_completa", activa)
	archivo.save(RUTA_OPCIONES)

func _aplicar_pantalla_completa_guardada() -> void:
	var archivo := ConfigFile.new()
	if archivo.load(RUTA_OPCIONES) != OK or not archivo.has_section_key("video", "pantalla_completa"):
		return
	if Engine.is_embedded_in_editor():
		return
	var activa := bool(archivo.get_value("video", "pantalla_completa", true))
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if activa else DisplayServer.WINDOW_MODE_WINDOWED)
