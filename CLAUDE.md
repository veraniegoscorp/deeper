# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Qué es

**DEEPER**: aventura de acción, exploración y minería 2D top-down en Godot 4.7 (GDScript, Forward Plus), para PC con teclado y ratón. El jugador (Little Knight) explora, combate con espada o arco apuntando con el ratón, mina minerales girando el pico, gestiona inventario/hotbar y habla con NPCs.
El diseño está en `GDD_Deeper.html` / `.pdf` (v0.1), que separa lo implementado de lo propuesto. Pendiente según el GDD: enemigos con IA, condición de victoria/derrota, contador de progreso (minerales recolectados), meta de nivel. Si se implementa algo de eso, avisar al usuario para que actualice el GDD.

El usuario escribe en español; el código, los comentarios, los nombres de nodos y los mensajes `printerr` también están en español.

## Comandos

- No hay build, lint ni tests (no hay GUT/gdUnit). Se trabaja desde el editor de Godot 4.7.
- `godot` no está en el PATH; está instalado por Steam: `G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"` (4.7.2).
  - Validar scripts y registrar `class_name` nuevas: `"$G" --headless --path . --import`
  - Ejecutar una escena: `"$G" --headless --path . res://escenas/TESTGROUND/testground.tscn --quit-after 400`
  - Arena en red con dos instancias (cada una en su proceso): anfitrión `"$G" --headless --path . res://escenas/arena/arena_menu.tscn -- --host --bot --no-upnp`, cliente igual con `-- --join=127.0.0.1:24680 --bot`. Práctica: `-- --practice --bot`.
  - Para inspeccionar estado en pruebas, un script `extends SceneTree` lanzado con `-s` no puede usar los autoloads ni las clases de la arena con tipo estático (compila antes de que existan): accede a ellos sin tipo, por ejemplo con `root.get_node("PlayerInventory")`.
  - No pruebes como anfitrión sin `--no-upnp`: abre el puerto 24680 en el router real del usuario.
- La escena principal es `escenas/ui/menu_principal.tscn` (modo Supervivencia). La escena de pruebas del modo historia es `escenas/TESTGROUND/testground.tscn`. Niveles en `escenas/LEVELS/` (`tutorial.tscn`, `nivel_1.tscn`).
- Input map: `up/down/left/right` (WASD), `inventory` (E), `pickup` (F, también inicia diálogo), `dash` (Espacio/Shift, arena), `toggle_fullscreen` (F11, global en `ArenaNetwork`), `show_controls` (F1, HUD de la arena).
- El filtro de texturas por defecto del proyecto es Nearest (`rendering/textures/canvas_textures/default_texture_filter=0`), así que no hace falta poner `texture_filter` en cada nodo. Teclas 1–5 de la hotbar y clics del ratón se leen directamente en código, no en el input map.

## Arquitectura

Solo hay ~1000 líneas de código propio: lee los `.gd` directamente. Ignora `.agents/` (skills de terceros) y `addons/dialogue_manager/` (addon de terceros) salvo que la tarea sea sobre ellos. graphify no sirve aquí (no indexa GDScript).

### Autoloads (el orden importa: `Jsondata` se carga antes que `PlayerInventory`)
- `Jsondata` (`codigo/jsondata.gd`): al arrancar une `data/itemdata.json` + `data/mineralsData.json` en `Jsondata.item_data`. Es la única fuente de datos de ítems. Si una clave se repite, gana la de minerales.
- `PlayerInventory` (`codigo/inventario/PlayerInventory.gd`): **modelo** del inventario (12 slots) y de la hotbar (5). Guarda diccionarios `{índice: [item_id, cantidad]}`, aplica el apilado según `stacksize` y emite `inventory_updated` / `hotbar_selection_changed`. También guarda el estado de arrastre (`held_item`, `held_from_*`).
- `DialogueManager`: addon. Se registra con `Engine.register_singleton`, por eso el código lo obtiene con `Engine.get_singleton("DialogueManager")`.

### Ítems guiados por datos
La clave del JSON es el id del ítem; es el `item_id` de `itemdrop.gd` y el `mineral_id` de `mineral_node.gd`. `itemcategory` decide el comportamiento:
- `consumable`: clic derecho desde la hotbar → `player.apply_consumable` (`addhealth`, `addenergy`).
- `melee`: barrido con tween y hitbox temporal; un golpe por objetivo en cada barrido.
- `range`: dispara `arrow_projectile`.
- `picaxe`: la hitbox queda activa y golpea `mineable` solo si la velocidad angular del pivote (movimiento del ratón) ≥ `mining_swing_speed`; además hay un cooldown por mineral.
- `mineral`: `health`, `drop_quantity`, `world_scale`, `collision_radius`.

Campos comunes: `icon_path` (textura usada en inventario, drop y arma equipada), `stacksize`, `damage`, `attack_speed` (cooldown en segundos).
Para añadir un ítem basta con una entrada JSON y su icono. Para una categoría nueva hay que tocar `little_knight.gd` (`equip_item`, ataque), `userinterface.gd` (uso) e `itemdrop.gd` (escala del sprite).

### Flujo entre sistemas
- **Modelo → vista**: `inventory.gd` y `hotbar.gd` se redibujan enteros con las señales de `PlayerInventory`. `slot.gd` es la casilla y `items.gd` el ítem visual. Nunca se modifica la vista directamente: se cambia `PlayerInventory` y se emite la señal.
- **Equipamiento**: `userinterface.gd` escucha las señales del inventario y llama a `player.equip_item(id, data)` con el ítem seleccionado en la hotbar.
- **Minería → loot**: `mineral_node.take_damage` → al romperse instancia `escenas/items/itemdrop.tscn` en `current_scene` → el jugador pulsa F estando en `pickupzone` → el drop vuela hacia él → `PlayerInventory.add_item`.
- **Diálogo**: `dialogue_interactable.gd` compila su archivo `.dialogue` (`data/dialogues/`) en `_ready` con `DMCompiler` y llama a `show_dialogue_balloon`. El globo se mete en el grupo `dialogue_balloon`, y el jugador ignora F mientras ese grupo tenga nodos.

### Convenciones
- Los sistemas no se referencian directamente: se buscan por **grupo** y se comprueba con `has_method` antes de llamar. Si un nombre está mal escrito, falla en silencio.
  - Grupos: `player`, `user_interface`, `mineable`, `dialogue_interactable`, `dialogue_balloon`.
  - Métodos: `take_damage`, `consume_energy`, `apply_consumable`, `equip_item`, `pick_up_item`, `can_interact`, `interact`.
- El jugador comprueba si el inventario está abierto buscando el nodo `inventory` dentro del grupo `user_interface`. Si está abierto o hay un ítem en arrastre, no ataca ni recoge.
- Validación defensiva con `printerr` y `return` temprano. Los cambios de físicas/colisiones durante callbacks se hacen con `set_deferred` / `call_deferred`.
- El daño visual de los minerales usa `shaders/mineral_hit_flash.gdshader`. El material se duplica por instancia.

## Modo arena 1v1 (`codigo/arena/`, `escenas/arena/`)

Modo aparte de la historia, estilo Bomberman: cuadrícula con tocones indestructibles y rocas rompibles que sueltan botín, armas que aparecen solas y enemigos que dan mejoras a quien los mata. Se entra por `escenas/arena/arena_menu.tscn` (no hay escena principal configurada).

- **Red** (`arena_network.gd`, autoload `ArenaNetwork`): ENet directo en el puerto 24680, máximo 1 cliente. El código de partida es IPv4 + puerto en base32 Crockford (`XXXXX-XXXXX`); `decode_code` también acepta `ip:puerto`. El anfitrión intenta UPnP en un hilo para jugar por internet. Las salidas a mitad de partida vuelven al menú con `leave_to_menu`.
  - **Importante:** nunca cambies `multiplayer.multiplayer_peer` dentro de una señal de multiplayer (`server_disconnected`, `peer_disconnected`, `connection_failed`); usa `call_deferred`. Hacerlo dentro de la señal crashea el motor.
- **Autoridad:** el dueño de cada `ArenaKnight` manda posición, apuntado y animación (RPC `unreliable_ordered`) y decide cuándo atacar. El servidor es dueño de vida, energía, mejoras, impactos, rocas y spawns. Las RPC que el servidor manda a nodos de otro dueño son `any_peer` y validan con `_sender_is_server()`.
- **`ArenaKnight`** (`arena_knight.gd`) es una subclase de `little_knight.gd` (escena heredada `personajes/little_knight/arena_knight.tscn`): no cambies la firma de los métodos base que sobrescribe. Solo el caballero local queda en el grupo `player`, porque `userinterface.gd` equipa y consume sobre ese grupo.
- **`ArenaGame`** (`arena.gd`) dirige las rondas: `_rpc_setup_round` (todos generan el mapa con la misma semilla) → `_rpc_begin_countdown` → `_rpc_fight` → muerte → `_rpc_round_over` / `_rpc_match_over`. Caballeros, objetos, flechas y enemigos se crean con un solo `MultiplayerSpawner` (`spawn_function` con un diccionario `kind`). Los bloques no se replican; el servidor avisa por celda qué roca se golpeó o se rompió.
  - `_server_spawn` siempre es diferido, porque se llama desde callbacks de física.
- **Herramientas:** se empieza con el pico. En la arena el pico se usa con clic (no girando como en la historia) y solo rompe rocas (`ArenaRock.mine`). La espada solo daña caballeros y enemigos. Las flechas chocan con bloques y rocas pero no los rompen (`ArenaRock.receive_hit` no hace nada).
  - **Importante:** no pongas `monitorable = false` en un `Area2D` que deba detectar cuerpos estáticos. El motor lo trata como estático y no lo compara con `StaticBody2D`; así las flechas atravesaban las paredes.
- **Dash:** lo inicia el dueño (`try_dash`) y `_rpc_dash` hace que el servidor cobre la energía (`dash_energy_cost`) y dé invulnerabilidad. La estela de fantasmas es local y va en `World`, nunca en `Entities` (la ruta del spawner).
- **Resolución:** la arena y su menú desactivan el escalado de contenido de la ventana (`ArenaNetwork.use_pixel_perfect_stretch`, que se restaura al salir), así el viewport mide lo mismo que la ventana. La cámara y la interfaz usan la misma escala entera, `ArenaNetwork.pixel_scale_for` (3x a 648 px de alto, 5x a 1080p). No uses `CONTENT_SCALE_STRETCH_INTEGER`: deja la arena en una caja de 1152x648 con bordes negros. Las fuentes de `fonts/` se importan sin antialiasing, hinting ni subpíxeles.
- **Cámara y HUD:** la cámara sigue al caballero local, con los límites exactos de la arena. `ArenaHUD` va dentro de un Control con esa escala entera e incluye los orbes de vida y energía de la historia (`assets/user_interface/`, el marco decorado desplazado `(-32, -15)` respecto al orbe), solo el panel del rival (el propio se ve en los orbes), el marcador, los controles (se ocultan a los 15 s) y flechas rojas en el borde hacia el rival y los enemigos fuera de pantalla.
- **Datos:** `data/arenaItems.json` (armas nuevas y mejoras con `itemcategory: "powerup"` y su `effect`; `Jsondata` lo fusiona) y `data/arenaConfig.json` (daño de armas en la arena, botín de rocas con pesos, tiempos de aparición, enemigos, rondas para ganar).
- **Flags de desarrollo** (después de `--`): `--host`, `--join=CÓDIGO`, `--practice`, `--bot` (el caballero local juega solo), `--no-upnp`.
- **Arte provisional:** los enemigos son la calavera `Mini icons/Icon_06.png`; rocas y tocones vienen de `assets/assets/11_Camping_16x16.png`.

## Modo Supervivencia (`codigo/supervivencia/`, `escenas/supervivencia/`, `codigo/ui/`, `escenas/ui/`)

Modo principal de la entrega: 5 oleadas (`data/oleadas.json`) y jefe final (Rey Slime). Flujo: menú → partida → Victoria o Game Over → reintentar o menú.
- **Autoloads nuevos:** `GameManager` (puntaje con la señal `score_changed`, combo, récord en `user://records.cfg`, `cambiar_escena` con fundido) y `AudioManager` (música con fundido cruzado, pool de SFX, buses `Music`/`SFX`, opciones en `user://opciones.cfg`).
- **Enemigos:** todos heredan de `EnemigoBase` (máquina de estados `enum Estado` + `match`). Capas: 1 mundo, 2 jugador, 3 enemigos.
- **UI:** usa `tema_deeper.tres` y `EscaladorPixel` (escala entera, como la arena).
- **Herramientas:** el arte y el audio propios salen de `herramientas/generar_assets.py`. `herramientas/empaquetar_entrega.py` arma el ZIP de entrega. F9 salta la oleada, solo en builds de debug.
- **Exportar:** `"$G" --headless --path . --export-release "Windows Desktop" exportar/windows/DEEPER.exe`.
