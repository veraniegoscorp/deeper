extends CharacterBody2D

const ARROW_SCENE: PackedScene = preload("res://personajes/little_knight/arrow_projectile.tscn")

@export var speed: float = 200.0
@export_range(0.0, 10.0, 0.1) var mining_camera_shake_strength: float = 1.5
@export_range(0.01, 1.0, 0.01) var mining_camera_shake_duration: float = 0.12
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
var attack_cooldown: float = 0.0
var aim_direction: Vector2 = Vector2.RIGHT
var melee_swing_active: bool = false
var melee_swing_tween: Tween
var pickaxe_swing_active: bool = false
var pickaxe_angular_speed: float = 0.0
var mineral_next_hit_time: Dictionary = {}
var hit_targets: Dictionary = {}
var camera_shake_tween: Tween
var camera_base_offset: Vector2

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var player_camera: Camera2D = $Camera2D
@onready var health_bar: TextureProgressBar = $health/TextureProgressBar
@onready var energy_bar: TextureProgressBar = $energy/TextureProgressBar2
@onready var weapon_pivot: Node2D = $baseDireccion/pivoteAnimacion
@onready var weapon_sprite: Sprite2D = $baseDireccion/pivoteAnimacion/WeaponSprite
@onready var weapon_hitbox: Area2D = $baseDireccion/pivoteAnimacion/Area2D
@onready var weapon_hitbox_shape: CollisionShape2D = $baseDireccion/pivoteAnimacion/Area2D/CollisionShape2D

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
	weapon_sprite.visible = false
	weapon_hitbox.monitoring = false
	weapon_hitbox_shape.disabled = true
	camera_base_offset = player_camera.offset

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
	if equipped_item_name != item_name:
		_cancel_melee_swing()
		mineral_next_hit_time.clear()
	equipped_item_name = item_name
	equipped_item_data = item_data.duplicate()
	var item_category := str(equipped_item_data.get("itemcategory", ""))
	var is_weapon := item_category in ["melee", "range", "picaxe"]
	weapon_sprite.visible = is_weapon
	weapon_sprite.texture = null
	if item_category == "picaxe":
		weapon_hitbox.set_deferred("monitoring", true)
		weapon_hitbox_shape.set_deferred("disabled", false)
	if not is_weapon:
		return

	var icon_path := str(equipped_item_data.get("icon_path", ""))
	if icon_path.is_empty():
		printerr("El arma '", item_name, "' no tiene icon_path.")
		return
	var texture := load(icon_path) as Texture2D
	if texture == null:
		printerr("No se pudo cargar el sprite del arma '", item_name, "' desde: ", icon_path)
		return
	weapon_sprite.texture = texture
	weapon_sprite.position = Vector2.ZERO if item_category == "range" else Vector2(17, 0)
	weapon_sprite.rotation = PI / 4.0

func _physics_process(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	pickaxe_swing_active = (
		str(equipped_item_data.get("itemcategory", "")) == "picaxe"
		and PlayerInventory.held_item == null
		and not _is_inventory_open()
		and absf(pickaxe_angular_speed) >= float(equipped_item_data.get("mining_swing_speed", 2.5))
	)
	if pickaxe_swing_active:
		for target in weapon_hitbox.get_overlapping_bodies():
			_damage_mineable_target(target)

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

func _process(delta: float) -> void:
	var previous_rotation := weapon_pivot.rotation
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length_squared() > 0.0:
		aim_direction = to_mouse.normalized()
		if not melee_swing_active:
			weapon_pivot.rotation = aim_direction.angle()
	pickaxe_angular_speed = (
		wrapf(weapon_pivot.rotation - previous_rotation, -PI, PI) / delta
		if delta > 0.0 else 0.0
	)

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
		if _is_dialogue_active():
			return
		if not _is_inventory_open():
			var nearby_interactable: Node2D
			var nearest_distance := INF
			for interactable in get_tree().get_nodes_in_group("dialogue_interactable"):
				if not interactable.has_method("can_interact") or not interactable.can_interact(self):
					continue
				var distance := global_position.distance_squared_to(interactable.global_position)
				if distance < nearest_distance:
					nearest_distance = distance
					nearby_interactable = interactable
			if nearby_interactable != null:
				nearby_interactable.call("interact")
				get_viewport().set_input_as_handled()
				return
		if $pickupzone.items_in_range.is_empty():
			return
			
		var pickup_key = $pickupzone.items_in_range.keys()[0]
		var pickup_item = $pickupzone.items_in_range[pickup_key]
		pickup_item.pick_up_item(self)
		$pickupzone.items_in_range.erase(pickup_key)

func _is_dialogue_active() -> bool:
	return get_tree().get_first_node_in_group("dialogue_balloon") != null

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if PlayerInventory.held_item != null or _is_inventory_open():
		return
	attack_with_equipped_weapon()

func _is_inventory_open() -> bool:
	var user_interface := get_tree().get_first_node_in_group("user_interface")
	if user_interface == null:
		return false
	var inventory_ui := user_interface.get_node_or_null("inventory") as CanvasItem
	return inventory_ui != null and inventory_ui.visible

func attack_with_equipped_weapon() -> void:
	if attack_cooldown > 0.0:
		return

	var item_category := str(equipped_item_data.get("itemcategory", ""))
	if item_category != "melee" and item_category != "range":
		return

	attack_cooldown = maxf(0.1, float(equipped_item_data.get("attack_speed", 1.0)))
	if item_category == "melee":
		_start_melee_swing()
	else:
		_fire_arrow()

func _start_melee_swing() -> void:
	melee_swing_active = true
	hit_targets.clear()
	var aim_angle := aim_direction.angle()
	weapon_pivot.rotation = aim_angle - 1.45
	weapon_hitbox.set_deferred("monitoring", true)
	weapon_hitbox_shape.set_deferred("disabled", false)

	melee_swing_tween = create_tween()
	melee_swing_tween.tween_property(weapon_pivot, "rotation", aim_angle + 1.45, 0.28)
	melee_swing_tween.tween_callback(_finish_melee_swing)

func _finish_melee_swing() -> void:
	weapon_hitbox.set_deferred("monitoring", false)
	weapon_hitbox_shape.set_deferred("disabled", true)
	melee_swing_active = false
	melee_swing_tween = null
	weapon_pivot.rotation = aim_direction.angle()

func _cancel_melee_swing() -> void:
	if melee_swing_tween != null and melee_swing_tween.is_running():
		melee_swing_tween.kill()
	melee_swing_tween = null
	melee_swing_active = false
	pickaxe_swing_active = false
	pickaxe_angular_speed = 0.0
	weapon_hitbox.set_deferred("monitoring", false)
	weapon_hitbox_shape.set_deferred("disabled", true)

func _fire_arrow() -> void:
	var projectile := ARROW_SCENE.instantiate() as Area2D
	if projectile == null:
		printerr("No se pudo crear el proyectil del arco.")
		return
	projectile.set("direction", aim_direction)
	projectile.set("damage", int(equipped_item_data.get("damage", 0)))
	projectile.set("shooter", self)

	var scene := get_tree().current_scene
	if scene == null:
		projectile.free()
		printerr("No se puede disparar una flecha sin una escena activa.")
		return
	scene.add_child(projectile)
	projectile.global_position = global_position + aim_direction * 26.0

func _on_weapon_body_entered(body: Node2D) -> void:
	_damage_weapon_target(body)

func _on_weapon_area_entered(area: Area2D) -> void:
	_damage_weapon_target(area)

func _damage_weapon_target(target: Node) -> void:
	if target == self or target.is_in_group("player"):
		return
	var item_category := str(equipped_item_data.get("itemcategory", ""))
	if target.is_in_group("mineable"):
		if item_category == "picaxe" and pickaxe_swing_active:
			_damage_mineable_target(target)
		return
	if item_category != "melee" or not melee_swing_active:
		return
	if not target.has_method("take_damage"):
		return

	var target_id := target.get_instance_id()
	if hit_targets.has(target_id):
		return
	hit_targets[target_id] = true
	target.call("take_damage", int(equipped_item_data.get("damage", 0)))

func _damage_mineable_target(target: Node) -> void:
	if not target.is_in_group("mineable") or not target.has_method("take_damage"):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var target_id := target.get_instance_id()
	if now < float(mineral_next_hit_time.get(target_id, 0.0)):
		return
	mineral_next_hit_time[target_id] = now + maxf(0.1, float(equipped_item_data.get("attack_speed", 0.75)))
	target.call("take_damage", int(equipped_item_data.get("damage", 0)))
	_shake_camera_on_mining_hit()

func _shake_camera_on_mining_hit() -> void:
	if mining_camera_shake_strength <= 0.0 or mining_camera_shake_duration <= 0.0:
		return
	if camera_shake_tween != null and camera_shake_tween.is_running():
		camera_shake_tween.kill()
	player_camera.offset = camera_base_offset
	var shake_duration := mining_camera_shake_duration / 3.0
	camera_shake_tween = create_tween()
	for _step in range(2):
		var shake_offset := Vector2(
			randf_range(-mining_camera_shake_strength, mining_camera_shake_strength),
			randf_range(-mining_camera_shake_strength, mining_camera_shake_strength)
		)
		camera_shake_tween.tween_property(player_camera, "offset", camera_base_offset + shake_offset, shake_duration)
	camera_shake_tween.tween_property(player_camera, "offset", camera_base_offset, shake_duration)
