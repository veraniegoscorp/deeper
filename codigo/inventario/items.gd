extends Node2D 

@onready var texture_rect = $TextureRect
@onready var label = $Label

var item_name: String = "":
	set(value):
		item_name = value
		
		# Como este valor se asigna antes de que el objeto aparezca en pantalla,
		# esperamos a que esté listo para evitar que $TextureRect devuelva null.
		if not is_node_ready():
			await ready
			
		# Cargar la textura desde la ruta dinámica
		texture_rect.texture = load("res://assets/menu assets/spell_book/icons/" + item_name + ".png")
		
		# Leer el JSON para decidir si ocultamos el texto (si no es apilable)
		var stack_size = int(Jsondata.item_data[item_name]["stacksize"])
		label.visible = stack_size > 1

var item_quantity: int = 1:
	set(value):
		item_quantity = value
		
		if not is_node_ready():
			await ready
			
		# Actualizar el texto del label
		label.text = str(item_quantity)

# Las funciones de sumar y restar ya no necesitan actualizar el label manualmente,
# porque al modificar "item_quantity", el setter de arriba se activa automáticamente.
func add_item_quantity(amount_to_add: int) -> void:
	item_quantity += amount_to_add

func decrease_item_quantity(amount_to_remove: int) -> void:
	item_quantity -= amount_to_remove
