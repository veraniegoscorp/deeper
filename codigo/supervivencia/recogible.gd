extends Area2D
## Objeto que sueltan los enemigos o que aparece como recompensa. Se recoge al tocarlo.
##   "moneda"  -> +5 puntos (fuente de puntos extra, además de los enemigos).
##   "corazon" -> cura vida (ítem de curación).
##   "mejora"  -> power-up de data/arenaItems.json (velocidad, vel. de ataque, daño...).
##   "item"    -> arma o poción que va a la hotbar (arma alternativa).

const TEXTURA_MONEDA: Texture2D = preload("res://assets/efectos/moneda.png")
const PUNTOS_MONEDA := 5
const CURACION_CORAZON := 20
const DURACION := 14.0
const RADIO_IMAN := 40.0

var tipo: String = "moneda"
var item_id: String = ""
## Las recompensas de fin de oleada no desaparecen.
var permanente: bool = false

var _tiempo: float = 0.0
var _recogido: bool = false
var _jugador: Node2D

@onready var sprite: Sprite2D = $Sprite

func _ready() -> void:
	body_entered.connect(_on_cuerpo_entra)
	_jugador = get_tree().get_first_node_in_group("jugador")
	match tipo:
		"moneda":
			sprite.texture = TEXTURA_MONEDA
			sprite.hframes = 4
		"corazon":
			sprite.hframes = 1
			sprite.texture = _icono("corazon")
		_:
			sprite.hframes = 1
			sprite.texture = _icono(item_id)
			# Brillo para que se note que es especial.
			var brillo := create_tween().set_loops()
			brillo.tween_property(sprite, "modulate", Color(1.4, 1.4, 1.1), 0.5)
			brillo.tween_property(sprite, "modulate", Color.WHITE, 0.5)
	# Pequeño salto al aparecer.
	sprite.position.y = -10.0
	var salto := create_tween()
	salto.tween_property(sprite, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func _icono(id: String) -> Texture2D:
	var datos: Dictionary = Jsondata.item_data.get(id, {})
	var ruta := str(datos.get("icon_path", ""))
	if ruta.is_empty() or not ResourceLoader.exists(ruta):
		printerr("Sin icono para el objeto: ", id)
		return TEXTURA_MONEDA
	return load(ruta) as Texture2D

func _physics_process(delta: float) -> void:
	_tiempo += delta
	if tipo == "moneda":
		sprite.frame = int(_tiempo * 8.0) % 4
	# Las monedas y corazones se acercan solos al jugador cuando está cerca (imán).
	if tipo in ["moneda", "corazon"] and _jugador != null and is_instance_valid(_jugador) and _tiempo > 0.4:
		var distancia := global_position.distance_to(_jugador.global_position)
		if distancia < RADIO_IMAN:
			global_position = global_position.move_toward(_jugador.global_position + Vector2(0, 6),
				(RADIO_IMAN - distancia + 30.0) * 4.0 * delta)
	if permanente:
		return
	if _tiempo > DURACION - 3.0:
		visible = int(_tiempo * 8.0) % 2 == 0
	if _tiempo >= DURACION:
		queue_free()

func _on_cuerpo_entra(cuerpo: Node2D) -> void:
	if _recogido or not cuerpo is JugadorSupervivencia or not cuerpo.esta_vivo:
		return
	var jugador := cuerpo as JugadorSupervivencia
	var recogido := false
	match tipo:
		"moneda":
			GameManager.sumar_puntos(PUNTOS_MONEDA, global_position + Vector2(0, -8))
			AudioManager.reproducir_sfx("moneda")
			recogido = true
		"corazon":
			recogido = jugador.curar(CURACION_CORAZON)
		"mejora":
			recogido = jugador.aplicar_mejora(item_id)
		"item":
			# Va a la hotbar; si está llena, al inventario (E).
			var casilla := PlayerInventory.add_item_to_hotbar(item_id, 1)
			recogido = true
			AudioManager.reproducir_sfx("mejora", 0.0)
			Efectos.texto_flotante(self, global_position + Vector2(0, -14), "¡" + item_id.capitalize() + "!",
				Color(1.0, 0.85, 0.35), true)
			# Si es un arma, se equipa al tiro.
			var datos: Dictionary = Jsondata.item_data.get(item_id, {})
			if casilla >= 0 and str(datos.get("itemcategory", "")) in ["melee", "range"]:
				PlayerInventory.select_hotbar_slot(casilla)
	if not recogido:
		return
	_recogido = true
	Efectos.explosion(self, global_position, Color(1.0, 0.9, 0.5), 8)
	queue_free()
