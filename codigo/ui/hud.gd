class_name HUDSupervivencia
extends CanvasLayer
## HUD del modo Supervivencia. Está en un CanvasLayer propio: no se mueve con la cámara.
##
## TODO se actualiza por SEÑALES (nunca se consulta nada en _process):
##   GameManager.score_changed / high_score_changed / combo_changed -> puntaje, récord y combo
##   jugador.vida_cambiada / herido                                 -> barra de vida y parpadeo
##   gestor.oleada_iniciada / oleada_completada / enemigos_restantes_cambiado / jefe_aparecio
##   nivel.tiempo_cambiado                                         -> reloj
## Respuestas visuales con Tween: el puntaje "salta" al subir, la vida parpadea en rojo al recibir daño,
## el combo late y los anuncios de oleada entran y salen.

const SEGUNDOS_AYUDA := 14.0

@onready var barra_vida: TextureProgressBar = %BarraVida
@onready var texto_vida: Label = %TextoVida
@onready var caja_vida: Control = %CajaVida
@onready var puntaje: Label = %Puntaje
@onready var record: Label = %Record
@onready var combo: Label = %Combo
@onready var oleada: Label = %Oleada
@onready var enemigos: Label = %Enemigos
@onready var tiempo: Label = %Tiempo
@onready var caja_jefe: Control = %CajaJefe
@onready var barra_jefe: TextureProgressBar = %BarraJefe
@onready var nombre_jefe: Label = %NombreJefe
@onready var anuncio: Label = %Anuncio
@onready var subtitulo: Label = %Subtitulo
@onready var ayuda: Control = %Ayuda

var _tween_puntaje: Tween
var _tween_vida: Tween
var _tween_combo: Tween
var _tween_anuncio: Tween

func _ready() -> void:
	caja_jefe.visible = false
	combo.visible = false
	anuncio.modulate.a = 0.0
	subtitulo.modulate.a = 0.0
	GameManager.score_changed.connect(_on_score_changed)
	GameManager.high_score_changed.connect(_on_high_score_changed)
	GameManager.combo_changed.connect(_on_combo_changed)
	_on_score_changed(GameManager.score)
	_on_high_score_changed(GameManager.high_score)
	# Ayuda de controles (tutorial integrado): se desvanece sola.
	var tween := create_tween()
	tween.tween_interval(SEGUNDOS_AYUDA)
	tween.tween_property(ayuda, "modulate:a", 0.0, 1.0)
	tween.tween_callback(ayuda.hide)

## El nivel conecta aquí al jugador, al gestor de oleadas y a sí mismo (reloj).
func conectar(jugador: JugadorSupervivencia, gestor: GestorOleadas, nivel: Node) -> void:
	jugador.vida_cambiada.connect(_on_vida_cambiada)
	jugador.herido.connect(_on_jugador_herido)
	_on_vida_cambiada(jugador.health, jugador.max_health)
	gestor.oleada_iniciada.connect(_on_oleada_iniciada)
	gestor.oleada_completada.connect(_on_oleada_completada)
	gestor.enemigos_restantes_cambiado.connect(_on_enemigos_restantes)
	gestor.jefe_aparecio.connect(_on_jefe_aparecio)
	nivel.tiempo_cambiado.connect(_on_tiempo_cambiado)
	oleada.text = "Oleada 0/%d" % gestor.total_oleadas()

# ------------------------------------------------------------ puntaje

func _on_score_changed(nuevo_valor: int) -> void:
	puntaje.text = "Puntaje: %d" % nuevo_valor
	if nuevo_valor == 0:
		return
	# Respuesta visual: el puntaje crece y vuelve.
	if _tween_puntaje != null and _tween_puntaje.is_running():
		_tween_puntaje.kill()
	puntaje.pivot_offset = Vector2(0, puntaje.size.y / 2.0)
	puntaje.scale = Vector2(1.35, 1.35)
	puntaje.modulate = Color(1.0, 0.9, 0.4)
	_tween_puntaje = create_tween().set_parallel(true)
	_tween_puntaje.tween_property(puntaje, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	_tween_puntaje.tween_property(puntaje, "modulate", Color.WHITE, 0.3)

func _on_high_score_changed(nuevo_valor: int) -> void:
	record.text = "Récord: %d" % nuevo_valor

func _on_combo_changed(cantidad: int, multiplicador: int) -> void:
	if cantidad < 2:
		combo.visible = false
		return
	combo.visible = true
	combo.text = "Combo %d  x%d" % [cantidad, multiplicador]
	combo.add_theme_color_override("font_color",
		[Color(1, 1, 1), Color(1, 0.75, 0.3), Color(1, 0.4, 0.3)][clampi(multiplicador - 1, 0, 2)])
	if _tween_combo != null and _tween_combo.is_running():
		_tween_combo.kill()
	combo.pivot_offset = Vector2(0, combo.size.y / 2.0)
	combo.scale = Vector2(1.3, 1.3)
	_tween_combo = create_tween()
	_tween_combo.tween_property(combo, "scale", Vector2.ONE, 0.2)
	if multiplicador > 1:
		AudioManager.reproducir_sfx("combo", 0.0, 0.9 + 0.15 * multiplicador)

# ------------------------------------------------------------ vida

func _on_vida_cambiada(vida: int, vida_maxima: int) -> void:
	barra_vida.max_value = vida_maxima
	barra_vida.value = vida
	texto_vida.text = "%d/%d" % [vida, vida_maxima]

func _on_jugador_herido(_cantidad: int) -> void:
	# Respuesta visual: la vida parpadea en rojo y tiembla.
	if _tween_vida != null and _tween_vida.is_running():
		_tween_vida.kill()
	caja_vida.position.x = 4.0
	_tween_vida = create_tween()
	for i in range(3):
		_tween_vida.tween_property(caja_vida, "modulate", Color(1, 0.2, 0.2), 0.06)
		_tween_vida.parallel().tween_property(caja_vida, "position:x", 6.0 if i % 2 == 0 else 2.0, 0.06)
		_tween_vida.tween_property(caja_vida, "modulate", Color.WHITE, 0.06)
	_tween_vida.tween_property(caja_vida, "position:x", 4.0, 0.05)

# ------------------------------------------------------------ oleadas

func _on_oleada_iniciada(numero: int, total: int, nombre: String) -> void:
	oleada.text = "Oleada %d/%d" % [numero, total]
	mostrar_anuncio("Oleada %d" % numero, nombre)

func _on_oleada_completada(numero: int, bonus: int) -> void:
	mostrar_anuncio("¡Oleada %d superada!" % numero, "+%d puntos" % bonus)

func _on_enemigos_restantes(cantidad: int) -> void:
	enemigos.text = "Enemigos: %d" % cantidad

func _on_tiempo_cambiado(segundos: int) -> void:
	tiempo.text = "Tiempo %02d:%02d" % [segundos / 60, segundos % 60]

func _on_jefe_aparecio(jefe: EnemigoBase) -> void:
	caja_jefe.visible = true
	nombre_jefe.text = jefe.nombre_enemigo
	barra_jefe.max_value = jefe.vida_maxima
	barra_jefe.value = jefe.vida_maxima
	jefe.vida_cambiada.connect(_on_vida_jefe)
	if jefe.has_signal("fase_cambiada"):
		jefe.connect("fase_cambiada", func(_fase: int) -> void:
			nombre_jefe.text = jefe.nombre_enemigo + " (¡furioso!)"
			nombre_jefe.add_theme_color_override("font_color", Color(1, 0.4, 0.35)))
	jefe.murio.connect(func(_e: EnemigoBase) -> void: caja_jefe.hide())
	caja_jefe.modulate.a = 0.0
	create_tween().tween_property(caja_jefe, "modulate:a", 1.0, 0.6)

func _on_vida_jefe(vida: int, _vida_maxima: int) -> void:
	# La barra baja con un Tween en vez de saltar.
	create_tween().tween_property(barra_jefe, "value", float(vida), 0.2)

# ------------------------------------------------------------ anuncios

func mostrar_anuncio(texto: String, texto_secundario: String = "", duracion: float = 2.2) -> void:
	anuncio.text = texto
	subtitulo.text = texto_secundario
	if _tween_anuncio != null and _tween_anuncio.is_running():
		_tween_anuncio.kill()
	anuncio.pivot_offset = anuncio.size / 2.0
	anuncio.scale = Vector2(0.6, 0.6)
	_tween_anuncio = create_tween()
	_tween_anuncio.set_parallel(true)
	_tween_anuncio.tween_property(anuncio, "modulate:a", 1.0, 0.25)
	_tween_anuncio.tween_property(subtitulo, "modulate:a", 1.0, 0.25)
	_tween_anuncio.tween_property(anuncio, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)
	_tween_anuncio.chain().tween_interval(duracion)
	_tween_anuncio.chain().tween_property(anuncio, "modulate:a", 0.0, 0.4)
	_tween_anuncio.parallel().tween_property(subtitulo, "modulate:a", 0.0, 0.4)
