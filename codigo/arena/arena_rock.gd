class_name ArenaRock
extends StaticBody2D
## Bloque de la cuadrícula. Los tocones son indestructibles; las rocas se rompen y pueden soltar botín.
## Cada peer genera los bloques con la misma semilla; solo el servidor lleva la vida de las rocas.

const CAMPING_TEXTURE: Texture2D = preload("res://assets/assets/11_Camping_16x16.png")
const HIT_FLASH_SHADER: Shader = preload("res://shaders/mineral_hit_flash.gdshader")

var arena: ArenaGame
var cell: Vector2i
var breakable: bool = true
var health: int = 20
var _sprite: Sprite2D
var _material: ShaderMaterial
var _hit_tween: Tween

func setup(new_arena: ArenaGame, new_cell: Vector2i, region: Rect2, is_breakable: bool,
		tint: Color, cell_size: float, rock_health: int) -> void:
	arena = new_arena
	cell = new_cell
	breakable = is_breakable
	health = rock_health
	name = "block_%d_%d" % [cell.x, cell.y]
	collision_layer = 2
	collision_mask = 0

	var atlas := AtlasTexture.new()
	atlas.atlas = CAMPING_TEXTURE
	atlas.region = region
	_sprite = Sprite2D.new()
	_sprite.texture = atlas
	_sprite.scale = Vector2.ONE * (cell_size / 16.0)
	_sprite.modulate = tint
	if breakable:
		_material = ShaderMaterial.new()
		_material.shader = HIT_FLASH_SHADER
		_sprite.material = _material
	add_child(_sprite)

	var shape := RectangleShape2D.new()
	shape.size = Vector2.ONE * cell_size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	if breakable:
		add_to_group("arena_rock")

## Armas y flechas chocan con los bloques pero no los dañan: solo el pico mina (mine()).
func receive_hit(_amount: int, _attacker_peer_id: int, _from_position: Vector2) -> void:
	pass

## Servidor: golpe de pico.
func mine(amount: int, attacker_peer_id: int) -> void:
	if breakable and arena != null and multiplayer.is_server():
		arena.server_damage_rock(self, amount, attacker_peer_id)

func play_hit_feedback() -> void:
	if _material == null:
		return
	if _hit_tween != null and _hit_tween.is_running():
		_hit_tween.kill()
	_sprite.position = Vector2.ZERO
	_material.set_shader_parameter("flash_amount", 1.0)
	_hit_tween = create_tween()
	_hit_tween.tween_property(_material, "shader_parameter/flash_amount", 0.0, 0.12)
	_hit_tween.parallel().tween_property(_sprite, "position:x", 2.0, 0.025)
	_hit_tween.tween_property(_sprite, "position:x", -2.0, 0.05)
	_hit_tween.tween_property(_sprite, "position:x", 0.0, 0.025)

func break_apart() -> void:
	set_deferred("collision_layer", 0)
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)
	if _hit_tween != null and _hit_tween.is_running():
		_hit_tween.kill()
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_sprite, "scale", _sprite.scale * 1.3, 0.15)
	tween.tween_property(_sprite, "modulate:a", 0.0, 0.15)
	tween.chain().tween_callback(queue_free)
