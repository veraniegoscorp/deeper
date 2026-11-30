extends Node
## Autoload "ArenaNetwork": conexión 1v1 por ENet, códigos de partida y cambio de escenas.
##
## El código de partida empaqueta IPv4 + puerto (48 bits) en 10 caracteres base32
## (alfabeto Crockford), por ejemplo "3J8QK-0V4ZM". El anfitrión intenta abrir el
## puerto en el router con UPnP para poder jugar por internet sin configurar nada.

signal addresses_changed
signal connection_succeeded
signal connection_failed(reason: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal client_arena_ready(peer_id: int)
## Aviso corto para mostrar en el menú o en el HUD de la arena.
signal notice(text: String)

const ARENA_SCENE := "res://escenas/arena/arena.tscn"
const MENU_SCENE := "res://escenas/arena/arena_menu.tscn"
const DEFAULT_PORT := 24680
const MAX_CLIENTS := 1
const CONNECT_TIMEOUT := 8.0
const UPNP_LEASE_SECONDS := 4 * 60 * 60
const CODE_ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

var port: int = DEFAULT_PORT
var practice_mode: bool = false
## Mensaje que el menú muestra al volver (desconexiones, errores).
var last_message: String = ""
## Flags de desarrollo leídos de la línea de comandos (después de "--").
var debug_bot: bool = false
var upnp_enabled: bool = true

var external_ip: String = ""
var upnp_state: String = "idle" # idle | searching | ok | failed
var _upnp: UPNP
var _upnp_thread: Thread
var _upnp_mapped_port: int = 0
var _ready_peers: Dictionary = {}
var _connect_timer: SceneTreeTimer
var _closing: bool = false

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	debug_bot = "--bot" in OS.get_cmdline_user_args()
	upnp_enabled = not "--no-upnp" in OS.get_cmdline_user_args()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_cleanup_upnp(true)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()

## F11 o el botón del menú. Al ejecutar el juego incrustado en el editor, Godot no permite
## pantalla completa: hay que ejecutarlo en ventana aparte o exportado.
func toggle_fullscreen() -> void:
	if Engine.is_embedded_in_editor():
		notice.emit("Pantalla completa no disponible con el juego incrustado en el editor. En la pestaña Game, desactiva \"Embed Game on Next Play\".")
		return
	if DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _exit_tree() -> void:
	_cleanup_upnp(true)

## Cierra la sesión (y el puerto UPnP) antes de salir del juego.
func quit_game() -> void:
	close_session()
	_cleanup_upnp(true)
	get_tree().quit()

# ---------------------------------------------------------------- sesión

func host_game() -> Error:
	close_session()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		printerr("No se pudo crear el servidor en el puerto ", port, ": ", error_string(err))
		return err
	multiplayer.multiplayer_peer = peer
	practice_mode = false
	_ready_peers.clear()
	_start_upnp()
	addresses_changed.emit()
	return OK

func join_game(code: String) -> Error:
	var target := decode_code(code)
	if target.is_empty():
		return ERR_INVALID_PARAMETER
	close_session()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(str(target["ip"]), int(target["port"]))
	if err != OK:
		printerr("No se pudo crear el cliente: ", error_string(err))
		return err
	multiplayer.multiplayer_peer = peer
	practice_mode = false
	_connect_timer = get_tree().create_timer(CONNECT_TIMEOUT)
	_connect_timer.timeout.connect(_on_connect_timeout.bind(peer))
	return OK

func start_practice() -> void:
	close_session()
	practice_mode = true
	get_tree().change_scene_to_file.call_deferred(ARENA_SCENE)

## Lo llama el anfitrión cuando el rival ya está conectado.
func start_match() -> void:
	if not multiplayer.is_server():
		return
	_rpc_load_arena.rpc()

func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func close_session() -> void:
	_closing = true
	_connect_timer = null
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_ready_peers.clear()
	_cleanup_upnp(false)
	_closing = false

func leave_to_menu(message: String = "") -> void:
	last_message = message
	practice_mode = false
	close_session()
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)

## La arena y su menú desactivan el escalado de contenido: el viewport mide lo mismo que la ventana
## y la cámara y el HUD usan escalas enteras (pixel_scale_for), así el pixel art y la fuente pixel
## se ven nítidos a cualquier resolución. Con el escalado fraccionario del proyecto (canvas_items),
## a 1080p todo se escala x1.67 y el texto sin suavizado se deforma.
## La historia conserva el modo del proyecto: cada escena de la arena lo restaura al salir.
var _project_scale_mode: int = -1

func use_pixel_perfect_stretch(enabled: bool) -> void:
	var window := get_tree().root
	if _project_scale_mode < 0:
		_project_scale_mode = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED if enabled else _project_scale_mode

## Escala entera de la interfaz y zoom de la cámara de la arena: 3 a 648 px de alto, 5 a 1080 px...
static func pixel_scale_for(viewport_size: Vector2) -> float:
	return maxf(2.0, roundf(viewport_size.y / 216.0))

## IDs de los jugadores ordenados: el anfitrión (1) siempre es el jugador 1.
func get_player_ids() -> Array[int]:
	var ids: Array[int] = [1]
	if is_online() or multiplayer.is_server():
		for id in multiplayer.get_peers():
			if id != 1:
				ids.append(id)
	ids.sort()
	return ids

# ------------------------------------------------- arranque de la arena

@rpc("authority", "call_local", "reliable")
func _rpc_load_arena() -> void:
	practice_mode = false
	_ready_peers.clear()
	get_tree().change_scene_to_file.call_deferred(ARENA_SCENE)

## La arena lo llama al terminar su _ready. El servidor espera a todos antes de generar.
func notify_arena_loaded() -> void:
	if multiplayer.is_server():
		_ready_peers[1] = true
	else:
		_rpc_arena_loaded.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_arena_loaded() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_ready_peers[sender] = true
	client_arena_ready.emit(sender)

func is_peer_ready(peer_id: int) -> bool:
	return _ready_peers.has(peer_id)

# ---------------------------------------------------------- callbacks

func _on_peer_connected(peer_id: int) -> void:
	peer_joined.emit(peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
	if _closing:
		return
	_ready_peers.erase(peer_id)
	peer_left.emit(peer_id)
	if _is_in_arena():
		# Diferido: cambiar el peer dentro de su propia señal hace crashear al motor.
		leave_to_menu.call_deferred("El rival se desconectó.")

func _on_connected_to_server() -> void:
	_connect_timer = null
	connection_succeeded.emit()

func _on_connection_failed() -> void:
	_connect_timer = null
	close_session.call_deferred()
	connection_failed.emit("No se pudo conectar. Revisa el código y que el anfitrión siga esperando.")

func _on_connect_timeout(peer: MultiplayerPeer) -> void:
	if _connect_timer == null or multiplayer.multiplayer_peer != peer:
		return
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		return
	close_session()
	connection_failed.emit("Tiempo de espera agotado. El anfitrión no respondió.")

func _on_server_disconnected() -> void:
	if _closing:
		return
	leave_to_menu.call_deferred("Se perdió la conexión con el anfitrión.")

func _is_in_arena() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == ARENA_SCENE

# ------------------------------------------------------------ códigos

static func encode_code(ip: String, code_port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var value := 0
	for part in parts:
		value = (value << 8) | (int(part) & 0xFF)
	value = (value << 16) | (code_port & 0xFFFF)
	var chars := ""
	for i in range(10):
		chars = CODE_ALPHABET[value & 31] + chars
		value >>= 5
	return chars.substr(0, 5) + "-" + chars.substr(5)

## Acepta un código "XXXXX-XXXXX", o "ip:puerto" / "ip" escritos a mano.
static func decode_code(raw_code: String) -> Dictionary:
	var text := raw_code.strip_edges()
	if text.is_valid_ip_address() and text.count(".") == 3:
		return {"ip": text, "port": DEFAULT_PORT}
	if text.count(":") == 1:
		var pieces := text.split(":")
		if pieces[0].is_valid_ip_address() and pieces[1].is_valid_int():
			return {"ip": pieces[0], "port": int(pieces[1])}

	var cleaned := ""
	for character in text.to_upper():
		match character:
			"-", " ":
				continue
			"O":
				cleaned += "0"
			"I", "L":
				cleaned += "1"
			_:
				cleaned += character
	if cleaned.length() != 10:
		return {}
	var value := 0
	for character in cleaned:
		var digit := CODE_ALPHABET.find(character)
		if digit < 0:
			return {}
		value = (value << 5) | digit
	var code_port := value & 0xFFFF
	value >>= 16
	var octets: PackedStringArray = []
	for shift in [24, 16, 8, 0]:
		octets.append(str((value >> shift) & 0xFF))
	if code_port == 0:
		return {}
	return {"ip": ".".join(octets), "port": code_port}

## Direcciones por las que el rival podría conectarse, de más a menos probable.
func get_host_addresses() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not external_ip.is_empty():
		result.append({"label": "Internet (UPnP)", "ip": external_ip, "priority": 0})
	for address in IP.get_local_addresses():
		if address.contains(":") or not address.is_valid_ip_address():
			continue
		if address.begins_with("127.") or address.begins_with("169.254."):
			continue
		result.append(_describe_address(address))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) < int(b["priority"]))
	result.append({"label": "Esta PC (pruebas)", "ip": "127.0.0.1", "priority": 9})
	for entry in result:
		entry["code"] = encode_code(str(entry["ip"]), port)
	return result

static func _describe_address(address: String) -> Dictionary:
	var octets := address.split(".")
	var a := int(octets[0])
	var b := int(octets[1])
	if a == 26:
		return {"label": "Radmin VPN", "ip": address, "priority": 1}
	if a == 25:
		return {"label": "Hamachi", "ip": address, "priority": 1}
	if a == 100 and b >= 64 and b <= 127:
		return {"label": "Tailscale / VPN", "ip": address, "priority": 1}
	if a == 10 or a == 192 and b == 168 or a == 172 and b >= 16 and b <= 31:
		return {"label": "Red local (LAN)", "ip": address, "priority": 2}
	return {"label": "Red", "ip": address, "priority": 3}

static func is_public_ip(address: String) -> bool:
	if not address.is_valid_ip_address() or address.contains(":"):
		return false
	var octets := address.split(".")
	var a := int(octets[0])
	var b := int(octets[1])
	if a == 0 or a == 10 or a == 127 or a >= 224:
		return false
	if a == 100 and b >= 64 and b <= 127:
		return false
	if a == 169 and b == 254:
		return false
	if a == 172 and b >= 16 and b <= 31:
		return false
	if a == 192 and b == 168:
		return false
	return true

# --------------------------------------------------------------- UPnP

func _start_upnp() -> void:
	if _upnp_thread != null or not upnp_enabled:
		return
	external_ip = ""
	upnp_state = "searching"
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_worker.bind(port))

func _upnp_worker(mapping_port: int) -> void:
	var upnp := UPNP.new()
	var ip := ""
	var mapped := false
	var discover_result := upnp.discover(2000, 2, "InternetGatewayDevice")
	if discover_result == UPNP.UPNP_RESULT_SUCCESS and upnp.get_gateway() != null \
			and upnp.get_gateway().is_valid_gateway():
		# Con duración el mapeo caduca solo si el juego se cierra de golpe; algunos routers
		# (IGD v1) solo aceptan duración 0, así que se reintenta sin ella.
		var result := upnp.add_port_mapping(mapping_port, mapping_port, "Deeper Arena", "UDP", UPNP_LEASE_SECONDS)
		if result != UPNP.UPNP_RESULT_SUCCESS:
			result = upnp.add_port_mapping(mapping_port, mapping_port, "Deeper Arena", "UDP", 0)
		if result == UPNP.UPNP_RESULT_SUCCESS:
			mapped = true
			ip = upnp.query_external_address()
	_on_upnp_finished.call_deferred(upnp, ip, mapped, mapping_port)

func _on_upnp_finished(upnp: UPNP, ip: String, mapped: bool, mapping_port: int) -> void:
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if not multiplayer.is_server() or not is_instance_valid(multiplayer.multiplayer_peer) \
			or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		# La sesión se cerró mientras se buscaba el router: deshacer el mapeo.
		if mapped:
			upnp.delete_port_mapping(mapping_port, "UDP")
		upnp_state = "idle"
		return
	_upnp = upnp if mapped else null
	_upnp_mapped_port = mapping_port if mapped else 0
	if mapped and is_public_ip(ip):
		external_ip = ip
		upnp_state = "ok"
	else:
		upnp_state = "failed"
	addresses_changed.emit()

func _cleanup_upnp(blocking: bool) -> void:
	if _upnp_thread != null and blocking:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if _upnp != null and _upnp_mapped_port != 0:
		_upnp.delete_port_mapping(_upnp_mapped_port, "UDP")
		print("[arena] puerto UPnP %d cerrado" % _upnp_mapped_port)
	_upnp = null
	_upnp_mapped_port = 0
	external_ip = ""
	if _upnp_thread == null:
		upnp_state = "idle"
