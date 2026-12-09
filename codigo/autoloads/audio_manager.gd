extends Node
## AudioManager (Autoload): música de fondo, efectos de sonido y volumen de los buses.
##
## - La música vive aquí, no en las escenas: al recargar o cambiar de escena NO se reinicia.
##   Si se pide la misma pista que ya suena, se ignora; si es otra, se hace un fundido cruzado con Tween.
## - Los reproductores de música envían al bus "Music" y los efectos al bus "SFX"
##   (los buses están en default_bus_layout.tres, panel Audio del editor).
## - Los efectos posicionales (AudioStreamPlayer2D) se crean en la escena actual con reproducir_sfx_en().
## - El volumen de cada bus se guarda en user://opciones.cfg y se carga al iniciar el juego.

const BUS_MUSICA := &"Music"
const BUS_SFX := &"SFX"
const RUTA_OPCIONES := "user://opciones.cfg"
const VOLUMEN_POR_DEFECTO := {"Music": 0.7, "SFX": 0.8}
const CANALES_SFX := 10

const MUSICA := {
	"menu": preload("res://assets/audio/musica/menu.ogg"),
	"juego": preload("res://assets/audio/musica/juego.ogg"),
	"jefe": preload("res://assets/audio/musica/jefe.ogg"),
}

const SFX := {
	"espada": preload("res://assets/audio/sfx/espada.wav"),
	"arco": preload("res://assets/audio/sfx/arco.wav"),
	"jugador_herido": preload("res://assets/audio/sfx/jugador_herido.wav"),
	"enemigo_golpe": preload("res://assets/audio/sfx/enemigo_golpe.wav"),
	"enemigo_muerte": preload("res://assets/audio/sfx/enemigo_muerte.wav"),
	"moneda": preload("res://assets/audio/sfx/moneda.wav"),
	"disparo_enemigo": preload("res://assets/audio/sfx/disparo_enemigo.wav"),
	"oleada": preload("res://assets/audio/sfx/oleada.wav"),
	"jefe_rugido": preload("res://assets/audio/sfx/jefe_rugido.wav"),
	"jefe_golpe": preload("res://assets/audio/sfx/jefe_golpe.wav"),
	"mejora": preload("res://assets/audio/sfx/mejora.wav"),
	"curacion": preload("res://assets/audio/sfx/curacion.wav"),
	"victoria": preload("res://assets/audio/sfx/victoria.wav"),
	"derrota": preload("res://assets/audio/sfx/derrota.wav"),
	"clic": preload("res://assets/audio/sfx/clic.wav"),
	"combo": preload("res://assets/audio/sfx/combo.wav"),
}

## Volumen lineal (0..1) de cada bus, tal como lo muestran los HSlider de opciones.
var volumenes: Dictionary = VOLUMEN_POR_DEFECTO.duplicate()

var _musica_actual: AudioStreamPlayer
var _musica_anterior: AudioStreamPlayer
var _nombre_musica: String = ""
var _tween_musica: Tween
var _canales: Array[AudioStreamPlayer] = []
var _siguiente_canal: int = 0

func _ready() -> void:
	# Sigue sonando con el juego en pausa (menú de pausa, clics de botones).
	process_mode = Node.PROCESS_MODE_ALWAYS
	for nombre in ["MusicaA", "MusicaB"]:
		var reproductor := AudioStreamPlayer.new()
		reproductor.name = nombre
		reproductor.bus = BUS_MUSICA
		add_child(reproductor)
	_musica_actual = $MusicaA
	_musica_anterior = $MusicaB
	for i in range(CANALES_SFX):
		var canal := AudioStreamPlayer.new()
		canal.bus = BUS_SFX
		add_child(canal)
		_canales.append(canal)
	cargar_opciones()

# ------------------------------------------------------------ música

## Cambia la música con un fundido cruzado. Si ya suena esa pista no hace nada (no se reinicia).
func reproducir_musica(nombre: String, duracion_fundido: float = 1.2) -> void:
	if nombre == _nombre_musica and _musica_actual.playing:
		return
	if not MUSICA.has(nombre):
		printerr("No existe la música: ", nombre)
		return
	_nombre_musica = nombre
	var stream: AudioStream = MUSICA[nombre]
	if stream is AudioStreamOggVorbis:
		stream.loop = true

	# El que sonaba pasa a ser el "anterior" y se apaga; el otro reproductor entra con la nueva pista.
	var temporal := _musica_anterior
	_musica_anterior = _musica_actual
	_musica_actual = temporal
	_musica_actual.stream = stream
	_musica_actual.volume_db = -60.0
	_musica_actual.play()

	if _tween_musica != null and _tween_musica.is_running():
		_tween_musica.kill()
	_tween_musica = create_tween().set_parallel(true)
	_tween_musica.tween_method(_fijar_volumen.bind(_musica_actual), 0.0, 1.0, duracion_fundido)
	if _musica_anterior.playing:
		var inicio := db_to_linear(_musica_anterior.volume_db)
		_tween_musica.tween_method(_fijar_volumen.bind(_musica_anterior), inicio, 0.0, duracion_fundido)
		_tween_musica.chain().tween_callback(_musica_anterior.stop)

## Baja la música hasta silenciarla (por ejemplo, en la pantalla de derrota).
func detener_musica(duracion_fundido: float = 1.0) -> void:
	_nombre_musica = ""
	if _tween_musica != null and _tween_musica.is_running():
		_tween_musica.kill()
	_tween_musica = create_tween()
	var inicio := db_to_linear(_musica_actual.volume_db)
	_tween_musica.tween_method(_fijar_volumen.bind(_musica_actual), inicio, 0.0, duracion_fundido)
	_tween_musica.tween_callback(_musica_actual.stop)

func _fijar_volumen(valor_lineal: float, reproductor: AudioStreamPlayer) -> void:
	reproductor.volume_db = linear_to_db(maxf(valor_lineal, 0.0001))

# ------------------------------------------------------------ efectos

## Efecto no posicional (interfaz, jugador). variacion_tono evita que suene repetitivo.
func reproducir_sfx(nombre: String, variacion_tono: float = 0.08, tono: float = 1.0) -> void:
	if not SFX.has(nombre):
		printerr("No existe el efecto de sonido: ", nombre)
		return
	var canal := _canales[_siguiente_canal]
	_siguiente_canal = (_siguiente_canal + 1) % _canales.size()
	canal.stream = SFX[nombre]
	canal.pitch_scale = tono * randf_range(1.0 - variacion_tono, 1.0 + variacion_tono)
	canal.play()

## Efecto posicional: se oye más fuerte y en el lado correcto según dónde ocurre respecto a la cámara.
func reproducir_sfx_en(nombre: String, posicion: Vector2, variacion_tono: float = 0.08) -> void:
	if not SFX.has(nombre):
		printerr("No existe el efecto de sonido: ", nombre)
		return
	var escena := get_tree().current_scene
	if escena == null:
		return
	var reproductor := AudioStreamPlayer2D.new()
	reproductor.stream = SFX[nombre]
	reproductor.bus = BUS_SFX
	reproductor.max_distance = 420.0
	reproductor.attenuation = 1.5
	reproductor.pitch_scale = randf_range(1.0 - variacion_tono, 1.0 + variacion_tono)
	reproductor.finished.connect(reproductor.queue_free)
	escena.add_child(reproductor)
	reproductor.global_position = posicion
	reproductor.play()

# ------------------------------------------------------------ volumen

## Lo llaman los HSlider del menú de opciones (valor lineal 0..1).
func fijar_volumen_bus(bus: String, valor_lineal: float, guardar: bool = true) -> void:
	var indice := AudioServer.get_bus_index(bus)
	if indice < 0:
		printerr("No existe el bus de audio: ", bus)
		return
	valor_lineal = clampf(valor_lineal, 0.0, 1.0)
	volumenes[bus] = valor_lineal
	AudioServer.set_bus_volume_db(indice, linear_to_db(maxf(valor_lineal, 0.0001)))
	AudioServer.set_bus_mute(indice, valor_lineal <= 0.001)
	if guardar:
		guardar_opciones()

func obtener_volumen_bus(bus: String) -> float:
	return float(volumenes.get(bus, 1.0))

func guardar_opciones() -> void:
	var archivo := ConfigFile.new()
	# Se carga primero para no borrar otras claves guardadas en el mismo archivo.
	archivo.load(RUTA_OPCIONES)
	for bus in volumenes:
		archivo.set_value("audio", bus, volumenes[bus])
	var error := archivo.save(RUTA_OPCIONES)
	if error != OK:
		printerr("No se pudieron guardar las opciones: ", error_string(error))

func cargar_opciones() -> void:
	var archivo := ConfigFile.new()
	archivo.load(RUTA_OPCIONES)  # si no existe todavía, se usan los valores por defecto
	for bus in VOLUMEN_POR_DEFECTO:
		var valor := float(archivo.get_value("audio", bus, VOLUMEN_POR_DEFECTO[bus]))
		fijar_volumen_bus(bus, valor, false)
