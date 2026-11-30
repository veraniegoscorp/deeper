class_name ArenaHUD
extends CanvasLayer
## HUD de la arena.
## - Orbes de vida y energía del jugador local (los mismos assets del HUD de la historia) junto a la hotbar.
## - Panel arriba a la derecha con la vida y las rondas del rival (la vida propia está en los orbes).
## - Marcador, mejoras activas, anuncios de ronda y avisos.
## - Controles abajo a la derecha: se ocultan solos a los 15 s y vuelven con F1.
## - Flechas rojas en el borde de la pantalla apuntando al rival y a los enemigos que no se ven.
## Casi todo va dentro de un Control con escala entera (x3 a 648 px de alto) para que la fuente pixel se vea grande y nítida.

const TEXT_FONT: Font = preload("res://fonts/FantasyRPGtext (size 12).ttf")
const TITLE_FONT: Font = preload("res://fonts/FantasyRPGtitle (size 17).ttf")
const ORB_EMPTY: Texture2D = preload("res://assets/user_interface/Orb_Frame_Empty.png")
const ORB_HEALTH: Texture2D = preload("res://assets/user_interface/Orb_HP.png")
const ORB_ENERGY: Texture2D = preload("res://assets/user_interface/Orb_MP.png")
const FRAME_LEFT: Texture2D = preload("res://assets/user_interface/DecoratedFrame1_Left.png")
const FRAME_RIGHT: Texture2D = preload("res://assets/user_interface/DecoratedFrame1_Right.png")
const ICON_SPEED: Texture2D = preload("res://assets/ui_assets(all_of_it)/Mini icons/Icon_11.png")
const ICON_ATTACK_SPEED: Texture2D = preload("res://assets/ui_assets(all_of_it)/Mini icons/Icon_23.png")
const ICON_DAMAGE: Texture2D = preload("res://assets/ui_assets(all_of_it)/Mini icons/Icon_01.png")
const STAR_FULL: Texture2D = preload("res://assets/ui_assets(all_of_it)/Mini icons/Icon_01.png")
const STAR_EMPTY: Texture2D = preload("res://assets/ui_assets(all_of_it)/Mini icons/Icon_02.png")

const PANEL_WIDTH := 116.0
const ORB_SIZE := 48.0
## Desplazamiento de los marcos decorados respecto al orbe para que su anillo dorado coincida.
const FRAME_LEFT_OFFSET := Vector2(-32, -15)
const FRAME_RIGHT_OFFSET := Vector2(0, -15)
const ORB_EDGE_MARGIN := 34.0
const RIVAL_ARROW_SIZE := 26.0
const ENEMY_ARROW_SIZE := 15.0
const CONTROLS_SECONDS := 15.0
const CONTROLS_TEXT := """WASD: moverse
Clic izq.: atacar / minar
Clic der.: usar objeto
Espacio / Shift: dash
1-5: objeto    E: inventario
F11: pantalla completa
F1: controles    Esc: salir"""

var arena: ArenaGame
var _root: Control
var _indicators: Control
var _panels: Array[Dictionary] = []
var _round_label: Label
var _banner: Label
var _toast: Label
var _score_label: Label
var _controls_panel: PanelContainer
var _controls_tween: Tween
var _health_orb: Dictionary
var _energy_orb: Dictionary
var _stats_box: VBoxContainer
var _stat_labels: Array[Label] = []
var _banner_tween: Tween
var _toast_tween: Tween
var _countdown_tween: Tween
var _time: float = 0.0

func _ready() -> void:
	layer = 5
	_indicators = Control.new()
	_indicators.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicators.draw.connect(_draw_indicators)
	add_child(_indicators)

	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_root)

	for index in range(2):
		_panels.append(_build_player_panel(index))
	_health_orb = _build_orb(ORB_HEALTH, FRAME_LEFT, FRAME_LEFT_OFFSET)
	_energy_orb = _build_orb(ORB_ENERGY, FRAME_RIGHT, FRAME_RIGHT_OFFSET)
	_build_stats()

	_round_label = _make_label(TITLE_FONT, 17, Color(1.0, 0.92, 0.75))
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_round_label)

	_toast = _make_label(TEXT_FONT, 12, Color(1.0, 0.95, 0.8))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.modulate.a = 0.0
	_root.add_child(_toast)

	_banner = _make_label(TITLE_FONT, 17, Color.WHITE)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.visible = false
	_root.add_child(_banner)

	_score_label = _make_label(TEXT_FONT, 12, Color(1.0, 0.95, 0.85))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_score_label)

	_controls_panel = PanelContainer.new()
	var controls_style := StyleBoxFlat.new()
	controls_style.bg_color = Color(0.08, 0.06, 0.05, 0.72)
	controls_style.set_corner_radius_all(2)
	controls_style.set_content_margin_all(3)
	_controls_panel.add_theme_stylebox_override("panel", controls_style)
	_controls_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var controls_label := _make_label(TEXT_FONT, 12, Color(0.95, 0.93, 0.85))
	controls_label.text = CONTROLS_TEXT
	controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_controls_panel.add_child(controls_label)
	_root.add_child(_controls_panel)

	_layout()
	get_viewport().size_changed.connect(_layout)
	show_controls()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("show_controls"):
		show_controls()

## Muestra los controles y los oculta solos tras CONTROLS_SECONDS.
func show_controls() -> void:
	if _controls_tween != null and _controls_tween.is_running():
		_controls_tween.kill()
	_controls_panel.visible = true
	_controls_panel.modulate.a = 1.0
	_controls_tween = create_tween()
	_controls_tween.tween_interval(CONTROLS_SECONDS)
	_controls_tween.tween_property(_controls_panel, "modulate:a", 0.0, 0.6)
	_controls_tween.tween_callback(_controls_panel.hide)

func _layout() -> void:
	if not is_inside_tree():
		return
	var screen := get_viewport().get_visible_rect().size
	_indicators.size = screen
	var ui_scale := ArenaNetwork.pixel_scale_for(screen)
	_root.scale = Vector2.ONE * ui_scale
	var size := screen / ui_scale
	_root.size = size
	# Solo se ve el panel del rival; ambos van en la misma esquina.
	for panel_data in _panels:
		(panel_data["panel"] as Control).position = Vector2(size.x - PANEL_WIDTH - 4, 4)
	_round_label.position = Vector2(size.x / 2.0 - 70, 3)
	_round_label.size = Vector2(140, 20)
	_score_label.position = Vector2(size.x / 2.0 - 70, 22)
	_score_label.size = Vector2(140, 12)
	_toast.position = Vector2(20, 40)
	_toast.size = Vector2(size.x - 40, 30)
	_banner.position = Vector2(0, size.y * 0.2)
	_banner.size = Vector2(size.x, size.y * 0.36)
	var orb_y := size.y - (FRAME_LEFT.get_height() + FRAME_LEFT_OFFSET.y) - 2.0
	(_health_orb["holder"] as Control).position = Vector2(ORB_EDGE_MARGIN, orb_y)
	(_energy_orb["holder"] as Control).position = Vector2(size.x - ORB_SIZE - ORB_EDGE_MARGIN, orb_y)
	_stats_box.position = Vector2(4, orb_y + FRAME_LEFT_OFFSET.y - 36)
	# Encima del orbe de energía, pegado al borde derecho.
	_controls_panel.reset_size()
	var controls_size := _controls_panel.get_combined_minimum_size()
	_controls_panel.position = Vector2(size.x - controls_size.x - 4, orb_y + FRAME_RIGHT_OFFSET.y - controls_size.y - 2)

func _process(delta: float) -> void:
	_time += delta
	if arena == null:
		return
	for index in range(_panels.size()):
		_update_panel(index)

	var local := arena.get_local_knight()
	(_health_orb["holder"] as Control).visible = local != null
	(_energy_orb["holder"] as Control).visible = local != null
	_stats_box.visible = local != null
	if local != null:
		_set_orb(_health_orb, local.health, local.max_health)
		_set_orb(_energy_orb, local.energy, local.max_energy)
		_stat_labels[0].text = "x%.2f" % local.speed_multiplier
		_stat_labels[1].text = "x%.2f" % local.attack_speed_multiplier
		_stat_labels[2].text = "+%d" % local.damage_bonus

	if arena.round_number > 0:
		_round_label.text = "Práctica" if ArenaNetwork.practice_mode else "Ronda %d" % arena.round_number
	_score_label.visible = not ArenaNetwork.practice_mode and local != null
	if _score_label.visible:
		var my_wins: int = arena.scores[local.player_index] if local.player_index < arena.scores.size() else 0
		var rival_index := 1 - local.player_index
		var rival_wins: int = arena.scores[rival_index] if rival_index >= 0 and rival_index < arena.scores.size() else 0
		_score_label.text = "Tú %d  -  %d Rival" % [my_wins, rival_wins]
	_indicators.queue_redraw()

func _update_panel(index: int) -> void:
	var panel_data := _panels[index]
	var knight := arena.get_knight_by_index(index)
	(panel_data["panel"] as Control).visible = knight != null and not knight.is_local()
	if knight == null or knight.is_local():
		return
	(panel_data["name"] as Label).text = "Rival · " + arena.player_name(index)
	var health_bar := panel_data["health"] as ProgressBar
	health_bar.max_value = knight.max_health
	health_bar.value = knight.health
	var stars: HBoxContainer = panel_data["stars"]
	var rounds_to_win := int(arena.config.get("rounds_to_win", 3))
	stars.visible = not ArenaNetwork.practice_mode
	while stars.get_child_count() < rounds_to_win:
		var star := TextureRect.new()
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.custom_minimum_size = Vector2(8, 8)
		stars.add_child(star)
	var wins: int = arena.scores[index] if index < arena.scores.size() else 0
	for star_index in range(stars.get_child_count()):
		(stars.get_child(star_index) as TextureRect).texture = STAR_FULL if star_index < wins else STAR_EMPTY

func _set_orb(orb: Dictionary, value: int, max_value: int) -> void:
	var bar := orb["bar"] as TextureProgressBar
	bar.max_value = maxi(1, max_value)
	bar.value = value
	(orb["label"] as Label).text = "%d/%d" % [value, max_value]

# ------------------------------------------------- flechas fuera de pantalla

func _draw_indicators() -> void:
	if arena == null:
		return
	var screen := _indicators.size
	var visible_area := Rect2(Vector2.ZERO, screen).grow(-8.0)
	# Las flechas se quedan dentro de esta zona para no tapar paneles, orbes ni hotbar.
	var bounds := Rect2(Vector2(36, 130), screen - Vector2(72, 130 + 190))
	var center := bounds.get_center()
	var canvas := arena.get_viewport().get_canvas_transform()
	var pulse := 0.8 + 0.2 * sin(_time * 7.0)
	var local := arena.get_local_knight()
	for knight: ArenaKnight in arena.knights.values():
		if is_instance_valid(knight) and knight != local and knight.is_alive:
			_draw_offscreen_arrow(canvas * knight.global_position, visible_area, bounds, center,
				RIVAL_ARROW_SIZE, Color(0.95, 0.12, 0.1, pulse))
	for enemy in get_tree().get_nodes_in_group("arena_enemy"):
		var enemy_node := enemy as Node2D
		if enemy_node != null:
			_draw_offscreen_arrow(canvas * enemy_node.global_position, visible_area, bounds, center,
				ENEMY_ARROW_SIZE, Color(0.85, 0.15, 0.15, 0.75 * pulse))

func _draw_offscreen_arrow(point: Vector2, visible_area: Rect2, bounds: Rect2, center: Vector2,
		arrow_size: float, color: Color) -> void:
	if visible_area.has_point(point):
		return
	var direction := (point - center).normalized()
	if direction == Vector2.ZERO:
		return
	var distance := INF
	if direction.x > 0.0:
		distance = minf(distance, (bounds.end.x - center.x) / direction.x)
	elif direction.x < 0.0:
		distance = minf(distance, (bounds.position.x - center.x) / direction.x)
	if direction.y > 0.0:
		distance = minf(distance, (bounds.end.y - center.y) / direction.y)
	elif direction.y < 0.0:
		distance = minf(distance, (bounds.position.y - center.y) / direction.y)
	var tip := center + direction * distance
	var side := direction.orthogonal()
	var points := PackedVector2Array([
		tip + direction * arrow_size * 0.6,
		tip - direction * arrow_size * 0.5 + side * arrow_size * 0.55,
		tip - direction * arrow_size * 0.2,
		tip - direction * arrow_size * 0.5 - side * arrow_size * 0.55,
	])
	var outline := PackedVector2Array()
	for p in points:
		outline.append(tip + (p - tip) * 1.3)
	_indicators.draw_colored_polygon(outline, Color(0.12, 0.02, 0.02, color.a))
	_indicators.draw_colored_polygon(points, color)

# ------------------------------------------------------------- avisos

func show_banner(text: String, color: Color, duration: float = 0.0) -> void:
	if _banner_tween != null and _banner_tween.is_running():
		_banner_tween.kill()
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner.pivot_offset = _banner.size / 2.0
	_banner.scale = Vector2(1.3, 1.3)
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if duration > 0.0:
		_banner_tween.tween_interval(duration)
		_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.3)
		_banner_tween.tween_callback(hide_banner)

func hide_banner() -> void:
	_banner.visible = false

func show_toast(text: String) -> void:
	if _toast_tween != null and _toast_tween.is_running():
		_toast_tween.kill()
	_toast.text = text
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)

func play_countdown(round_number: int, seconds: int) -> void:
	if _countdown_tween != null and _countdown_tween.is_running():
		_countdown_tween.kill()
	var title := "Práctica" if ArenaNetwork.practice_mode else "Ronda %d" % round_number
	_countdown_tween = create_tween()
	for remaining in range(seconds, 0, -1):
		_countdown_tween.tween_callback(show_banner.bind("%s\n%d" % [title, remaining], Color(1.0, 0.92, 0.75)))
		_countdown_tween.tween_interval(1.0)

func flash_loser(index: int) -> void:
	if index < 0 or index >= _panels.size():
		return
	var panel := _panels[index]["panel"] as Control
	var tween := create_tween()
	for i in range(3):
		tween.tween_property(panel, "modulate", Color(1.0, 0.4, 0.4), 0.12)
		tween.tween_property(panel, "modulate", Color.WHITE, 0.12)

# ------------------------------------------------------------ helpers

func _make_label(font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.05))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _build_orb(fill_texture: Texture2D, frame_texture: Texture2D, frame_offset: Vector2) -> Dictionary:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = Vector2(ORB_SIZE, ORB_SIZE)
	_root.add_child(holder)
	var bar := TextureProgressBar.new()
	bar.texture_under = ORB_EMPTY
	bar.texture_progress = fill_texture
	bar.fill_mode = TextureProgressBar.FILL_BOTTOM_TO_TOP
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bar)
	var frame := TextureRect.new()
	frame.texture = frame_texture
	frame.position = frame_offset
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	var label := _make_label(TEXT_FONT, 12, Color(1.0, 0.97, 0.9))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector2(-8, 16)
	label.size = Vector2(ORB_SIZE + 16, 16)
	holder.add_child(label)
	return {"holder": holder, "bar": bar, "label": label}

func _build_stats() -> void:
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 1)
	_stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stats_box)
	for icon in [ICON_SPEED, ICON_ATTACK_SPEED, ICON_DAMAGE]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		_stats_box.add_child(row)
		var texture_rect := TextureRect.new()
		texture_rect.texture = icon
		texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_rect.custom_minimum_size = Vector2(10, 10)
		row.add_child(texture_rect)
		var label := _make_label(TEXT_FONT, 12, Color(1.0, 0.95, 0.85))
		row.add_child(label)
		_stat_labels.append(label)

func _build_player_panel(index: int) -> Dictionary:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.09, 0.08, 0.85)
	style.border_color = Color(0.85, 0.65, 0.35) if index == 0 else Color(0.5, 0.7, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	panel.add_child(column)
	var name_label := _make_label(TEXT_FONT, 12, Color(1.0, 0.95, 0.85))
	column.add_child(name_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	column.add_child(row)
	var health_bar := ProgressBar.new()
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(0, 5)
	health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.04, 0.04)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.85, 0.22, 0.2)
	health_bar.add_theme_stylebox_override("background", background)
	health_bar.add_theme_stylebox_override("fill", fill)
	row.add_child(health_bar)
	var stars := HBoxContainer.new()
	stars.add_theme_constant_override("separation", 1)
	row.add_child(stars)
	return {"panel": panel, "name": name_label, "stars": stars, "health": health_bar}
