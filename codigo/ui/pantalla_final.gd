extends Control
## Pantalla de Game Over o de Victoria (misma lógica, distinto texto y sonido).
## Muestra el resumen guardado en GameManager.ultimo_resultado y permite reintentar o volver al menú.

@export var es_victoria: bool = false

@onready var titulo: Label = %Titulo
@onready var mensaje: Label = %Mensaje
@onready var puntaje: Label = %Puntaje
@onready var record: Label = %Record
@onready var nuevo_record: Label = %NuevoRecord
@onready var detalles: Label = %Detalles

func _ready() -> void:
	get_tree().paused = false
	var datos := GameManager.ultimo_resultado
	if es_victoria:
		titulo.text = "¡VICTORIA!"
		mensaje.text = "El Rey Slime ha caído."
		AudioManager.reproducir_sfx("victoria", 0.0)
	else:
		titulo.text = "GAME OVER"
		mensaje.text = "Los monstruos te superaron..."
		AudioManager.reproducir_sfx("derrota", 0.0)
	# Música del menú con fundido después del jingle.
	AudioManager.detener_musica(0.4)
	# Timer hijo: si el jugador sale antes, se libera con la escena y no cambia la música del juego.
	var espera := Timer.new()
	espera.one_shot = true
	espera.wait_time = 1.6
	espera.autostart = true
	espera.timeout.connect(AudioManager.reproducir_musica.bind("menu", 2.0))
	add_child(espera)

	puntaje.text = "Puntaje: %d" % int(datos.get("score", GameManager.score))
	record.text = "Récord: %d" % GameManager.high_score
	nuevo_record.visible = GameManager.nuevo_record
	var segundos := int(datos.get("tiempo", 0))
	detalles.text = "Oleada %d de %d   Enemigos: %d   Tiempo: %02d:%02d" % [
		int(datos.get("oleada", 0)), int(datos.get("total_oleadas", 5)), int(datos.get("enemigos", 0)),
		segundos / 60, segundos % 60]

	%Reintentar.pressed.connect(_on_reintentar)
	%Menu.pressed.connect(_on_menu)
	%Reintentar.grab_focus()
	_animar_entrada()

func _animar_entrada() -> void:
	titulo.pivot_offset = titulo.size / 2.0
	titulo.scale = Vector2(0.4, 0.4)
	var tween := create_tween()
	tween.tween_property(titulo, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if nuevo_record.visible:
		var parpadeo := create_tween().set_loops()
		parpadeo.tween_property(nuevo_record, "modulate:a", 0.3, 0.4)
		parpadeo.tween_property(nuevo_record, "modulate:a", 1.0, 0.4)

func _on_reintentar() -> void:
	AudioManager.reproducir_sfx("clic")
	GameManager.jugar()

func _on_menu() -> void:
	AudioManager.reproducir_sfx("clic")
	GameManager.ir_al_menu()
