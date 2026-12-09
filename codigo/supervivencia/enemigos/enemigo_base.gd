class_name EnemigoBase
extends CharacterBody2D
## Base de todos los enemigos del modo Supervivencia.
##
## MÁQUINA DE ESTADOS
## Cada enemigo está siempre en UN estado del enum Estado. _physics_process hace un `match estado`
## y llama a la función _procesar_<estado>() correspondiente; cada tipo de enemigo sobrescribe solo
## las funciones de los estados que usa y decide ahí sus transiciones con cambiar_estado().
## Las transiciones de cada enemigo están comentadas en su script (slime.gd, murcielago.gd, ...).
##
## Vida y daño: take_damage() resta vida, hace parpadear el sprite (shader) y empuja al enemigo.
## Al llegar a 0 pasa a MUERTO: suma puntos en GameManager (con combo), suelta partículas y avisa
## con la señal `murio` al GestorOleadas, que cuenta los enemigos y suelta el botín.

signal murio(enemigo: EnemigoBase)
signal vida_cambiada(vida: int, vida_maxima: int)

enum Estado {
	APARECER,       ## entra en escena: no hace daño ni lo reciben
	PATRULLA,       ## se mueve por su cuenta sin ver al jugador
	PERSECUCION,    ## va hacia el jugador
	ATAQUE,         ## aviso + ataque propio de cada tipo (salto, embestida, disparo)
	RECUPERACION,   ## pausa después de atacar (ventana para contraatacar)
	CARGA,          ## solo el jefe: embestida en línea recta
	DISPARO_RADIAL, ## solo el jefe: anillo de proyectiles
	INVOCACION,     ## solo el jefe: llama a otros slimes
	MUERTO,
}

const SHADER_DESTELLO: Shader = preload("res://shaders/mineral_hit_flash.gdshader")
const DURACION_APARICION := 0.5

@export var nombre_enemigo: String = "Enemigo"
@export var vida_maxima: int = 20
@export var velocidad: float = 40.0
@export var dano_contacto: int = 10
## Puntos base que da al morir (el combo los multiplica).
@export var puntos: int = 10
@export var radio_deteccion: float = 110.0
@export var monedas: int = 1
@export var color_particulas: Color = Color(0.5, 0.9, 0.4)
@export var mostrar_barra_vida: bool = true

var estado: Estado = Estado.APARECER
var vida: int
var jugador: JugadorSupervivencia
## Segundos que lleva en el estado actual (lo reinicia cambiar_estado).
var tiempo_en_estado: float = 0.0
## Los fija el GestorOleadas antes de agregarlo a la escena (dificultad de la oleada).
var mult_vida: float = 1.0
var mult_velocidad: float = 1.0

var _retroceso: Vector2 = Vector2.ZERO
var _material: ShaderMaterial
var _barra_fondo: ColorRect
var _barra_relleno: ColorRect
var _tween_destello: Tween

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var hitbox: Area2D = $Hitbox
@onready var colision: CollisionShape2D = $Colision

func _ready() -> void:
	add_to_group("enemigos")
	vida_maxima = maxi(1, roundi(vida_maxima * mult_vida))
	vida = vida_maxima
	velocidad *= mult_velocidad
	jugador = get_tree().get_first_node_in_group("jugador") as JugadorSupervivencia
	_material = ShaderMaterial.new()
	_material.shader = SHADER_DESTELLO
	sprite.material = _material
	if mostrar_barra_vida:
		_crear_barra_vida()
	cambiar_estado(Estado.APARECER)

func _physics_process(delta: float) -> void:
	tiempo_en_estado += delta
	if jugador != null and not is_instance_valid(jugador):
		jugador = null

	# ---------------- MÁQUINA DE ESTADOS ----------------
	match estado:
		Estado.APARECER:
			_procesar_aparecer(delta)
		Estado.PATRULLA:
			_procesar_patrulla(delta)
		Estado.PERSECUCION:
			_procesar_persecucion(delta)
		Estado.ATAQUE:
			_procesar_ataque(delta)
		Estado.RECUPERACION:
			_procesar_recuperacion(delta)
		Estado.CARGA:
			_procesar_carga(delta)
		Estado.DISPARO_RADIAL:
			_procesar_disparo_radial(delta)
		Estado.INVOCACION:
			_procesar_invocacion(delta)
		Estado.MUERTO:
			return

	# Movimiento común: la velocidad que eligió el estado + el retroceso de los golpes.
	velocity += _retroceso
	_retroceso = _retroceso.move_toward(Vector2.ZERO, 900.0 * delta)
	move_and_slide()
	if absf(velocity.x) > 2.0:
		sprite.flip_h = velocity.x < 0.0
	_danar_por_contacto()

## Cambia de estado, reinicia el cronómetro del estado y avisa a _al_entrar_estado().
func cambiar_estado(nuevo: Estado) -> void:
	if estado == Estado.MUERTO:
		return
	estado = nuevo
	tiempo_en_estado = 0.0
	_al_entrar_estado(nuevo)

# ------------------------------------------------- estados (por defecto)
# Cada enemigo sobrescribe los que usa.

## APARECER -> estado inicial del tipo (PATRULLA o PERSECUCION) al terminar la animación de entrada.
func _procesar_aparecer(_delta: float) -> void:
	velocity = Vector2.ZERO
	if tiempo_en_estado >= DURACION_APARICION:
		cambiar_estado(_estado_inicial())

func _procesar_patrulla(_delta: float) -> void:
	velocity = Vector2.ZERO

func _procesar_persecucion(_delta: float) -> void:
	velocity = direccion_al_jugador() * velocidad

func _procesar_ataque(_delta: float) -> void:
	velocity = Vector2.ZERO

func _procesar_recuperacion(_delta: float) -> void:
	velocity = Vector2.ZERO

func _procesar_carga(_delta: float) -> void:
	velocity = Vector2.ZERO

func _procesar_disparo_radial(_delta: float) -> void:
	velocity = Vector2.ZERO

func _procesar_invocacion(_delta: float) -> void:
	velocity = Vector2.ZERO

func _estado_inicial() -> Estado:
	return Estado.PERSECUCION

func _al_entrar_estado(nuevo: Estado) -> void:
	if nuevo == Estado.APARECER:
		# Aparece creciendo y con un destello blanco.
		sprite.scale = Vector2(0.2, 0.2)
		_material.set_shader_parameter("flash_amount", 1.0)
		var tween := create_tween().set_parallel(true)
		tween.tween_property(sprite, "scale", Vector2.ONE, DURACION_APARICION).set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT)
		tween.tween_property(_material, "shader_parameter/flash_amount", 0.0, DURACION_APARICION)

# ------------------------------------------------- ayudas para los estados

func jugador_vivo() -> bool:
	return jugador != null and is_instance_valid(jugador) and jugador.esta_vivo

func distancia_al_jugador() -> float:
	return global_position.distance_to(jugador.global_position) if jugador_vivo() else INF

func direccion_al_jugador() -> Vector2:
	return global_position.direction_to(jugador.global_position) if jugador_vivo() else Vector2.ZERO

func puede_hacer_dano() -> bool:
	return estado != Estado.APARECER and estado != Estado.MUERTO

## Daño por contacto: si el jugador toca el Hitbox. La invulnerabilidad del jugador evita daño repetido.
func _danar_por_contacto() -> void:
	if not puede_hacer_dano() or dano_contacto <= 0:
		return
	for cuerpo in hitbox.get_overlapping_bodies():
		if cuerpo is JugadorSupervivencia:
			cuerpo.take_damage(dano_contacto, global_position)

# ------------------------------------------------- vida y daño

func take_damage(cantidad: int, _desde: Variant = null) -> void:
	if estado == Estado.APARECER or estado == Estado.MUERTO or cantidad <= 0:
		return
	vida -= cantidad
	vida_cambiada.emit(maxi(vida, 0), vida_maxima)
	_destello()
	_actualizar_barra_vida()
	if jugador_vivo():
		_retroceso = jugador.global_position.direction_to(global_position) * _fuerza_retroceso()
	Efectos.texto_flotante(self, global_position + Vector2(0, -14), str(cantidad), Color(1, 1, 1))
	if vida <= 0:
		morir()
	else:
		AudioManager.reproducir_sfx("enemigo_golpe")

func _fuerza_retroceso() -> float:
	return 150.0

func morir() -> void:
	if estado == Estado.MUERTO:
		return
	cambiar_estado(Estado.MUERTO)
	velocity = Vector2.ZERO
	colision.set_deferred("disabled", true)
	hitbox.set_deferred("monitoring", false)
	AudioManager.reproducir_sfx_en("enemigo_muerte", global_position)
	Efectos.explosion(self, global_position, color_particulas, 16)
	GameManager.registrar_enemigo_derrotado(puntos, global_position + Vector2(0, -10))
	murio.emit(self)
	if _barra_fondo != null:
		_barra_fondo.hide()
		_barra_relleno.hide()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(sprite, "scale", Vector2(1.6, 0.2), 0.25)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.25)
	tween.chain().tween_callback(queue_free)

## Elimina al enemigo sin dar puntos (cuando muere el jefe se esfuman los que quedan).
func desvanecer() -> void:
	if estado == Estado.MUERTO:
		return
	cambiar_estado(Estado.MUERTO)
	colision.set_deferred("disabled", true)
	hitbox.set_deferred("monitoring", false)
	Efectos.explosion(self, global_position, color_particulas, 8)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_callback(queue_free)

func _destello() -> void:
	if _tween_destello != null and _tween_destello.is_running():
		_tween_destello.kill()
	_material.set_shader_parameter("flash_amount", 1.0)
	_tween_destello = create_tween()
	_tween_destello.tween_property(_material, "shader_parameter/flash_amount", 0.0, 0.15)

func _crear_barra_vida() -> void:
	var alto_sprite := 16.0
	if sprite.sprite_frames != null:
		var textura := sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
		if textura != null:
			alto_sprite = textura.get_height()
	_barra_fondo = ColorRect.new()
	_barra_fondo.color = Color(0.08, 0.06, 0.06, 0.85)
	_barra_fondo.size = Vector2(14, 3)
	_barra_fondo.position = Vector2(-7, sprite.position.y - alto_sprite / 2.0 - 5.0)
	_barra_fondo.z_index = 5
	_barra_fondo.visible = false
	add_child(_barra_fondo)
	_barra_relleno = ColorRect.new()
	_barra_relleno.color = Color(0.9, 0.25, 0.25)
	_barra_relleno.size = Vector2(12, 1)
	_barra_relleno.position = _barra_fondo.position + Vector2(1, 1)
	_barra_relleno.z_index = 6
	_barra_relleno.visible = false
	add_child(_barra_relleno)

func _actualizar_barra_vida() -> void:
	if _barra_fondo == null:
		return
	_barra_fondo.visible = true
	_barra_relleno.visible = true
	_barra_relleno.size.x = 12.0 * clampf(float(vida) / maxf(1.0, vida_maxima), 0.0, 1.0)
