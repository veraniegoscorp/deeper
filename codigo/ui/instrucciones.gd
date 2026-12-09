extends PanelContainer
## Panel de instrucciones reutilizable (menú principal y menú de pausa).

signal cerrado

func _ready() -> void:
	%Volver.pressed.connect(cerrar)

func abrir() -> void:
	show()
	%Volver.grab_focus()

func cerrar() -> void:
	AudioManager.reproducir_sfx("clic")
	hide()
	cerrado.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pausa"):
		get_viewport().set_input_as_handled()
		cerrar()
