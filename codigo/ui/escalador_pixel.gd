class_name EscaladorPixel
extends Control
## Contenedor raíz de las interfaces del modo Supervivencia.
## Escala todo su contenido por un número ENTERO (x3 a 648 px de alto, x5 a 1080p) para que el
## pixel art y la fuente pixel se vean nítidos a cualquier resolución.
## Las escenas que lo usan desactivan el escalado de contenido de la ventana (ver activar_pixel_perfect).
## Los hijos se anclan a este nodo como a una pantalla de tamaño (ventana / escala).

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Diferido también: si venimos del modo arena, su escena restaura el modo del proyecto al salir.
	activar_pixel_perfect(true)
	ArenaNetwork.use_pixel_perfect_stretch.call_deferred(true)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	_ajustar.call_deferred()

func _ajustar() -> void:
	if not is_inside_tree():
		return
	var tamano_ventana := get_viewport_rect().size
	var escala := obtener_escala(tamano_ventana)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	scale = Vector2.ONE * escala
	size = tamano_ventana / escala

## Misma escala que usa la cámara del juego para que mundo e interfaz tengan píxeles del mismo tamaño.
static func obtener_escala(tamano_ventana: Vector2) -> float:
	return ArenaNetwork.pixel_scale_for(tamano_ventana)

## El viewport pasa a medir lo mismo que la ventana (sin escalado fraccionario del proyecto).
static func activar_pixel_perfect(activo: bool) -> void:
	ArenaNetwork.use_pixel_perfect_stretch(activo)
