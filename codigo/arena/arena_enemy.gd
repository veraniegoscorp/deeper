class_name ArenaEnemy
extends CharacterBody2D
## Enemigo de la arena (calavera provisional hasta tener sprites propios).
## La IA corre solo en el servidor; los clientes reciben la posición e interpolan.
## Quien lo mata recibe una mejora aleatoria (arena.server_enemy_killed).

const SKULL_TEXTURE: Texture2D = preload("res://assets/ui_assets(all_of_it)/Mini icons/Icon_06.png")
const HIT_FLASH_SHADER: Shader = preload("res://shaders/mineral_hit_flash.gdshader")
const SYNC_INTERVAL := 1.0 / 20.0

var arena: ArenaGame
var max_health: int = 30
var health: int = 30
var move_speed: float = 48.0
var contact_damage: int = 8
var contact_cooldown: float = 0.9
var aggro_range: float = 150.0

var _sprite: Sprite2D
var _material: ShaderMaterial
var _health_fill: ColorRect
var _target_position: Vector2
var _sync_timer: float = 0.0
var _contact_timer: float = 0.0
var _wander_direction: Vector2 = Vector2.ZERO
var _wander_timer: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _dead: bool = false

func setup(new_arena: ArenaGame, settings: Dictionary) -> void:
	arena = new_arena
	max_health = int(settings.get("health", 30))
	health = max_health
	move_speed = float(settings.get("speed", 48))
	contact_damage = int(settings.get("contact_damage", 8))
	contact_cooldown = float(settings.get("contact_cooldown", 0.9))
	aggro_range = float(settings.get("aggro_range", 150))
	collision_layer = 1
	collision_mask = 3
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	var shape := CircleShape2D.new()
	shape.radius = 7.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = Vector2(0, 2)
	add_child(collision)

	var shadow := Polygon2D.new()
	shadow.color = Color(0, 0, 0, 0.3)
	var points := PackedVector2Array()
	for i in range(12):
		var angle := TAU * i / 12.0
		points.append(Vector2(cos(angle) * 8.0, sin(angle) * 3.0 + 10.0))
	shadow.polygon = points
	add_child(shadow)

	_material = ShaderMaterial.new()
	_material.shader = HIT_FLASH_SHADER
	_sprite = Sprite2D.new()
	_sprite.texture = SKULL_TEXTURE
	_sprite.scale = Vector2(1.5, 1.5)
	_sprite.material = _material
	_sprite.modulate = Color(1.0, 0.85, 0.85)
	add_child(_sprite)

	var bar_background := ColorRect.new()
	bar_background.color = Color(0.08, 0.06, 0.06, 0.85)
	bar_background.size = Vector2(16, 3)
	bar_background.position = Vector2(-8, -17)
	add_child(bar_background)
	_health_fill = ColorRect.new()
	_health_fill.color = Color(0.85, 0.25, 0.85)
	_health_fill.size = Vector2(14, 1)
	_health_fill.position = Vector2(-7, -16)
	add_child(_health_fill)
	add_to_group("arena_enemy")

func _ready() -> void:
	_target_position = position
	var bob := create_tween().set_loops()
	bob.tween_property(_sprite, "position:y", -3.0, 0.45).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_sprite, "position:y", 0.0, 0.45).set_trans(Tween.TRANS_SINE)

func _physics_process(delta: float) -> void:
	if _dead:
		return
	if not multiplayer.is_server():
		position = position.lerp(_target_position, clampf(delta * 12.0, 0.0, 1.0))
		return

	_contact_timer = maxf(0.0, _contact_timer - delta)
	var target := _nearest_knight()
	var desired := Vector2.ZERO
	if target != null and global_position.distance_to(target.global_position) <= aggro_range:
		desired = global_position.direction_to(target.global_position)
	else:
		_wander_timer -= delta
		if _wander_timer <= 0.0:
			_wander_timer = randf_range(0.8, 1.8)
			var options := [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
			_wander_direction = options.pick_random()
		desired = _wander_direction

	velocity = desired * move_speed + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, 600.0 * delta)
	if move_and_slide() and target == null:
		_wander_timer = 0.0
	if desired.x != 0.0:
		_sprite.flip_h = desired.x < 0.0

	if target != null and _contact_timer <= 0.0 and global_position.distance_to(target.global_position) < 18.0:
		_contact_timer = contact_cooldown
		target.receive_hit(contact_damage, 0, global_position)

	_sync_timer -= delta
	if _sync_timer <= 0.0 and not multiplayer.get_peers().is_empty():
		_sync_timer = SYNC_INTERVAL
		_rpc_sync.rpc(position, _sprite.flip_h)

func _nearest_knight() -> ArenaKnight:
	var best: ArenaKnight = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("arena_knight"):
		var knight := node as ArenaKnight
		if knight == null or not knight.is_alive or not knight.controls_enabled:
			continue
		var distance := global_position.distance_squared_to(knight.global_position)
		if distance < best_distance:
			best_distance = distance
			best = knight
	return best

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync(new_position: Vector2, flip: bool) -> void:
	_target_position = new_position
	_sprite.flip_h = flip

func receive_hit(amount: int, attacker_peer_id: int, from_position: Vector2) -> void:
	if not multiplayer.is_server() or _dead or amount <= 0:
		return
	health -= amount
	_knockback = (global_position - from_position).normalized() * 160.0
	_show_hit(health)
	if not multiplayer.get_peers().is_empty():
		_rpc_hit.rpc(health)
	if health <= 0:
		_dead = true
		if arena != null:
			arena.server_enemy_killed(self, attacker_peer_id)
		queue_free()

@rpc("authority", "call_remote", "reliable")
func _rpc_hit(new_health: int) -> void:
	_show_hit(new_health)

func _show_hit(new_health: int) -> void:
	health = new_health
	_health_fill.size.x = 14.0 * clampf(float(health) / maxf(1.0, max_health), 0.0, 1.0)
	_material.set_shader_parameter("flash_amount", 1.0)
	var tween := create_tween()
	tween.tween_property(_material, "shader_parameter/flash_amount", 0.0, 0.15)
