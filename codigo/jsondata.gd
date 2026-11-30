extends Node

var item_data: Dictionary

func _ready() -> void:
	item_data = loadData("res://data/itemdata.json")
	item_data.merge(loadData("res://data/mineralsData.json"))
	item_data.merge(loadData("res://data/arenaItems.json"))

func loadData(file_path: String) -> Dictionary:
	# 1. Comprobar si el archivo existe
	if not FileAccess.file_exists(file_path):
		printerr("El archivo no existe en la ruta: ", file_path)
		return {}

	# 2. Abrir el archivo
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		printerr("Error al abrir el archivo: ", file_path)
		return {}

	# 3. Leer el contenido del archivo como texto
	var json_text = file.get_as_text()
	file.close() # Cierra el archivo adecuadamente

	# 4. Parsear el texto JSON a un Diccionario
	var json_data = JSON.parse_string(json_text)
	if json_data == null:
		printerr("Error al parsear el JSON en: ", file_path)
		return {}

	return json_data
