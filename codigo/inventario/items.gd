extends Node2D 

@onready var texture_rect = $TextureRect
@onready var label = $Label

var item_name: String = "":
	set(value):
		item_name = value
		if is_node_ready():
			update_item_display()

var item_quantity: int = 1:
	set(value):
		item_quantity = value
		if is_node_ready():
			label.text = str(item_quantity)

func _ready() -> void:
	if not item_name.is_empty():
		update_item_display()
	label.text = str(item_quantity)

func update_item_display() -> void:
	if not Jsondata.item_data.has(item_name):
		printerr("No hay datos JSON para el objeto del inventario: ", item_name)
		texture_rect.texture = null
		label.visible = false
		return

	var item_data: Dictionary = Jsondata.item_data[item_name]
	var icon_path: String = str(item_data.get("icon_path", ""))
	var icon: Texture2D = load(icon_path) if not icon_path.is_empty() else null
	if icon == null:
		printerr("No se pudo cargar el icono del objeto '", item_name, "' desde: ", icon_path)
	texture_rect.texture = icon
	label.visible = int(item_data.get("stacksize", 1)) > 1

func add_item_quantity(amount_to_add: int) -> void:
	item_quantity += amount_to_add

func decrease_item_quantity(amount_to_remove: int) -> void:
	item_quantity -= amount_to_remove
