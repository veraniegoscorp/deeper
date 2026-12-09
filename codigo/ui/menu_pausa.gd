extends CanvasLayer
## Menú de pausa. Esc pausa con get_tree().paused = true y vuelve a quitar la pausa.
## Este nodo tiene process_mode = ALWAYS para seguir recibiendo input mientras el árbol está pausado;
## el jugador, los enemigos y los timers del juego se detienen (process_mode heredado/pausable).

@onready var oscurecer: ColorRect = $Oscurecer
@onready var escalador: Control = $EscaladorPixel
@onready var panel_principal: Control = %PanelPausa
@onready var opciones: PanelContainer = %Opciones
@onready var instrucciones: PanelContainer = %Instrucciones

## El juego desactiva la pausa en Game Over / Victoria.
var permitir_pausa: bool = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mostrar(false)
	%Continuar.pressed.connect(reanudar)
	%Opciones_Boton.pressed.connect(_abrir_panel.bind(opciones))
	%Instrucciones_Boton.pressed.connect(_abrir_panel.bind(instrucciones))
	%Menu.pressed.connect(_on_menu)
	%Salir.pressed.connect(_on_salir)
	opciones.cerrado.connect(_on_panel_cerrado)
	instrucciones.cerrado.connect(_on_panel_cerrado)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pausa"):
		return
	# Si hay un subpanel abierto, él mismo se cierra con Esc (opciones.gd / instrucciones.gd).
	if opciones.visible or instrucciones.visible:
		return
	get_viewport().set_input_as_handled()
	if get_tree().paused:
		reanudar()
	elif permitir_pausa:
		pausar()

func pausar() -> void:
	get_tree().paused = true
	AudioManager.reproducir_sfx("clic")
	_mostrar(true)
	%Continuar.grab_focus()

func reanudar() -> void:
	AudioManager.reproducir_sfx("clic")
	_mostrar(false)
	get_tree().paused = false

func _mostrar(visible_pausa: bool) -> void:
	oscurecer.visible = visible_pausa
	escalador.visible = visible_pausa
	panel_principal.visible = true
	opciones.visible = false
	instrucciones.visible = false

func _abrir_panel(panel: PanelContainer) -> void:
	AudioManager.reproducir_sfx("clic")
	panel_principal.hide()
	panel.abrir()

func _on_panel_cerrado() -> void:
	panel_principal.show()
	%Continuar.grab_focus()

func _on_menu() -> void:
	AudioManager.reproducir_sfx("clic")
	GameManager.guardar_record()
	GameManager.ir_al_menu()

func _on_salir() -> void:
	AudioManager.reproducir_sfx("clic")
	GameManager.salir_del_juego()
