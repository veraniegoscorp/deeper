extends Area2D

@export_file("*.dialogue") var dialogue_file: String
@export var start_cue: String = ""

var dialogue_resource: DialogueResource
var nearby_players: Array[Node2D] = []

@onready var interaction_prompt: Label = $InteractionPrompt

func _ready() -> void:
	add_to_group("dialogue_interactable")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	interaction_prompt.hide()

	if dialogue_file.is_empty():
		printerr("Asigna un archivo .dialogue al interlocutor '", name, "'.")
		return
	dialogue_resource = _compile_dialogue_file()

func _compile_dialogue_file() -> DialogueResource:
	if not FileAccess.file_exists(dialogue_file):
		printerr("No existe el archivo de diálogo: ", dialogue_file)
		return null
	var file := FileAccess.open(dialogue_file, FileAccess.READ)
	if file == null:
		printerr("No se pudo abrir el diálogo: ", dialogue_file)
		return null

	var result := DMCompiler.compile_string(file.get_as_text(), dialogue_file)
	if not result.errors.is_empty():
		for error: DMError in result.errors:
			printerr(
				"Error en ", dialogue_file, ":", error.line_number + 1,
				": ", DMConstants.get_error_message(error.error)
			)
		return null

	var resource := DialogueResource.new()
	resource.using_states = result.using_states
	resource.cues = result.cues
	resource.first_cue = result.first_cue
	resource.character_names = result.character_names
	resource.lines = result.lines
	return resource

func can_interact(player: Node2D) -> bool:
	return is_instance_valid(dialogue_resource) and nearby_players.has(player)

func interact() -> void:
	if not is_instance_valid(dialogue_resource):
		return
	if not Engine.has_singleton("DialogueManager"):
		printerr("Dialogue Manager no está habilitado en el proyecto.")
		return

	var dialogue_manager: Node = Engine.get_singleton("DialogueManager")
	var balloon: Node = dialogue_manager.call("show_dialogue_balloon", dialogue_resource, start_cue)
	balloon.add_to_group("dialogue_balloon")

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not nearby_players.has(body):
		nearby_players.append(body)
		interaction_prompt.show()

func _on_body_exited(body: Node2D) -> void:
	nearby_players.erase(body)
	if nearby_players.is_empty():
		interaction_prompt.hide()
