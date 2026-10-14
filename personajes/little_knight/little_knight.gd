extends CharacterBody2D

@export var speed: float = 200.0
@export var max_health: float = 100.0
@export var max_energy: float = 100.0
var health: float = 100.0
var energy: float = 100.0
var equipped_item_name: String = ""
var equipped_item_data: Dictionary = {}
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

# Guarda la última dirección de movimiento (por defecto hacia abajo)
var last_direction: Vector2 = Vector2.DOWN

func _ready() -> void:
	add_to_group("player")
	health = clampf(health, 0.0, max_health)
	energy = clampf(energy, 0.0, max_energy)

func apply_consumable(item_data: Dictionary) -> bool:
	var previous_health := health
	var previous_energy := energy
	health = clampf(health + float(item_data.get("addhealth", 0)), 0.0, max_health)
	energy = clampf(energy + float(item_data.get("addenergy", 0)), 0.0, max_energy)
	return health > previous_health or energy > previous_energy

func take_damage(amount: float) -> void:
	health = clampf(health - maxf(amount, 0.0), 0.0, max_health)

func equip_item(item_name: String, item_data: Dictionary) -> void:
	equipped_item_name = item_name
	equipped_item_data = item_data.duplicate()

func _physics_process(_delta: float) -> void:
	# 1. Obtener la entrada del jugador (teclas de flechas o WASD)
	var input_vector := Vector2.ZERO
	input_vector.x = Input.get_action_strength("right") - Input.get_action_strength("left")
	input_vector.y = Input.get_action_strength("down") - Input.get_action_strength("up")
	input_vector = input_vector.normalized()

	# 2. Mover al personaje
	if input_vector != Vector2.ZERO:
		velocity = input_vector * speed
		last_direction = input_vector # Guardar la última dirección para el estado Idle
		play_walk_animation(input_vector)
	else:
		velocity = Vector2.ZERO
		play_idle_animation(last_direction)

	move_and_slide()

# Función para reproducir las animaciones de CAMINAR (puedes ajustar los nombres si tienes animaciones walk_...)
func play_walk_animation(dir: Vector2) -> void:
	# Mantenemos la lógica de direcciones
	update_animation_and_flip("walk", dir)

# Función para reproducir las animaciones IDLE basadas en tus nombres de la imagen
func play_idle_animation(dir: Vector2) -> void:
	var _anim_prefix = "idle"
	
	# Determinar si apunta hacia la izquierda o derecha
	var is_left = dir.x < -0.2
	var is_right = dir.x > 0.2
	var is_up = dir.y < -0.2
	var is_down = dir.y > 0.2

	# Invertir el sprite horizontalmente si va a la izquierda
	if is_left:
		animated_sprite.flip_h = true
	elif is_right:
		animated_sprite.flip_h = false

	# 1. Diagonales superiores
	if is_up and (is_left or is_right):
		animated_sprite.play("idle_diagonal_top-right")
	# 2. Diagonales inferiores
	elif is_down and (is_left or is_right):
		animated_sprite.play("idle_diagonal_bottom-right")
	# 3. Arriba
	elif is_up:
		animated_sprite.play("idle_up")
	# 4. Abajo
	elif is_down:
		animated_sprite.play("idle_down")
	# 5. Derecha / Izquierda
	elif is_left or is_right:
		animated_sprite.play("idle_right")

func update_animation_and_flip(prefix: String, dir: Vector2) -> void:
	var is_left = dir.x < -0.2
	var is_right = dir.x > 0.2
	var is_up = dir.y < -0.2
	var is_down = dir.y > 0.2
	var animation_name: String

	if is_up and (is_left or is_right):
		animation_name = prefix + "_diagonal_top-right"
		animated_sprite.flip_h = is_left
	elif is_down and (is_left or is_right):
		animation_name = prefix + "_diagonal_bottom-right"
		animated_sprite.flip_h = is_left
	elif is_up:
		animation_name = prefix + "_up"
		animated_sprite.flip_h = false
	elif is_down:
		animation_name = prefix + "_down"
		animated_sprite.flip_h = false
	elif is_left:
		animation_name = prefix + "_left"
		animated_sprite.flip_h = false
	else:
		animation_name = prefix + "_right"
		animated_sprite.flip_h = false

	if animated_sprite.sprite_frames.has_animation(animation_name):
		animated_sprite.play(animation_name)
	elif is_left and animated_sprite.sprite_frames.has_animation(prefix + "_right"):
		animated_sprite.flip_h = true
		animated_sprite.play(prefix + "_right")

func _input(event: InputEvent) -> void:
	# Asegúrate de que la acción en tu Input Map se llame "pickup" (o cámbiala por la que uses para la F)
	if event.is_action_pressed("pickup"):
		if PlayerInventory.held_item != null:
			return
		# Verificamos si hay items en el diccionario del pickupzone
		if $pickupzone.items_in_range.is_empty():
			return
			
		# Obtenemos el primer ítem que esté en el rango
		var pickup_key = $pickupzone.items_in_range.keys()[0]
		var pickup_item = $pickupzone.items_in_range[pickup_key]
		# Activamos el ítem pasándole el jugador (self)
		pickup_item.pick_up_item(self)
		# Lo borramos del diccionario para que no se vuelva a interactuar con él
		$pickupzone.items_in_range.erase(pickup_key)
