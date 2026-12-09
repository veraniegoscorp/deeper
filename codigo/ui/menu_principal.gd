extends Control
## Menú principal: Jugar, Instrucciones, Opciones, Arena 1v1 y Salir.
## Pone la música del menú (AudioManager hace el fundido desde la música anterior).

const ESCENA_ARENA := "res://escenas/arena/arena_menu.tscn"
const FRAMES_SLIME: SpriteFrames = preload("res://assets/enemigos/slime_frames.tres")
const FRAMES_MURCIELAGO: SpriteFrames = preload("res://assets/enemigos/murcielago_frames.tres")
const FRAMES_REY: SpriteFrames = preload("res://assets/enemigos/rey_slime_frames.tres")

@onready var escalador: EscaladorPixel = $EscaladorPixel
@onready var panel_botones: Control = $EscaladorPixel/Centro
@onready var opciones: PanelContainer = %Opciones
@onready var instrucciones: PanelContainer = %Instrucciones
@onready var etiqueta_record: Label = %Record
@onready var boton_jugar: Button = %Jugar

var _decoracion: Array[Dictionary] = []

func _ready() -> void:
	get_tree().paused = false
	AudioManager.reproducir_musica("menu")
	%Jugar.pressed.connect(_on_jugar)
	%Instrucciones_Boton.pressed.connect(_abrir_panel.bind(instrucciones))
	%Opciones_Boton.pressed.connect(_abrir_panel.bind(opciones))
	%Arena.pressed.connect(_on_arena)
	%Salir.pressed.connect(_on_salir)
	opciones.cerrado.connect(_on_panel_cerrado)
	instrucciones.cerrado.connect(_on_panel_cerrado)
	etiqueta_record.text = "Récord: %d" % GameManager.high_score
	_crear_decoracion()
	boton_jugar.grab_focus()

func _process(delta: float) -> void:
	# Enemigos decorativos que cruzan el fondo del menú.
	var ancho := escalador.size.x
	for d in _decoracion:
		var sprite: AnimatedSprite2D = d["sprite"]
		sprite.position.x += d["velocidad"] * delta
		if d["velocidad"] > 0.0 and sprite.position.x > ancho + 40.0:
			sprite.position.x = -40.0
		elif d["velocidad"] < 0.0 and sprite.position.x < -40.0:
			sprite.position.x = ancho + 40.0
		sprite.position.y = escalador.size.y * d["altura"] + sin(Time.get_ticks_msec() / 300.0 + d["fase"]) * d["onda"]

func _crear_decoracion() -> void:
	var datos := [
		[FRAMES_SLIME, "mover", 14.0, 0.86, 0.0, 0.0, 0.1],
		[FRAMES_SLIME, "mover", 18.0, 0.9, 1.0, 0.0, 0.45],
		[FRAMES_REY, "mover", 9.0, 0.82, 2.0, 0.0, 0.75],
		[FRAMES_MURCIELAGO, "volar", -26.0, 0.14, 0.5, 4.0, 0.3],
		[FRAMES_MURCIELAGO, "volar", -20.0, 0.22, 2.5, 5.0, 0.8],
	]
	var capa := Node2D.new()
	capa.name = "Decoracion"
	escalador.add_child(capa)
	escalador.move_child(capa, 0)
	for fila in datos:
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = fila[0]
		sprite.play(fila[1])
		sprite.flip_h = fila[2] < 0.0
		sprite.modulate = Color(1, 1, 1, 0.75)
		capa.add_child(sprite)
		sprite.position.x = escalador.size.x * fila[6]
		_decoracion.append({"sprite": sprite, "velocidad": fila[2], "altura": fila[3], "fase": fila[4],
			"onda": fila[5]})

func _on_jugar() -> void:
	AudioManager.reproducir_sfx("clic")
	GameManager.jugar()

func _on_arena() -> void:
	AudioManager.reproducir_sfx("clic")
	AudioManager.detener_musica(0.6)
	GameManager.cambiar_escena(ESCENA_ARENA)

func _on_salir() -> void:
	AudioManager.reproducir_sfx("clic")
	GameManager.salir_del_juego()

func _abrir_panel(panel: PanelContainer) -> void:
	AudioManager.reproducir_sfx("clic")
	panel_botones.hide()
	panel.abrir()

func _on_panel_cerrado() -> void:
	panel_botones.show()
	boton_jugar.grab_focus()
