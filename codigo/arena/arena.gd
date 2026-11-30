class_name ArenaGame
extends Node2D
## Modo arena 1v1 estilo Bomberman.
##
## Flujo de una ronda (lo dirige el servidor):
##   _server_start_round → _rpc_setup_round (todos generan el mapa con la misma semilla)
##   → _rpc_begin_countdown (3, 2, 1) → _rpc_fight (controles activos)
##   → un caballero muere → _rpc_round_over / _rpc_match_over → siguiente ronda.
## Caballeros, objetos, flechas y enemigos se crean con el MultiplayerSpawner ($Spawner).
## Los bloques del mapa no se replican: cada peer los genera y el servidor avisa qué roca se rompe.

const KNIGHT_SCENE: PackedScene = preload("res://personajes/little_knight/arena_knight.tscn")
const AUTOTILE_TEXTURE: Texture2D = preload("res://assets/assets/Godot_Autotiles_16x16.png")
const CAMPING_TEXTURE: Texture2D = preload("res://assets/assets/11_Camping_16x16.png")
const CONFIG_PATH := "res://data/arenaConfig.json"

const COLS := 19
const ROWS := 11
const CELL := 32.0
const GRASS_TILE := Vector2i(9, 54)
const STUMP_REGION := Rect2(311, 561, 17, 16)
const ROCK_REGIONS: Array[Rect2] = [
	Rect2(304, 592, 16, 16), Rect2(320, 592, 16, 16), Rect2(336, 592, 16, 16),
	Rect2(304, 608, 16, 16), Rect2(320, 608, 16, 16), Rect2(336, 608, 16, 16),
]
const DECOR_REGIONS: Array[Rect2] = [
	Rect2(352, 608, 16, 16), Rect2(368, 608, 16, 16),
	Rect2(352, 624, 16, 16), Rect2(368, 624, 16, 16),
]
const SPAWN_CELLS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(COLS - 2, ROWS - 2)]
const COUNTDOWN_SECONDS := 3.0
const HOTBAR_BOUNDS := Rect2(296, 521, 563, 121)
const PLAYER_NAMES: Array[String] = ["Jugador 1", "Jugador 2"]

## Configuración leída de data/arenaConfig.json.
var config: Dictionary = {}
## peer_id → ArenaKnight (en todos los peers).
var knights: Dictionary = {}
## Vector2i → ArenaRock rompible (en todos los peers).
var rock_cells: Dictionary = {}
## "waiting" | "setup" | "countdown" | "active" | "over"
var round_state: String = "waiting"
var round_number: int = 0
## índice de jugador → rondas ganadas.
var scores: Array[int] = [0, 0]

var hud: ArenaHUD
var _match_started: bool = false
var _spawn_counter: int = 0
var _weapon_timer: float = 0.0
var _enemy_timer: float = 0.0

@onready var floor_layer: TileMapLayer = $Floor
@onready var decor_root: Node2D = $Decor
@onready var rocks_root: Node2D = $World/Rocks
@onready var entities_root: Node2D = $World/Entities
@onready var spawner: MultiplayerSpawner = $Spawner
@onready var camera: Camera2D = $Camera2D
@onready var user_interface: CanvasLayer = $userinterface

func _enter_tree() -> void:
	ArenaNetwork.use_pixel_perfect_stretch(true)

func _exit_tree() -> void:
	ArenaNetwork.use_pixel_perfect_stretch(false)

func _ready() -> void:
	add_to_group("arena")
	config = Jsondata.loadData(CONFIG_PATH)
	_build_floor()
	_build_grid_checker()
	spawner.spawn_function = _spawn_entity
	hud = ArenaHUD.new()
	hud.arena = self
	add_child(hud)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 9.0
	camera.make_current()
	_layout_view()
	get_viewport().size_changed.connect(_layout_view)
	ArenaNetwork.notice.connect(hud.show_toast)

	if multiplayer.is_server():
		ArenaNetwork.client_arena_ready.connect(_on_client_arena_ready)
	ArenaNetwork.notify_arena_loaded()
	if multiplayer.is_server():
		_try_start_match()
	else:
		hud.show_banner("Esperando al anfitrión...", Color.WHITE)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		ArenaNetwork.leave_to_menu()

func _process(delta: float) -> void:
	if multiplayer.is_server() and round_state == "active":
		_server_tick_spawns(delta)
	_update_camera()

# ------------------------------------------------------------ helpers

func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * CELL + CELL / 2.0, cell.y * CELL + CELL / 2.0)

func is_border(cell: Vector2i) -> bool:
	return cell.x == 0 or cell.y == 0 or cell.x == COLS - 1 or cell.y == ROWS - 1

func is_pillar(cell: Vector2i) -> bool:
	return not is_border(cell) and cell.x % 2 == 0 and cell.y % 2 == 0

func _is_spawn_zone(cell: Vector2i) -> bool:
	for spawn in SPAWN_CELLS:
		if absi(cell.x - spawn.x) + absi(cell.y - spawn.y) <= 1:
			return true
	return false

func get_player_ids() -> Array[int]:
	if ArenaNetwork.practice_mode:
		return [1]
	return ArenaNetwork.get_player_ids()

func get_knight_by_index(index: int) -> ArenaKnight:
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight) and knight.player_index == index:
			return knight
	return null

func get_local_knight() -> ArenaKnight:
	var knight: ArenaKnight = knights.get(multiplayer.get_unique_id())
	return knight if is_instance_valid(knight) else null

func player_name(index: int) -> String:
	return PLAYER_NAMES[index] if index >= 0 and index < PLAYER_NAMES.size() else "Jugador"

# ------------------------------------------------------------ mapa

func _build_floor() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.09, 0.13, 0.09)
	backdrop.position = Vector2(-2000, -2000)
	backdrop.size = Vector2(COLS * CELL + 4000, ROWS * CELL + 4000)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	move_child(backdrop, 0)
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(16, 16)
	var source := TileSetAtlasSource.new()
	source.texture = AUTOTILE_TEXTURE
	source.texture_region_size = Vector2i(16, 16)
	source.create_tile(GRASS_TILE)
	var source_id := tile_set.add_source(source)
	floor_layer.tile_set = tile_set
	var tiles_per_cell := int(CELL / 16.0)
	for y in range(ROWS * tiles_per_cell):
		for x in range(COLS * tiles_per_cell):
			floor_layer.set_cell(Vector2i(x, y), source_id, GRASS_TILE)

func _build_grid_checker() -> void:
	var checker := Node2D.new()
	checker.name = "Checker"
	add_child(checker)
	move_child(checker, floor_layer.get_index() + 1)
	checker.draw.connect(func() -> void:
		for y in range(1, ROWS - 1):
			for x in range(1, COLS - 1):
				if (x + y) % 2 == 0:
					checker.draw_rect(Rect2(x * CELL, y * CELL, CELL, CELL), Color(0, 0, 0, 0.07))
		checker.draw_rect(Rect2(0, 0, COLS * CELL, ROWS * CELL), Color(0.05, 0.1, 0.05, 0.6), false, 2.0)
	)
	checker.queue_redraw()

func _rebuild_blocks(round_seed: int) -> void:
	for child in rocks_root.get_children():
		child.free()
	for child in decor_root.get_children():
		child.free()
	rock_cells.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = round_seed
	var density := float(config.get("rock_density", 0.6))
	var rock_health := int(config.get("rock_health", 20))
	for y in range(ROWS):
		for x in range(COLS):
			var cell := Vector2i(x, y)
			if is_border(cell):
				_add_block(cell, STUMP_REGION, false, Color(0.72, 0.68, 0.66), rock_health)
			elif is_pillar(cell):
				_add_block(cell, STUMP_REGION, false, Color.WHITE, rock_health)
			elif not _is_spawn_zone(cell) and rng.randf() < density:
				var region := ROCK_REGIONS[rng.randi_range(0, ROCK_REGIONS.size() - 1)]
				rock_cells[cell] = _add_block(cell, region, true, Color.WHITE, rock_health)
			elif rng.randf() < 0.18:
				_add_decor(cell, DECOR_REGIONS[rng.randi_range(0, DECOR_REGIONS.size() - 1)], rng)

func _add_block(cell: Vector2i, region: Rect2, breakable: bool, tint: Color, rock_health: int) -> ArenaRock:
	var block := ArenaRock.new()
	block.setup(self, cell, region, breakable, tint, CELL, rock_health)
	block.position = cell_center(cell)
	rocks_root.add_child(block)
	return block

func _add_decor(cell: Vector2i, region: Rect2, rng: RandomNumberGenerator) -> void:
	var atlas := AtlasTexture.new()
	atlas.atlas = CAMPING_TEXTURE
	atlas.region = region
	var sprite := Sprite2D.new()
	sprite.texture = atlas
	sprite.position = cell_center(cell) + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
	decor_root.add_child(sprite)

## Celda libre al azar (sin bloques, objetos ni enemigos) lejos de los caballeros.
func _random_free_cell(min_distance_to_knights: float) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for y in range(1, ROWS - 1):
		for x in range(1, COLS - 1):
			var cell := Vector2i(x, y)
			if is_pillar(cell) or rock_cells.has(cell):
				continue
			var center := cell_center(cell)
			var free := true
			for knight: ArenaKnight in knights.values():
				if is_instance_valid(knight) and knight.is_alive \
						and knight.global_position.distance_to(center) < min_distance_to_knights:
					free = false
					break
			if free:
				for entity in entities_root.get_children():
					if (entity is ArenaPickup or entity is ArenaEnemy) \
							and (entity as Node2D).position.distance_to(center) < CELL * 0.75:
						free = false
						break
			if free:
				candidates.append(cell)
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return candidates.pick_random()

# ---------------------------------------------------------- spawner

func _spawn_entity(data: Variant) -> Node:
	var info: Dictionary = data
	var spawn_position: Vector2 = info.get("pos", Vector2.ZERO)
	match str(info.get("kind", "")):
		"knight":
			var knight := KNIGHT_SCENE.instantiate() as ArenaKnight
			knight.name = str(info["name"])
			knight.peer_id = int(info["peer"])
			knight.player_index = int(info["index"])
			knight.arena = self
			knight.position = spawn_position
			knight.speed = float(config.get("player_speed", 120))
			knight.max_health = int(config.get("player_max_health", 100))
			knight.health = knight.max_health
			knight.max_energy = int(config.get("player_max_energy", 100))
			knight.energy = knight.max_energy
			knight.energy_regen_per_second = float(config.get("energy_regen_per_second", 14))
			knight.sync_enabled = round_state in ["countdown", "active"]
			knight.set_multiplayer_authority(knight.peer_id)
			knights[knight.peer_id] = knight
			knight.tree_exiting.connect(_on_knight_exiting.bind(knight.peer_id, knight))
			if multiplayer.is_server():
				knight.died.connect(_on_knight_died)
			return knight
		"pickup":
			var pickup := ArenaPickup.new()
			pickup.name = str(info["name"])
			pickup.position = spawn_position
			pickup.setup(self, str(info["item"]), int(info.get("qty", 1)))
			return pickup
		"arrow":
			var arrow := ArenaArrow.new()
			arrow.name = str(info["name"])
			arrow.position = spawn_position
			arrow.setup(info["dir"], int(info["damage"]), int(info["shooter"]))
			return arrow
		"enemy":
			var enemy := ArenaEnemy.new()
			enemy.name = str(info["name"])
			enemy.position = spawn_position
			enemy.setup(self, config.get("enemy", {}))
			return enemy
	printerr("Tipo de entidad de arena desconocido: ", info)
	return Node.new()

## Siempre diferido: muchas llamadas llegan desde callbacks de física (golpes, colisiones),
## donde no se pueden crear áreas ni cuerpos nuevos.
func _server_spawn(kind: String, extra: Dictionary) -> void:
	_spawn_counter += 1
	var info := extra.duplicate()
	info["kind"] = kind
	info["name"] = "%s_%d" % [kind, _spawn_counter]
	spawner.spawn.call_deferred(info)

func _on_knight_exiting(peer_id: int, knight: ArenaKnight) -> void:
	if knights.get(peer_id) == knight:
		knights.erase(peer_id)

# ------------------------------------------------------ flujo (servidor)

func _on_client_arena_ready(_peer_id: int) -> void:
	_try_start_match()

func _try_start_match() -> void:
	if _match_started or not multiplayer.is_server():
		return
	var ids := get_player_ids()
	if not ArenaNetwork.practice_mode and ids.size() < 2:
		hud.show_banner("Esperando al rival...", Color.WHITE)
		return
	for id in ids:
		if not ArenaNetwork.is_peer_ready(id):
			return
	_match_started = true
	scores = [0, 0]
	round_number = 0
	_server_start_round()

func _server_start_round() -> void:
	round_number += 1
	round_state = "setup"
	_server_clear_entities()
	_rpc_setup_round.rpc(randi(), round_number, scores)

	var ids := get_player_ids()
	for index in range(ids.size()):
		var peer_id := ids[index]
		var spawn_position := cell_center(SPAWN_CELLS[index % SPAWN_CELLS.size()])
		if knights.has(peer_id):
			(knights[peer_id] as ArenaKnight).server_reset_for_round(spawn_position, config)
		else:
			_server_spawn("knight", {"peer": peer_id, "index": index, "pos": spawn_position})
	get_tree().create_timer(0.6).timeout.connect(_server_begin_countdown.bind(round_number))

func _server_clear_entities() -> void:
	for entity in entities_root.get_children():
		if not entity is ArenaKnight:
			entity.queue_free()

func _server_begin_countdown(for_round: int) -> void:
	if round_state != "setup" or for_round != round_number:
		return
	round_state = "countdown"
	_rpc_begin_countdown.rpc(round_number)
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight):
			knight.broadcast_stats()
	get_tree().create_timer(COUNTDOWN_SECONDS).timeout.connect(_server_fight.bind(round_number))

func _server_fight(for_round: int) -> void:
	if round_state != "countdown" or for_round != round_number:
		return
	round_state = "active"
	_weapon_timer = float(config.get("weapon_spawn_interval", 12)) * 0.5
	_enemy_timer = float(config.get("enemy_first_spawn_delay", 6))
	_rpc_fight.rpc()

func _on_knight_died(peer_id: int, killer_peer_id: int) -> void:
	if not multiplayer.is_server() or round_state != "active":
		return
	round_state = "over"
	var loser: ArenaKnight = knights.get(peer_id)
	if ArenaNetwork.practice_mode:
		_rpc_round_over.rpc(-1, loser.player_index if loser else 0, scores)
		get_tree().create_timer(2.5).timeout.connect(_server_start_round)
		return

	var winner_index := -1
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight) and knight.peer_id != peer_id:
			winner_index = knight.player_index
	if winner_index < 0 and knights.has(killer_peer_id):
		winner_index = (knights[killer_peer_id] as ArenaKnight).player_index
	if winner_index >= 0:
		scores[winner_index] += 1

	var rounds_to_win := int(config.get("rounds_to_win", 3))
	if winner_index >= 0 and scores[winner_index] >= rounds_to_win:
		_rpc_match_over.rpc(winner_index, scores)
		get_tree().create_timer(6.0).timeout.connect(_server_restart_match)
	else:
		_rpc_round_over.rpc(winner_index, loser.player_index if loser else -1, scores)
		get_tree().create_timer(3.5).timeout.connect(_server_start_round)

func _server_restart_match() -> void:
	scores = [0, 0]
	round_number = 0
	_server_start_round()

func _server_tick_spawns(delta: float) -> void:
	_weapon_timer -= delta
	if _weapon_timer <= 0.0:
		_weapon_timer = float(config.get("weapon_spawn_interval", 12))
		_server_spawn_weapon()
	_enemy_timer -= delta
	if _enemy_timer <= 0.0:
		_enemy_timer = float(config.get("enemy_spawn_interval", 9))
		_server_spawn_enemy()

func _server_spawn_weapon() -> void:
	var weapons_on_field := 0
	for entity in entities_root.get_children():
		var pickup := entity as ArenaPickup
		if pickup != null and str(Jsondata.item_data.get(pickup.item_id, {}).get("itemcategory", "")) in ["melee", "range"]:
			weapons_on_field += 1
	if weapons_on_field >= int(config.get("max_weapons_on_field", 2)):
		return
	var pool: Array = config.get("weapon_pool", [])
	if pool.is_empty():
		return
	var cell := _random_free_cell(CELL * 2.0)
	if cell.x < 0:
		return
	_server_spawn("pickup", {"item": str(pool.pick_random()), "qty": 1, "pos": cell_center(cell)})
	_rpc_toast.rpc("¡Apareció un arma en la arena!")

func _server_spawn_enemy() -> void:
	if get_tree().get_nodes_in_group("arena_enemy").size() >= int(config.get("max_enemies", 3)):
		return
	var cell := _random_free_cell(CELL * 4.0)
	if cell.x < 0:
		return
	_server_spawn("enemy", {"pos": cell_center(cell)})

# ---------------------------------------- llamadas desde otras entidades

func server_spawn_arrow(knight: ArenaKnight, direction: Vector2, damage: int) -> void:
	if not multiplayer.is_server() or round_state != "active":
		return
	_server_spawn("arrow", {
		"pos": knight.global_position + direction * 12.0 + Vector2(0, 2),
		"dir": direction,
		"damage": damage,
		"shooter": knight.peer_id,
	})

func server_damage_rock(rock: ArenaRock, amount: int, _attacker_peer_id: int) -> void:
	if not multiplayer.is_server() or round_state != "active":
		return
	if rock_cells.get(rock.cell) != rock:
		return
	rock.health -= amount
	if rock.health > 0:
		_rpc_rock_hit.rpc(rock.cell)
		return
	var cell := rock.cell
	_rpc_rock_broken.rpc(cell)
	var loot := _roll_rock_loot()
	if not loot.is_empty():
		_server_spawn("pickup", {"item": loot, "qty": 1, "pos": cell_center(cell)})

func _roll_rock_loot() -> String:
	var table: Array = config.get("rock_loot", [])
	var total := 0
	for entry: Dictionary in table:
		total += int(entry.get("weight", 0))
	if total <= 0:
		return ""
	var roll := randi_range(1, total)
	for entry: Dictionary in table:
		roll -= int(entry.get("weight", 0))
		if roll <= 0:
			var item := str(entry.get("item", ""))
			return item if Jsondata.item_data.has(item) else ""
	return ""

func server_claim_pickup(pickup: ArenaPickup, knight: ArenaKnight) -> bool:
	if not multiplayer.is_server() or round_state != "active" or not Jsondata.item_data.has(pickup.item_id):
		return false
	var data: Dictionary = Jsondata.item_data[pickup.item_id]
	if str(data.get("itemcategory", "")) == "powerup":
		knight.server_apply_powerup(pickup.item_id)
	else:
		_rpc_give_item.rpc_id(knight.peer_id, pickup.item_id, pickup.quantity)
		knight.announce_popup("+ " + pickup.item_id.capitalize(), Color(0.95, 0.95, 0.85))
	pickup.queue_free()
	return true

func server_enemy_killed(_enemy: ArenaEnemy, killer_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var knight: ArenaKnight = knights.get(killer_peer_id)
	if knight == null or not is_instance_valid(knight) or not knight.is_alive:
		return
	var rewards: Array = config.get("enemy_rewards", [])
	if rewards.is_empty():
		return
	knight.server_apply_powerup(str(rewards.pick_random()))
	_rpc_toast.rpc("%s derrotó a un enemigo y ganó una mejora" % player_name(knight.player_index))

# ------------------------------------------------------- RPCs (todos)

@rpc("authority", "call_local", "reliable")
func _rpc_setup_round(round_seed: int, new_round_number: int, new_scores: Array) -> void:
	round_number = new_round_number
	scores.assign(new_scores)
	if not multiplayer.is_server():
		round_state = "setup"
	_rebuild_blocks(round_seed)
	PlayerInventory.clear_all()
	for item in config.get("starting_items", []):
		PlayerInventory.add_item_to_hotbar(str(item), 1)
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight):
			knight.controls_enabled = false
	hud.hide_banner()

@rpc("authority", "call_local", "reliable")
func _rpc_begin_countdown(new_round_number: int) -> void:
	round_number = new_round_number
	if not multiplayer.is_server():
		round_state = "countdown"
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight):
			knight.sync_enabled = true
			knight.controls_enabled = false
	user_interface.call("equip_selected_hotbar_item")
	snap_camera()
	var local_knight := get_local_knight()
	if local_knight != null:
		local_knight.resend_equipment()
	hud.play_countdown(round_number, int(COUNTDOWN_SECONDS))

@rpc("authority", "call_local", "reliable")
func _rpc_fight() -> void:
	if not multiplayer.is_server():
		round_state = "active"
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight):
			knight.controls_enabled = true
	hud.show_banner("¡A pelear!", Color(1.0, 0.85, 0.35), 0.9)

@rpc("authority", "call_local", "reliable")
func _rpc_round_over(winner_index: int, loser_index: int, new_scores: Array) -> void:
	scores.assign(new_scores)
	if not multiplayer.is_server():
		round_state = "over"
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight):
			knight.controls_enabled = false
	if ArenaNetwork.practice_mode:
		hud.show_banner("Has caído. Reiniciando...", Color(1.0, 0.45, 0.4))
	elif winner_index < 0:
		hud.show_banner("Empate", Color.WHITE)
	else:
		var local := get_local_knight()
		var you_won := local != null and local.player_index == winner_index
		var color := Color(0.5, 1.0, 0.5) if you_won else Color(1.0, 0.5, 0.45)
		hud.show_banner("¡%s gana la ronda!" % player_name(winner_index), color)
	if loser_index >= 0:
		hud.flash_loser(loser_index)

@rpc("authority", "call_local", "reliable")
func _rpc_match_over(winner_index: int, new_scores: Array) -> void:
	scores.assign(new_scores)
	if not multiplayer.is_server():
		round_state = "over"
	for knight: ArenaKnight in knights.values():
		if is_instance_valid(knight):
			knight.controls_enabled = false
	var local := get_local_knight()
	var you_won := local != null and local.player_index == winner_index
	var title := "¡VICTORIA!" if you_won else "DERROTA"
	hud.show_banner("%s\n%s gana la partida\nRevancha en unos segundos..." % [title, player_name(winner_index)],
		Color(1.0, 0.85, 0.35) if you_won else Color(1.0, 0.5, 0.45))

@rpc("authority", "call_local", "reliable")
func _rpc_rock_hit(cell: Vector2i) -> void:
	var rock: ArenaRock = rock_cells.get(cell)
	if rock != null and is_instance_valid(rock):
		rock.play_hit_feedback()

@rpc("authority", "call_local", "reliable")
func _rpc_rock_broken(cell: Vector2i) -> void:
	var rock: ArenaRock = rock_cells.get(cell)
	rock_cells.erase(cell)
	if rock != null and is_instance_valid(rock):
		rock.break_apart()

@rpc("authority", "call_local", "reliable")
func _rpc_give_item(item_id: String, quantity: int) -> void:
	var had_selection := PlayerInventory.hotbar.has(PlayerInventory.selected_hotbar_slot)
	var slot := PlayerInventory.add_item_to_hotbar(item_id, quantity)
	if slot >= 0 and not had_selection:
		PlayerInventory.select_hotbar_slot(slot)

@rpc("authority", "call_local", "reliable")
func _rpc_toast(text: String) -> void:
	hud.show_toast(text)

# ------------------------------------------------------------- vista

func _layout_view() -> void:
	if not is_inside_tree():
		return
	var viewport_size := get_viewport_rect().size
	var hotbar := user_interface.get_node_or_null("hotbar") as Node2D
	var hotbar_scale := clampf(viewport_size.y / 900.0, 0.5, 2.0)
	# El inventario (E) está maquetado para 1152x648: se escala para ocupar lo mismo a otras resoluciones.
	var inventory := user_interface.get_node_or_null("inventory") as Node2D
	if inventory != null:
		inventory.scale = Vector2.ONE * (viewport_size.y / 648.0)
	if hotbar != null:
		hotbar.scale = Vector2.ONE * hotbar_scale
		hotbar.position = Vector2(
			viewport_size.x / 2.0 - hotbar_scale * HOTBAR_BOUNDS.get_center().x,
			viewport_size.y - 6.0 - hotbar_scale * HOTBAR_BOUNDS.end.y
		)

	# Zoom entero para que el pixel art se vea nítido (3x en la ventana por defecto de 648 px de alto).
	var zoom := ArenaNetwork.pixel_scale_for(viewport_size)
	camera.zoom = Vector2(zoom, zoom)
	# La cámara nunca muestra nada fuera de la arena.
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(COLS * CELL)
	camera.limit_bottom = int(ROWS * CELL)
	camera.limit_smoothed = true

## La cámara sigue al caballero local; si aún no existe o murió, sigue al que esté vivo.
func _update_camera() -> void:
	var target := get_local_knight()
	if target == null or not target.is_alive:
		for knight: ArenaKnight in knights.values():
			if is_instance_valid(knight) and knight.is_alive:
				target = knight
				break
	if target != null:
		camera.global_position = target.global_position
	else:
		camera.global_position = Vector2(COLS * CELL, ROWS * CELL) / 2.0

## Al teletransportar caballeros (nueva ronda) la cámara salta en vez de deslizarse por el mapa.
func snap_camera() -> void:
	_update_camera()
	camera.reset_smoothing()
