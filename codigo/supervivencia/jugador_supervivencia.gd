class_name JugadorSupervivencia
extends "res://personajes/little_knight/little_knight.gd"
## Little Knight para el modo Supervivencia (hereda movimiento, armas y animaciones de little_knight.gd).
##
## Añade: señales de vida para el HUD, invulnerabilidad breve + retroceso + parpadeo al recibir daño,
## sacudida de cámara, sonidos de ataque y mejoras temporales/permanentes.
## La vida se muestra en el HUD (CanvasLayer), por eso se ocultan los orbes que el personaje trae pegados.

signal vida_cambiada(vida: int, vida_maxima: int)
signal herido(cantidad: int)
signal murio
signal mejora_obtenida(texto: String)

const TIEMPO_INVULNERABLE := 0.8
const FUERZA_RETROCESO := 260.0
const RADIO_COLISION := 7.0
## Daño de cada arma en este modo (los enemigos tienen más vida que los minerales de la historia).
const DANO_ARMAS := {
	"espada de madera": 12,
	"espada de hierro": 16,
	"arco inicial": 8,
	"arco largo": 12,
}
const MAX_MULT_VELOCIDAD := 1.6
const MAX_MULT_ATAQUE := 2.0
const MAX_BONUS_DANO := 12

var esta_vivo: bool = true
var mult_velocidad: float = 1.0
var mult_ataque: float = 1.0
var bonus_dano: int = 0

var _tiempo_invulnerable: float = 0.0
var _retroceso: Vector2 = Vector2.ZERO
var _velocidad_base: float
var _tween_parpadeo: Tween

func _ready() -> void:
	super()
	add_to_group("jugador")
	# El jugador está en la capa 2 y choca con el mundo (capa 1); los enemigos están en la capa 3.
	collision_layer = 2
	collision_mask = 1
	var forma := CircleShape2D.new()
	forma.radius = RADIO_COLISION
	$CollisionShape2D.shape = forma
	$CollisionShape2D.position = Vector2(0, 9)
	# El hitbox del arma solo busca enemigos (capa 3).
	weapon_hitbox.collision_mask = 4
	$health.visible = false
	$energy.visible = false
	$pickupzone.monitoring = false
	_velocidad_base = speed
	player_camera.position_smoothing_enabled = true
	player_camera.position_smoothing_speed = 8.0
	camera_base_offset = Vector2.ZERO

func _physics_process(delta: float) -> void:
	if not esta_vivo:
		return
	_tiempo_invulnerable = maxf(0.0, _tiempo_invulnerable - delta)
	speed = _velocidad_base * mult_velocidad
	super(delta)
	# El retroceso se suma después del movimiento normal y se va frenando.
	if _retroceso.length_squared() > 1.0:
		velocity = _retroceso
		move_and_slide()
		_retroceso = _retroceso.move_toward(Vector2.ZERO, 1400.0 * delta)

func _process(delta: float) -> void:
	if esta_vivo:
		super(delta)

# ------------------------------------------------------------ armas

## Recalcula daño y velocidad de ataque según el arma y las mejoras.
func equip_item(item_name: String, item_data: Dictionary) -> void:
	super(item_name, item_data)
	if equipped_item_data.is_empty():
		return
	var base := int(DANO_ARMAS.get(item_name, int(equipped_item_data.get("damage", 1)) * 3))
	equipped_item_data["damage"] = base + bonus_dano
	equipped_item_data["attack_speed"] = float(equipped_item_data.get("attack_speed", 1.0)) / mult_ataque
	# El pico no sirve aquí: solo mina en la historia.
	weapon_sprite.scale = Vector2(1.2, 1.2)

func _start_melee_swing() -> void:
	super()
	AudioManager.reproducir_sfx("espada")

func _fire_arrow() -> void:
	var flecha := ARROW_SCENE.instantiate() as Area2D
	flecha.set("direction", aim_direction)
	flecha.set("damage", int(equipped_item_data.get("damage", 1)))
	flecha.set("shooter", self)
	# Choca con el mundo (capa 1) y con enemigos (capa 3).
	flecha.collision_mask = 1 | 4
	flecha.body_entered.connect(func(cuerpo: Node2D) -> void:
		if cuerpo.is_in_group("mundo") and is_instance_valid(flecha):
			flecha.queue_free())
	var contenedor := get_tree().get_first_node_in_group("contenedor_proyectiles")
	if contenedor == null:
		contenedor = get_tree().current_scene
	contenedor.add_child(flecha)
	flecha.global_position = global_position + Vector2(0, 6) + aim_direction * 14.0
	AudioManager.reproducir_sfx("arco")

func _unhandled_input(event: InputEvent) -> void:
	if esta_vivo:
		super(event)

func _input(_event: InputEvent) -> void:
	# En este modo no hay recoger con F ni diálogos: los objetos se recogen al tocarlos.
	pass

# ------------------------------------------------------------ vida

func update_health_bar() -> void:
	super()
	vida_cambiada.emit(health, max_health)

## Lo llaman los enemigos y proyectiles. desde = posición del atacante, para el retroceso.
func take_damage(amount: int, desde: Variant = null) -> void:
	if not esta_vivo or amount <= 0 or _tiempo_invulnerable > 0.0:
		return
	_tiempo_invulnerable = TIEMPO_INVULNERABLE
	health -= amount
	herido.emit(amount)
	AudioManager.reproducir_sfx("jugador_herido")
	sacudir_camara(3.0, 0.25)
	Efectos.texto_flotante(self, global_position + Vector2(0, -20), "-%d" % amount, Color(1.0, 0.35, 0.3))
	if desde is Vector2:
		_retroceso = (global_position - desde).normalized() * FUERZA_RETROCESO
	_parpadear()
	if health <= 0:
		_morir()

func curar(cantidad: int) -> bool:
	if not esta_vivo or health >= max_health:
		return false
	health += cantidad
	AudioManager.reproducir_sfx("curacion", 0.0)
	Efectos.texto_flotante(self, global_position + Vector2(0, -20), "+%d" % cantidad, Color(0.4, 1.0, 0.45))
	return true

## Pociones de la hotbar (clic derecho, userinterface.gd).
func apply_consumable(item_data: Dictionary) -> bool:
	return curar(int(item_data.get("addhealth", 0)))

## Mejoras de data/arenaItems.json (itemcategory "powerup").
func aplicar_mejora(item_id: String) -> bool:
	if not Jsondata.item_data.has(item_id):
		return false
	var datos: Dictionary = Jsondata.item_data[item_id]
	var cantidad := float(datos.get("amount", 0))
	match str(datos.get("effect", "")):
		"heal":
			return curar(int(cantidad))
		"speed":
			mult_velocidad = minf(mult_velocidad + cantidad, MAX_MULT_VELOCIDAD)
		"attack_speed":
			mult_ataque = minf(mult_ataque + cantidad * 2.0, MAX_MULT_ATAQUE)
		"damage":
			bonus_dano = mini(bonus_dano + int(cantidad) * 2, MAX_BONUS_DANO)
		"max_health":
			max_health += int(cantidad)
			health += int(cantidad)
		_:
			return false
	# Recalcula el arma equipada con la mejora nueva.
	if not equipped_item_name.is_empty() and Jsondata.item_data.has(equipped_item_name):
		equip_item(equipped_item_name, Jsondata.item_data[equipped_item_name])
	var texto := str(datos.get("popup", item_id))
	AudioManager.reproducir_sfx("mejora", 0.0)
	Efectos.texto_flotante(self, global_position + Vector2(0, -24), texto, Color(1.0, 0.85, 0.35))
	mejora_obtenida.emit(texto)
	return true

func _parpadear() -> void:
	if _tween_parpadeo != null and _tween_parpadeo.is_running():
		_tween_parpadeo.kill()
	_tween_parpadeo = create_tween()
	animated_sprite.self_modulate = Color(1.0, 0.25, 0.25)
	_tween_parpadeo.tween_property(animated_sprite, "self_modulate", Color.WHITE, 0.15)
	# Parpadeo mientras dura la invulnerabilidad.
	for i in range(3):
		_tween_parpadeo.tween_property(animated_sprite, "modulate:a", 0.3, 0.1)
		_tween_parpadeo.tween_property(animated_sprite, "modulate:a", 1.0, 0.1)

func _morir() -> void:
	esta_vivo = false
	_cancel_melee_swing()
	weapon_sprite.visible = false
	velocity = Vector2.ZERO
	$CollisionShape2D.set_deferred("disabled", true)
	sacudir_camara(6.0, 0.5)
	Efectos.explosion(self, global_position, Color(0.9, 0.85, 1.0), 24)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(animated_sprite, "rotation", PI / 2.0, 0.5)
	tween.tween_property(animated_sprite, "modulate", Color(1, 0.3, 0.3, 0.0), 1.0)
	murio.emit()

# ------------------------------------------------------------ cámara

func sacudir_camara(fuerza: float, duracion: float) -> void:
	if camera_shake_tween != null and camera_shake_tween.is_running():
		camera_shake_tween.kill()
	camera_shake_tween = create_tween()
	var pasos := 6
	for i in range(pasos):
		var atenuacion := 1.0 - float(i) / pasos
		var desplazamiento := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * fuerza * atenuacion
		camera_shake_tween.tween_property(player_camera, "offset", desplazamiento, duracion / pasos)
	camera_shake_tween.tween_property(player_camera, "offset", Vector2.ZERO, duracion / pasos)
