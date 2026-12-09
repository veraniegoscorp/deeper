extends PanelContainer
## Panel de opciones reutilizable (menú principal y menú de pausa).
## Cada HSlider controla el volumen de un bus con AudioServer.set_bus_volume_db (a través de AudioManager),
## y AudioManager guarda los valores en user://opciones.cfg.

signal cerrado

@onready var slider_musica: HSlider = %SliderMusica
@onready var slider_sfx: HSlider = %SliderSFX
@onready var valor_musica: Label = %ValorMusica
@onready var valor_sfx: Label = %ValorSFX
@onready var pantalla_completa: CheckButton = %PantallaCompleta
@onready var boton_volver: Button = %Volver

func _ready() -> void:
	# Se fijan los valores guardados ANTES de conectar, para no guardar de nuevo al abrir.
	slider_musica.value = AudioManager.obtener_volumen_bus(AudioManager.BUS_MUSICA)
	slider_sfx.value = AudioManager.obtener_volumen_bus(AudioManager.BUS_SFX)
	pantalla_completa.button_pressed = GameManager.es_pantalla_completa()
	_actualizar_textos()
	slider_musica.value_changed.connect(_on_musica_cambiada)
	slider_sfx.value_changed.connect(_on_sfx_cambiado)
	pantalla_completa.toggled.connect(_on_pantalla_completa)
	boton_volver.pressed.connect(cerrar)
	visibility_changed.connect(_on_visibilidad)

func abrir() -> void:
	show()
	pantalla_completa.set_pressed_no_signal(GameManager.es_pantalla_completa())
	slider_musica.grab_focus()

func cerrar() -> void:
	AudioManager.reproducir_sfx("clic")
	hide()
	cerrado.emit()

func _on_musica_cambiada(valor: float) -> void:
	AudioManager.fijar_volumen_bus(AudioManager.BUS_MUSICA, valor)
	_actualizar_textos()

func _on_sfx_cambiado(valor: float) -> void:
	AudioManager.fijar_volumen_bus(AudioManager.BUS_SFX, valor)
	# Sonido de muestra para escuchar el nuevo volumen de los efectos.
	AudioManager.reproducir_sfx("moneda", 0.0)
	_actualizar_textos()

func _on_pantalla_completa(activa: bool) -> void:
	GameManager.fijar_pantalla_completa(activa)

func _on_visibilidad() -> void:
	if visible:
		_actualizar_textos()

func _actualizar_textos() -> void:
	valor_musica.text = "%d%%" % roundi(slider_musica.value * 100.0)
	valor_sfx.text = "%d%%" % roundi(slider_sfx.value * 100.0)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pausa"):
		get_viewport().set_input_as_handled()
		cerrar()
