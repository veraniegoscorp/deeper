extends CharacterBody2D

@export var speed: float = 200.0
@export var max_health: int = 100
@export var max_energy: int = 100:
	set(value):
		max_energy = maxi(0, value)
		energy = mini(energy, max_energy)
		if is_node_ready():
			energy_bar.max_value = max_energy
			update_energy_bar()

var health: int = 100:
	set(value):
		health = clampi(value, 0, max_health)
		if is_node_ready():
			update_health_bar()

var energy: int = 100:
	set(value):
		energy = clampi(value, 0, maxi(0, max_energy))
		if is_node_ready():
			update_energy_bar()

var equipped_item_name: String = ""
var equipped_item_data: Dictionary = {}

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var health_bar: TextureProgressBar = $health/TextureProgressBar
@onready var energy_bar: TextureProgressBar = $energy/TextureProgressBar2

# Guarda la última dirección de movimiento (por defecto hacia abajo)
var last_direction: Vector2 = Vector2.DOWN

func _ready() -> void:
	add_to_group("player")
	health = clampi(health, 0, max_health) 
	energy = clampi(energy, 0, max_energy)
	
	# Configuramos los valores máximos de ambas barras
	health_bar.max_value = max_health
	energy_bar.max_value = max_energy
	
	# Actualizamos ambas barras al iniciar
	update_health_bar()
	update_energy_bar()

func update_health_bar() -> void:
	health_bar.value = health

func update_energy_bar() -> void:
	energy_bar.value = energy

func take_damage(amount: int) -> void:
	if amount <= 0:
		return
	health -= amount

func consume_energy(amount: int) -> void:
	if amount <= 0:
		return
	energy = maxi(0, energy - amount)

func apply_consumable(item_data: Dictionary) -> bool:
	var previous_health := health
	var previous_energy := energy
	
	health = clampi(health + int(item_data.get("addhealth", 0)), 0, max_health)
	energy = clampi(energy + int(item_data.get("addenergy", 0)), 0, max_energy)
	
	return health > previous_health or energy > previous_energy

func equip_item(item_name: String, item_data: Dictionary) -> void:
	equipped_item_name = item_name
	equipped_item_data = item_data.duplicate()

func _physics_process(_delta: float) -> void:
	var input_vector := Vector2.ZERO
	input_vector.x = Input.get_action_strength("right") - Input.get_action_strength("left")
	input_vector.y = Input.get_action_strength("down") - Input.get_action_strength("up")
	input_vector = input_vector.normalized()

	if input_vector != Vector2.ZERO:
		velocity = input_vector * speed
		last_direction = input_vector 
		play_walk_animation(input_vector)
	else:
		velocity = Vector2.ZERO
		play_idle_animation(last_direction)

	move_and_slide()

func play_walk_animation(dir: Vector2) -> void:
	update_animation_and_flip("walk", dir)

func play_idle_animation(dir: Vector2) -> void:
	var _anim_prefix = "idle"
	
	var is_left = dir.x < -0.2
	var is_right = dir.x > 0.2
	var is_up = dir.y < -0.2
	var is_down = dir.y > 0.2

	if is_left:
		animated_sprite.flip_h = true
	elif is_right:
		animated_sprite.flip_h = false

	if is_up and (is_left or is_right):
		animated_sprite.play("idle_diagonal_top-right")
	elif is_down and (is_left or is_right):
		animated_sprite.play("idle_diagonal_bottom-right")
	elif is_up:
		animated_sprite.play("idle_up")
	elif is_down:
		animated_sprite.play("idle_down")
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
	if event.is_action_pressed("pickup"):
		if PlayerInventory.held_item != null:
			return
		if $pickupzone.items_in_range.is_empty():
			return
			
		var pickup_key = $pickupzone.items_in_range.keys()[0]
		var pickup_item = $pickupzone.items_in_range[pickup_key]
		pickup_item.pick_up_item(self)
		$pickupzone.items_in_range.erase(pickup_key)
