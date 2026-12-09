extends Control
## Menú de la arena: crear partida (muestra el código), unirse con código o practicar solo.
##
## Flags de línea de comandos (después de "--"), útiles con "Depurar > Personalizar instancias":
##   --host            crea la partida al abrir
##   --join=CÓDIGO     se une al abrir (también acepta ip:puerto)
##   --practice        entra directo al modo práctica
##   --bot             el caballero local juega solo (para probar con dos instancias)
##   --no-upnp         no intenta abrir el puerto en el router

const TEXT_FONT: Font = preload("res://fonts/FantasyRPGtext (size 12).ttf")
const TITLE_FONT: Font = preload("res://fonts/FantasyRPGtitle (size 17).ttf")
const BUTTON_TEXTURES := {
	"normal": preload("res://assets/ui_assets(all_of_it)/Buttons/Button_03A_Normal.png"),
	"hover": preload("res://assets/ui_assets(all_of_it)/Buttons/Button_03A_Selected.png"),
	"pressed": preload("res://assets/ui_assets(all_of_it)/Buttons/Button_03A_Pressed.png"),
}
const PANEL_TEXTURE: Texture2D = preload("res://assets/ui_assets(all_of_it)/Background boxes/BGbox_05A.png")

var _root: Control
var _main_box: VBoxContainer
var _host_box: VBoxContainer
var _join_box: VBoxContainer
var _message: Label
var _code_label: Label
var _address_picker: OptionButton
var _address_hint: Label
var _host_status: Label
var _code_input: LineEdit
var _join_status: Label
var _connect_button: Button
var _addresses: Array[Dictionary] = []

func _enter_tree() -> void:
	ArenaNetwork.use_pixel_perfect_stretch(true)

func _exit_tree() -> void:
	ArenaNetwork.use_pixel_perfect_stretch(false)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color(0.09, 0.13, 0.09)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	_root = Control.new()
	add_child(_root)
	_build_ui()
	_layout()
	get_viewport().size_changed.connect(_layout)

	ArenaNetwork.addresses_changed.connect(_refresh_addresses)
	ArenaNetwork.peer_joined.connect(_on_peer_joined)
	ArenaNetwork.peer_left.connect(_on_peer_left)
	ArenaNetwork.connection_succeeded.connect(_on_connection_succeeded)
	ArenaNetwork.connection_failed.connect(_on_connection_failed)
	ArenaNetwork.notice.connect(func(text: String) -> void: _message.text = text)

	_show_main(ArenaNetwork.last_message)
	ArenaNetwork.last_message = ""
	_handle_command_line()

func _handle_command_line() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--host":
			_on_host_pressed()
		elif argument.begins_with("--join="):
			_show_join()
			_code_input.text = argument.trim_prefix("--join=")
			_on_connect_pressed()
		elif argument == "--practice":
			ArenaNetwork.start_practice()

func _layout() -> void:
	if not is_inside_tree():
		return
	var ui_scale := ArenaNetwork.pixel_scale_for(get_viewport_rect().size)
	_root.scale = Vector2.ONE * ui_scale
	_root.size = get_viewport_rect().size / ui_scale

# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	var center := CenterContainer.new()
	center.name = "Center"
	_root.add_child(center)
	# Anclado al _root: si se fija el tamaño a mano, al ocultar paneles no vuelve a encogerse y el menú se descentra.
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)

	var title := _label("DEEPER", TITLE_FONT, 17, Color(1.0, 0.85, 0.45))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 4)
	column.add_child(title)
	var subtitle := _label("Arena 1 vs 1", TEXT_FONT, 12, Color(0.95, 0.9, 0.8))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxTexture.new()
	panel_style.texture = PANEL_TEXTURE
	panel_style.set_texture_margin_all(8)
	panel_style.set_content_margin_all(7)
	panel.add_theme_stylebox_override("panel", panel_style)
	panel.custom_minimum_size = Vector2(300, 0)
	column.add_child(panel)

	var stack := VBoxContainer.new()
	panel.add_child(stack)

	# --- principal
	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 3)
	stack.add_child(_main_box)
	_main_box.add_child(_button("Crear partida", _on_host_pressed))
	_main_box.add_child(_button("Unirse con código", _show_join))
	_main_box.add_child(_button("Practicar solo", ArenaNetwork.start_practice))
	_main_box.add_child(_button("Pantalla completa (F11)", ArenaNetwork.toggle_fullscreen))
	_main_box.add_child(_button("Menú principal", _on_main_menu_pressed))
	_main_box.add_child(_button("Salir", ArenaNetwork.quit_game))

	# --- anfitrión
	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 2)
	stack.add_child(_host_box)
	_host_box.add_child(_dark_label("Comparte este código con tu rival:"))
	_code_label = _label("-----", TITLE_FONT, 17, Color(0.55, 0.25, 0.1))
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_label.add_theme_constant_override("outline_size", 0)
	_host_box.add_child(_code_label)
	_address_picker = OptionButton.new()
	_address_picker.add_theme_font_override("font", TEXT_FONT)
	_address_picker.add_theme_font_size_override("font_size", 12)
	# La lista desplegable es una ventana aparte y no hereda la escala x3.
	_address_picker.get_popup().add_theme_font_override("font", TEXT_FONT)
	_address_picker.get_popup().add_theme_font_size_override("font_size", 36)
	_address_picker.item_selected.connect(_on_address_selected)
	_host_box.add_child(_address_picker)
	_address_hint = _dark_label("")
	_address_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_address_hint.custom_minimum_size = Vector2(280, 0)
	_host_box.add_child(_address_hint)
	_host_status = _dark_label("Esperando rival...")
	_host_box.add_child(_host_status)
	var host_buttons := HBoxContainer.new()
	host_buttons.add_theme_constant_override("separation", 4)
	_host_box.add_child(host_buttons)
	var copy_button := _button("Copiar código", _on_copy_pressed)
	copy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_buttons.add_child(copy_button)
	var cancel_button := _button("Cancelar", _on_cancel_pressed)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_buttons.add_child(cancel_button)

	# --- unirse
	_join_box = VBoxContainer.new()
	_join_box.add_theme_constant_override("separation", 3)
	stack.add_child(_join_box)
	_join_box.add_child(_dark_label("Pega el código de tu rival:"))
	_code_input = LineEdit.new()
	_code_input.placeholder_text = "XXXXX-XXXXX"
	_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_input.add_theme_font_override("font", TEXT_FONT)
	_code_input.add_theme_font_size_override("font_size", 12)
	_code_input.text_submitted.connect(func(_text: String) -> void: _on_connect_pressed())
	_join_box.add_child(_code_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_join_box.add_child(row)
	var paste := _button("Pegar", _on_paste_pressed)
	paste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(paste)
	_connect_button = _button("Conectar", _on_connect_pressed)
	_connect_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_connect_button)
	_join_status = _dark_label("")
	_join_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_join_status.custom_minimum_size = Vector2(280, 0)
	_join_box.add_child(_join_status)
	_join_box.add_child(_button("Volver", _on_cancel_pressed))

	_message = _label("", TEXT_FONT, 12, Color(1.0, 0.6, 0.5))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(340, 0)
	column.add_child(_message)

func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.05))
	label.add_theme_constant_override("outline_size", 3)
	return label

func _dark_label(text: String) -> Label:
	var label := _label(text, TEXT_FONT, 12, Color(0.25, 0.14, 0.08))
	label.add_theme_constant_override("outline_size", 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label

func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 16)
	button.add_theme_font_override("font", TEXT_FONT)
	button.add_theme_font_size_override("font_size", 12)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, Color(0.25, 0.14, 0.08))
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxTexture.new()
		style.texture = BUTTON_TEXTURES["hover" if state == "focus" else state]
		style.set_texture_margin_all(4)
		style.set_content_margin_all(3)
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(on_pressed)
	return button

func _show_main(message: String = "") -> void:
	_main_box.visible = true
	_host_box.visible = false
	_join_box.visible = false
	_message.text = message

func _show_join() -> void:
	_main_box.visible = false
	_host_box.visible = false
	_join_box.visible = true
	_message.text = ""
	_join_status.text = ""
	_connect_button.disabled = false
	_code_input.grab_focus()

# ------------------------------------------------------------ anfitrión

func _on_host_pressed() -> void:
	var err := ArenaNetwork.host_game()
	if err != OK:
		_show_main("No se pudo crear la partida (puerto %d ocupado o bloqueado)." % ArenaNetwork.port)
		return
	_main_box.visible = false
	_join_box.visible = false
	_host_box.visible = true
	_message.text = ""
	_host_status.text = "Esperando rival..."
	_refresh_addresses()

func _refresh_addresses() -> void:
	if not _host_box.visible:
		return
	var previous_ip := ""
	if _address_picker.selected >= 0 and _address_picker.selected < _addresses.size():
		previous_ip = str(_addresses[_address_picker.selected]["ip"])
	_addresses = ArenaNetwork.get_host_addresses()
	_address_picker.clear()
	var select_index := 0
	for index in range(_addresses.size()):
		var entry := _addresses[index]
		_address_picker.add_item("%s  (%s)" % [entry["label"], entry["ip"]])
		if str(entry["ip"]) == previous_ip:
			select_index = index
	# Si UPnP acaba de funcionar, lo más útil es el código de internet.
	if ArenaNetwork.upnp_state == "ok" and previous_ip != ArenaNetwork.external_ip:
		select_index = 0
	if not _addresses.is_empty():
		_address_picker.select(select_index)
		_on_address_selected(select_index)
	for entry in _addresses:
		print("[arena] código %s → %s (%s)" % [entry["code"], entry["ip"], entry["label"]])

func _on_address_selected(index: int) -> void:
	if index < 0 or index >= _addresses.size():
		return
	var entry := _addresses[index]
	_code_label.text = str(entry["code"])
	var hint := ""
	match str(entry["label"]):
		"Internet (UPnP)":
			hint = "Tu router abrió el puerto: sirve por internet."
		"Red local (LAN)":
			hint = "Solo funciona en la misma red Wi-Fi/LAN."
		"Esta PC (pruebas)":
			hint = "Solo para probar dos ventanas en este PC."
		_:
			hint = "Ambos deben estar en la misma VPN."
	match ArenaNetwork.upnp_state:
		"searching":
			hint += "\nBuscando el router para jugar por internet..."
		"failed":
			hint += "\nEl router no permitió UPnP: por internet usa una VPN (Radmin, ZeroTier, Tailscale) o abre el puerto UDP %d." % ArenaNetwork.port
	_address_hint.text = hint

func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(_code_label.text)
	_host_status.text = "¡Código copiado! Esperando rival..."

func _on_peer_joined(_peer_id: int) -> void:
	if not _host_box.visible or not multiplayer.is_server():
		return
	_host_status.text = "¡Rival conectado! Empezando..."
	get_tree().create_timer(0.8).timeout.connect(ArenaNetwork.start_match)

func _on_peer_left(_peer_id: int) -> void:
	if _host_box.visible:
		_host_status.text = "El rival se fue. Esperando rival..."

# ------------------------------------------------------------- cliente

func _on_paste_pressed() -> void:
	_code_input.text = DisplayServer.clipboard_get().strip_edges()

func _on_connect_pressed() -> void:
	var code := _code_input.text.strip_edges()
	if ArenaNetwork.decode_code(code).is_empty():
		_join_status.text = "Ese código no es válido."
		return
	var err := ArenaNetwork.join_game(code)
	if err != OK:
		_join_status.text = "No se pudo iniciar la conexión."
		return
	_connect_button.disabled = true
	_join_status.text = "Conectando..."

func _on_connection_succeeded() -> void:
	_join_status.text = "¡Conectado! Esperando al anfitrión..."

func _on_connection_failed(reason: String) -> void:
	_connect_button.disabled = false
	_join_status.text = reason

## Vuelve al menú principal del juego (modo Supervivencia).
func _on_main_menu_pressed() -> void:
	ArenaNetwork.close_session()
	GameManager.ir_al_menu()

func _on_cancel_pressed() -> void:
	ArenaNetwork.close_session()
	_show_main()
