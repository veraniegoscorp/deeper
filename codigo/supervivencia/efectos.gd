class_name Efectos
extends RefCounted
## Efectos visuales de respuesta ("game feel") que usan varios sistemas:
## - texto_flotante: números de daño y de puntos que suben y se desvanecen.
## - explosion: partículas (CPUParticles2D) al morir un enemigo o recoger algo.
## Se agregan al nodo del grupo "contenedor_efectos" de la escena (o a la escena actual).

const FUENTE: Font = preload("res://fonts/FantasyRPGtext (size 12).ttf")

static func _contenedor(referencia: Node) -> Node:
	if referencia == null or not referencia.is_inside_tree():
		return null
	var contenedor := referencia.get_tree().get_first_node_in_group("contenedor_efectos")
	return contenedor if contenedor != null else referencia.get_tree().current_scene

static func texto_flotante(referencia: Node, posicion: Vector2, texto: String, color: Color,
		grande: bool = false) -> void:
	var contenedor := _contenedor(referencia)
	if contenedor == null:
		return
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.add_theme_font_override("font", FUENTE)
	etiqueta.add_theme_font_size_override("font_size", 12)
	etiqueta.add_theme_color_override("font_color", color)
	etiqueta.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.05))
	etiqueta.add_theme_constant_override("outline_size", 3)
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.size = Vector2(120, 16)
	etiqueta.pivot_offset = Vector2(60, 8)
	# Con la cámara a zoom N, se escala para que la fuente pixel quede a un tamaño entero en pantalla.
	var zoom := 3.0
	var camara := referencia.get_viewport().get_camera_2d()
	if camara != null:
		zoom = camara.zoom.x
	var escala := maxf(1.0, roundf(zoom * (0.85 if grande else 0.6))) / zoom
	etiqueta.scale = Vector2.ONE * escala
	etiqueta.z_index = 50
	contenedor.add_child(etiqueta)
	etiqueta.global_position = posicion - Vector2(60, 8)
	var tween := etiqueta.create_tween().set_parallel(true)
	tween.tween_property(etiqueta, "position:y", etiqueta.position.y - 16.0, 0.8).set_ease(Tween.EASE_OUT)
	tween.tween_property(etiqueta, "modulate:a", 0.0, 0.5).set_delay(0.4)
	tween.chain().tween_callback(etiqueta.queue_free)

static func explosion(referencia: Node, posicion: Vector2, color: Color, cantidad: int = 14) -> void:
	var contenedor := _contenedor(referencia)
	if contenedor == null:
		return
	var particulas := CPUParticles2D.new()
	particulas.one_shot = true
	particulas.explosiveness = 1.0
	particulas.amount = cantidad
	particulas.lifetime = 0.55
	particulas.direction = Vector2.UP
	particulas.spread = 180.0
	particulas.gravity = Vector2(0, 160)
	particulas.initial_velocity_min = 40.0
	particulas.initial_velocity_max = 110.0
	particulas.scale_amount_min = 1.0
	particulas.scale_amount_max = 2.5
	var degradado := Gradient.new()
	degradado.set_color(0, color)
	degradado.set_color(1, Color(color.r, color.g, color.b, 0.0))
	particulas.color_ramp = degradado
	particulas.z_index = 40
	particulas.finished.connect(particulas.queue_free)
	contenedor.add_child(particulas)
	particulas.global_position = posicion
	particulas.emitting = true
