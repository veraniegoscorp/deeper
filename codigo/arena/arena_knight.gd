class_name ArenaKnight
extends "res://personajes/little_knight/little_knight.gd"
## Little Knight para la arena 1v1.
##
## Autoridad repartida:
## - El dueño (peer que lo controla) manda posición, apuntado y animación, y decide cuándo atacar.
## - El servidor es dueño de la vida, la energía, las mejoras y de todos los impactos.
## El modo práctica usa OfflineMultiplayerPeer: ahí este peer es dueño y servidor a la vez.

signal died(peer_id: int, killer_peer_id: int)
signal stats_changed

const STATE_SEND_INTERVAL := 1.0 / 30.0
const STATS_SEND_INTERVAL := 0.25
const ARENA_COLLIDER_RADIUS := 7.0
const HIT_INVULNERABILITY := 0.2
const KNOCKBACK_STRENGTH := 230.0
const PLAYER_TINTS: Array[Color] = [Color(1, 1, 1), Color(0.65, 0.8, 1.3)]
const MAX_SPEED_MULTIPLIER := 1.8
const MAX_ATTACK_SPEED_MULTIPLIER := 2.2
const MAX_DAMAGE_BONUS := 12
const DASH_SPEED := 430.0
const DASH_DURATION := 0.16
const DASH_GHOST_INTERVAL := 0.03
const FLOATING_TEXT_FONT: Font = preload("res://fonts/FantasyRPGtext (size 12).ttf")
## Tamaño en píxeles de mundo de cualquier arma en la mano.
const WEAPON_WORLD_SIZE := 17.0

var arena: ArenaGame
var peer_id: int = 1
var player_index: int = 0
var is_alive: bool = true
## true cuando todos los peers tienen el nodo: antes de eso no se mandan RPCs.
var sync_enabled: bool = false
var controls_enabled: bool = false

var speed_multiplier: float = 1.0
var attack_speed_multiplier: float = 1.0
var damage_bonus: int = 0
var energy_regen_per_second: float = 14.0

var _target_position: Vector2
var _state_timer: float = 0.0
var _stats_timer: float = 0.0
var _stats_dirty: bool = false
var _energy_accumulator: float = 0.0
var _invulnerable_time: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _overhead_health: ColorRect
var _overhead_energy: ColorRect
var _dash_time: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_direction: Vector2 = Vector2.ZERO
var _dash_effect_time: float = 0.0
var _dash_ghost_timer: float = 0.0
var _bot_direction: Vector2 = Vector2.ZERO
var _bot_timer: float = 0.0

func _ready() -> void:
	super()
	add_to_group("arena_knight")
	if not is_multiplayer_authority():
		# userinterface busca el primer nodo del grupo "player": debe ser el caballero local.
		remove_from_group("player")
	player_camera.enabled = false
	$health.visible = false
	$energy.visible = false
	$pickupzone.monitoring = false

	var collider := CircleShape2D.new()
	collider.radius = ARENA_COLLIDER_RADIUS
	$CollisionShape2D.shape = collider
	$CollisionShape2D.position = Vector2(0, 9)

	animated_sprite.modulate = PLAYER_TINTS[player_index % PLAYER_TINTS.size()]
	_target_position = position
	_build_overhead_bars()
	_refresh_overhead()

func _sender_is_server() -> bool:
	var sender := multiplayer.get_remote_sender_id()
	return sender == 1 or (sender == 0 and multiplayer.is_server())

func _can_send() -> bool:
	return sync_enabled and is_inside_tree() and not multiplayer.get_peers().is_empty()

func is_local() -> bool:
	return is_multiplayer_authority()

# ------------------------------------------------------------ bucle

func _physics_process(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	_invulnerable_time = maxf(0.0, _invulnerable_time - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_update_dash_effect(delta)

	if multiplayer.is_server():
		_server_tick(delta)

	if is_multiplayer_authority():
		_authority_movement(delta)
		_state_timer -= delta
		if _state_timer <= 0.0 and _can_send():
			_state_timer = STATE_SEND_INTERVAL
			_rpc_receive_state.rpc(position, weapon_pivot.rotation, animated_sprite.animation, animated_sprite.flip_h)
	else:
		if position.distance_to(_target_position) > 64.0:
			position = _target_position
		else:
			position = position.lerp(_target_position, clampf(delta * 18.0, 0.0, 1.0))

func _process(_delta: float) -> void:
	if not is_multiplayer_authority() or not is_alive or not controls_enabled:
		return
	if ArenaNetwork.debug_bot:
		return
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length_squared() > 0.0:
		aim_direction = to_mouse.normalized()
		if not melee_swing_active:
			weapon_pivot.rotation = aim_direction.angle()

func _authority_movement(delta: float) -> void:
	if _dash_time > 0.0 and is_alive:
		_dash_time -= delta
		velocity = _dash_direction * DASH_SPEED
		play_walk_animation(_dash_direction)
		move_and_slide()
		return
	var input_vector := Vector2.ZERO
	if controls_enabled and is_alive:
		if ArenaNetwork.debug_bot:
			input_vector = _bot_input(delta)
		else:
			input_vector = Input.get_vector("left", "right", "up", "down")
	velocity = input_vector * speed * speed_multiplier + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, 1100.0 * delta)
	if not is_alive:
		return
	if input_vector != Vector2.ZERO:
		last_direction = input_vector
		play_walk_animation(input_vector)
	else:
		play_idle_animation(last_direction)
	move_and_slide()

## Flag de desarrollo "--bot": camina al azar y ataca, para probar con dos instancias.
func _bot_input(delta: float) -> Vector2:
	_bot_timer -= delta
	if _bot_timer <= 0.0:
		_bot_timer = randf_range(0.4, 1.2)
		var directions := [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
		_bot_direction = directions.pick_random()
		aim_direction = Vector2.from_angle(randf() * TAU)
		if not melee_swing_active:
			weapon_pivot.rotation = aim_direction.angle()
		attack_with_equipped_weapon()
	return _bot_direction

# ------------------------------------------------ estado replicado

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_receive_state(new_position: Vector2, pivot_rotation: float, animation_name: StringName, flip: bool) -> void:
	_target_position = new_position
	if not melee_swing_active:
		weapon_pivot.rotation = pivot_rotation
		aim_direction = Vector2.from_angle(pivot_rotation)
	if animated_sprite.animation != animation_name and animated_sprite.sprite_frames.has_animation(animation_name):
		animated_sprite.play(animation_name)
	elif not animated_sprite.is_playing():
		animated_sprite.play()
	animated_sprite.flip_h = flip

func _server_tick(delta: float) -> void:
	if is_alive and energy < max_energy:
		_energy_accumulator += energy_regen_per_second * delta
		if _energy_accumulator >= 1.0:
			var gained := int(_energy_accumulator)
			_energy_accumulator -= gained
			energy += gained
			_stats_dirty = true
	_stats_timer -= delta
	if _stats_dirty and _stats_timer <= 0.0:
		broadcast_stats()

## Servidor: manda vida, energía y mejoras a todos.
func broadcast_stats() -> void:
	if not multiplayer.is_server():
		return
	_stats_dirty = false
	_stats_timer = STATS_SEND_INTERVAL
	stats_changed.emit()
	_refresh_overhead()
	if _can_send():
		_rpc_sync_stats.rpc(health, max_health, energy, max_energy, speed_multiplier, attack_speed_multiplier, damage_bonus)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_sync_stats(new_health: int, new_max_health: int, new_energy: int, new_max_energy: int,
		new_speed_multiplier: float, new_attack_speed_multiplier: float, new_damage_bonus: int) -> void:
	if not _sender_is_server():
		return
	max_health = new_max_health
	health = new_health
	max_energy = new_max_energy
	energy = new_energy
	speed_multiplier = new_speed_multiplier
	attack_speed_multiplier = new_attack_speed_multiplier
	damage_bonus = new_damage_bonus
	stats_changed.emit()
	_refresh_overhead()

# ------------------------------------------------------- equipamiento

func equip_item(item_name: String, item_data: Dictionary) -> void:
	var changed := item_name != equipped_item_name
	super.equip_item(item_name, item_data)
	_disable_idle_hitbox()
	if changed and is_multiplayer_authority() and _can_send():
		_rpc_equip.rpc(item_name)

## En la historia el pico deja la hitbox siempre activa (se mina girándolo).
## En la arena el pico se usa con clic como la espada, así que la hitbox solo vive durante el golpe.
func _disable_idle_hitbox() -> void:
	if not melee_swing_active:
		weapon_hitbox.set_deferred("monitoring", false)
		weapon_hitbox_shape.set_deferred("disabled", true)
	_normalize_weapon_size()

## Los iconos de las armas tienen tamaños distintos (16 px la espada, más el pico):
## se escalan para que todas midan lo mismo en la mano.
func _normalize_weapon_size() -> void:
	var texture := weapon_sprite.texture
	if texture == null:
		return
	var largest := float(maxi(texture.get_width(), texture.get_height()))
	var holder_scale := weapon_sprite.get_parent().get_parent() as Node2D
	var parent_scale := holder_scale.scale.x if holder_scale != null else 1.0
	weapon_sprite.scale = Vector2.ONE * (WEAPON_WORLD_SIZE / (largest * parent_scale))

## Reenvía el arma equipada (al empezar la ronda, cuando todos tienen el nodo).
func resend_equipment() -> void:
	if is_multiplayer_authority() and _can_send():
		_rpc_equip.rpc(equipped_item_name)

@rpc("authority", "call_remote", "reliable")
func _rpc_equip(item_name: String) -> void:
	var data: Dictionary = {}
	if not item_name.is_empty() and Jsondata.item_data.has(item_name):
		data = Jsondata.item_data[item_name]
	super.equip_item(item_name, data)
	_disable_idle_hitbox()

# ------------------------------------------------------------ ataques

func _input(_event: InputEvent) -> void:
	# En la arena los objetos se recogen al pisarlos y no hay diálogos.
	pass

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or not controls_enabled or not is_alive:
		return
	if event.is_action_pressed("dash"):
		try_dash()
		return
	if not event is InputEventMouseButton:
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if PlayerInventory.held_item != null or _is_inventory_open():
		return
	attack_with_equipped_weapon()

func attack_with_equipped_weapon() -> void:
	if not controls_enabled or not is_alive or attack_cooldown > 0.0:
		return
	var item_category := str(equipped_item_data.get("itemcategory", ""))
	if not item_category in ["melee", "range", "picaxe"]:
		return
	if energy < energy_cost():
		show_floating_text("Sin energía", Color(0.55, 0.75, 1.0))
		attack_cooldown = 0.3
		return
	attack_cooldown = maxf(0.1, float(equipped_item_data.get("attack_speed", 1.0)) / attack_speed_multiplier)
	_rpc_attack.rpc(aim_direction.angle())

@rpc("authority", "call_local", "reliable")
func _rpc_attack(aim_angle: float) -> void:
	aim_direction = Vector2.from_angle(aim_angle)
	var item_category := str(equipped_item_data.get("itemcategory", ""))
	if multiplayer.is_server():
		energy -= energy_cost()
		_stats_dirty = true
		broadcast_stats()
	if item_category == "melee" or item_category == "picaxe":
		_start_melee_swing()
	elif item_category == "range" and multiplayer.is_server() and arena != null:
		arena.server_spawn_arrow(self, aim_direction, weapon_damage())

# --------------------------------------------------------------- dash

## Dueño: impulso corto en la dirección de movimiento (o la última si está quieto).
## El servidor cobra la energía y da invulnerabilidad durante el dash para poder esquivar.
func try_dash() -> void:
	if not controls_enabled or not is_alive or _dash_time > 0.0 or _dash_cooldown > 0.0:
		return
	if energy < dash_energy_cost():
		show_floating_text("Sin energía", Color(0.55, 0.75, 1.0))
		return
	var direction := Input.get_vector("left", "right", "up", "down")
	if direction == Vector2.ZERO:
		direction = last_direction
	_dash_direction = direction.normalized()
	_dash_time = DASH_DURATION
	_dash_cooldown = float(arena.config.get("dash_cooldown", 0.8)) if arena != null else 0.8
	_knockback = Vector2.ZERO
	_rpc_dash.rpc()

@rpc("authority", "call_local", "reliable")
func _rpc_dash() -> void:
	_dash_effect_time = DASH_DURATION
	_dash_ghost_timer = 0.0
	if multiplayer.is_server():
		energy -= dash_energy_cost()
		_invulnerable_time = maxf(_invulnerable_time, DASH_DURATION + 0.08)
		_stats_dirty = true
		broadcast_stats()

func dash_energy_cost() -> int:
	return int(arena.config.get("dash_energy_cost", 15)) if arena != null else 15

## Deja copias semitransparentes del sprite mientras dura el dash (en todos los peers).
func _update_dash_effect(delta: float) -> void:
	if _dash_effect_time <= 0.0:
		return
	_dash_effect_time -= delta
	_dash_ghost_timer -= delta
	if _dash_ghost_timer > 0.0:
		return
	_dash_ghost_timer = DASH_GHOST_INTERVAL
	var frames := animated_sprite.sprite_frames
	if frames == null or not frames.has_animation(animated_sprite.animation):
		return
	var ghost := Sprite2D.new()
	ghost.texture = frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
	ghost.flip_h = animated_sprite.flip_h
	ghost.global_position = animated_sprite.global_position
	ghost.modulate = Color(0.6, 0.8, 1.0, 0.55)
	# Fuera de Entities (la ruta del MultiplayerSpawner): los fantasmas son solo locales.
	var container: Node = arena.get_node_or_null("World") if arena != null else get_parent()
	if container == null:
		return
	container.add_child(ghost)
	var fade := ghost.create_tween()
	fade.tween_property(ghost, "modulate:a", 0.0, 0.25)
	fade.tween_callback(ghost.queue_free)

func energy_cost() -> int:
	if equipped_item_data.has("energy_cost"):
		return int(equipped_item_data["energy_cost"])
	if arena == null:
		return 0
	var costs: Dictionary = arena.config.get("energy_cost", {})
	return int(costs.get(str(equipped_item_data.get("itemcategory", "")), 0))

func weapon_damage() -> int:
	var base_damage := int(equipped_item_data.get("damage", 0))
	if arena != null:
		var table: Dictionary = arena.config.get("weapon_damage", {})
		base_damage = int(table.get(equipped_item_name, base_damage * 3))
	return base_damage + damage_bonus

## Solo el servidor resuelve impactos cuerpo a cuerpo.
## El pico solo rompe rocas; la espada solo daña caballeros y enemigos.
func _damage_weapon_target(target: Node) -> void:
	if not multiplayer.is_server() or not is_alive or target == self or not melee_swing_active:
		return
	var item_category := str(equipped_item_data.get("itemcategory", ""))
	var target_id := target.get_instance_id()
	if hit_targets.has(target_id):
		return
	if item_category == "picaxe":
		var rock := target as ArenaRock
		if rock != null:
			hit_targets[target_id] = true
			rock.mine(weapon_damage(), peer_id)
	elif item_category == "melee":
		if target is ArenaRock or not target.has_method("receive_hit"):
			return
		hit_targets[target_id] = true
		target.call("receive_hit", weapon_damage(), peer_id, global_position)

# --------------------------------------------------------- daño y vida

## Servidor: recibe un golpe de un arma, flecha o enemigo.
func receive_hit(amount: int, attacker_peer_id: int, from_position: Vector2) -> void:
	if not multiplayer.is_server() or not is_alive or amount <= 0:
		return
	if _invulnerable_time > 0.0 or not controls_enabled:
		return
	_invulnerable_time = HIT_INVULNERABILITY
	health -= amount
	var push_direction := (global_position - from_position).normalized()
	_on_hit_effects(amount, push_direction)
	if _can_send():
		_rpc_on_hit.rpc(amount, push_direction)
	broadcast_stats()
	if health <= 0:
		_server_die(attacker_peer_id)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_on_hit(amount: int, push_direction: Vector2) -> void:
	if not _sender_is_server():
		return
	_on_hit_effects(amount, push_direction)

func _on_hit_effects(amount: int, push_direction: Vector2) -> void:
	show_floating_text("-%d" % amount, Color(1.0, 0.35, 0.3))
	var flash := create_tween()
	animated_sprite.self_modulate = Color(1.0, 0.3, 0.3)
	flash.tween_property(animated_sprite, "self_modulate", Color.WHITE, 0.25)
	if is_multiplayer_authority():
		_knockback = push_direction * KNOCKBACK_STRENGTH

func _server_die(killer_peer_id: int) -> void:
	_set_alive(false)
	if _can_send():
		_rpc_set_alive.rpc(false)
	died.emit(peer_id, killer_peer_id)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_alive(alive: bool) -> void:
	if not _sender_is_server():
		return
	_set_alive(alive)

func _set_alive(alive: bool) -> void:
	is_alive = alive
	visible = alive
	$CollisionShape2D.set_deferred("disabled", not alive)
	if not alive:
		_cancel_melee_swing()
		velocity = Vector2.ZERO
		_knockback = Vector2.ZERO

## Servidor: reinicia vida, energía y mejoras y coloca al caballero en su esquina.
func server_reset_for_round(spawn_position: Vector2, settings: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	speed = float(settings.get("player_speed", 120))
	max_health = int(settings.get("player_max_health", 100))
	max_energy = int(settings.get("player_max_energy", 100))
	energy_regen_per_second = float(settings.get("energy_regen_per_second", 14))
	health = max_health
	energy = max_energy
	speed_multiplier = 1.0
	attack_speed_multiplier = 1.0
	damage_bonus = 0
	_apply_reset(spawn_position, speed, energy_regen_per_second)
	if _can_send():
		_rpc_reset.rpc(spawn_position, speed, energy_regen_per_second)
	broadcast_stats()

@rpc("any_peer", "call_remote", "reliable")
func _rpc_reset(spawn_position: Vector2, new_speed: float, new_regen: float) -> void:
	if not _sender_is_server():
		return
	_apply_reset(spawn_position, new_speed, new_regen)

func _apply_reset(spawn_position: Vector2, new_speed: float, new_regen: float) -> void:
	speed = new_speed
	energy_regen_per_second = new_regen
	position = spawn_position
	_target_position = spawn_position
	velocity = Vector2.ZERO
	_knockback = Vector2.ZERO
	_dash_time = 0.0
	_dash_cooldown = 0.0
	last_direction = Vector2.DOWN
	attack_cooldown = 0.0
	_set_alive(true)
	animated_sprite.self_modulate = Color.WHITE

# ------------------------------------------------------------ objetos

## La hotbar local usa consumibles con clic derecho (userinterface.gd).
func apply_consumable(item_data: Dictionary) -> bool:
	if not is_alive or not controls_enabled:
		return false
	var heals := int(item_data.get("addhealth", 0)) > 0 and health < max_health
	var restores := int(item_data.get("addenergy", 0)) > 0 and energy < max_energy
	if not heals and not restores:
		return false
	var item_name := ""
	for key in Jsondata.item_data:
		if Jsondata.item_data[key] == item_data:
			item_name = key
			break
	if item_name.is_empty():
		return false
	_rpc_request_consumable.rpc_id(1, item_name)
	return true

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_consumable(item_name: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id and not (sender == 0 and peer_id == 1):
		return
	if not is_alive or not Jsondata.item_data.has(item_name):
		return
	var data: Dictionary = Jsondata.item_data[item_name]
	health += int(data.get("addhealth", 0))
	energy += int(data.get("addenergy", 0))
	broadcast_stats()

## Servidor: aplica una mejora o efecto instantáneo. Devuelve false si el id no es una mejora.
func server_apply_powerup(item_name: String) -> bool:
	if not multiplayer.is_server() or not Jsondata.item_data.has(item_name):
		return false
	var data: Dictionary = Jsondata.item_data[item_name]
	var amount := float(data.get("amount", 0))
	match str(data.get("effect", "")):
		"heal":
			health += int(amount)
		"energy":
			energy += int(amount)
		"speed":
			speed_multiplier = minf(speed_multiplier + amount, MAX_SPEED_MULTIPLIER)
		"attack_speed":
			attack_speed_multiplier = minf(attack_speed_multiplier + amount, MAX_ATTACK_SPEED_MULTIPLIER)
		"damage":
			damage_bonus = mini(damage_bonus + int(amount), MAX_DAMAGE_BONUS)
		"max_health":
			max_health += int(amount)
			health += int(amount)
		"max_energy":
			max_energy += int(amount)
			energy += int(amount)
		_:
			return false
	broadcast_stats()
	announce_popup(str(data.get("popup", item_name)), Color(1.0, 0.85, 0.35))
	return true

## Servidor: muestra un texto flotante sobre el caballero en todas las pantallas.
func announce_popup(text: String, color: Color) -> void:
	show_floating_text(text, color)
	if _can_send():
		_rpc_popup.rpc(text, color)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_popup(text: String, color: Color) -> void:
	if _sender_is_server():
		show_floating_text(text, color)

# ------------------------------------------------------------- visual

func show_floating_text(text: String, color: Color) -> void:
	if not is_inside_tree():
		return
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", FLOATING_TEXT_FONT)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.05))
	label.add_theme_constant_override("outline_size", 3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(240, 16)
	# Escala para que en pantalla la fuente pixel quede a un múltiplo entero de su tamaño (x2 con zoom 3).
	var zoom := arena.camera.zoom.x if arena != null else 3.0
	label.scale = Vector2.ONE * (maxf(1.0, roundf(zoom * 2.0 / 3.0)) / zoom)
	label.position = Vector2(-80, -38)
	label.z_index = 20
	add_child(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 18.0, 0.9)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tween.chain().tween_callback(label.queue_free)

func _build_overhead_bars() -> void:
	var holder := Node2D.new()
	holder.name = "OverheadBars"
	holder.position = Vector2(-10, -22)
	holder.z_index = 10
	add_child(holder)
	var background := ColorRect.new()
	background.color = Color(0.08, 0.06, 0.06, 0.85)
	background.size = Vector2(20, 5)
	background.position = Vector2(-1, -1)
	holder.add_child(background)
	_overhead_health = ColorRect.new()
	_overhead_health.size = Vector2(18, 2)
	holder.add_child(_overhead_health)
	_overhead_energy = ColorRect.new()
	_overhead_energy.color = Color(0.35, 0.65, 1.0)
	_overhead_energy.size = Vector2(18, 1)
	_overhead_energy.position = Vector2(0, 2)
	holder.add_child(_overhead_energy)

func _refresh_overhead() -> void:
	if _overhead_health == null:
		return
	_overhead_health.color = Color(0.35, 0.9, 0.35) if is_multiplayer_authority() else Color(0.95, 0.3, 0.25)
	_overhead_health.size.x = 18.0 * clampf(float(health) / maxf(1.0, max_health), 0.0, 1.0)
	_overhead_energy.size.x = 18.0 * clampf(float(energy) / maxf(1.0, max_energy), 0.0, 1.0)

func update_health_bar() -> void:
	super()
	_refresh_overhead()

func update_energy_bar() -> void:
	super()
	_refresh_overhead()
