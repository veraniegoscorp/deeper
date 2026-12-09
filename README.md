# DEEPER

Juego de acción 2D top-down hecho en **Godot 4.7.2** (GDScript). Little Knight debe sobrevivir a **5 oleadas** de monstruos en un claro del bosque y derrotar al **Rey Slime**. Lucha con espada o arco apuntando con el ratón, junta monedas, encadena combos y recoge mejoras.

El proyecto también trae un **modo Arena 1v1** en red (LAN o internet), al que se entra desde el menú principal.

## Integrantes

| Nombre | Rol |
|---|---|
| Vicente Valenzuela | Programación, diseño, audio y documentación |

## Versión de Godot

Godot **4.7.2 stable** (renderizador Forward+). No usa C#/.NET.

## Cómo ejecutar

- **Ejecutable:** abrir `DEEPER.exe` (Windows 10/11, 64 bits). El juego va en un solo archivo y no necesita instalación.
- **Desde el editor:**
  1. Abrir Godot 4.7.2, pulsar *Importar* y elegir `project.godot`.
  2. Pulsar **F5**. La escena principal es `escenas/ui/menu_principal.tscn`.
- **Exportar de nuevo:** *Proyecto → Exportar → Windows Desktop*. El preset ya está configurado y deja el ejecutable en `exportar/windows/DEEPER.exe`. Hacen falta las plantillas de exportación de la 4.7.2.

## Controles

| Acción | Tecla |
|---|---|
| Moverse | **W A S D** |
| Apuntar | Ratón |
| Atacar con el arma equipada | **Clic izquierdo** |
| Cambiar de arma u objeto | **1 – 5** |
| Usar poción | **Clic derecho**, con la poción seleccionada en la hotbar |
| Inventario | **E** |
| Pausa | **Esc** o **P** |
| Pantalla completa | **F11** |
| (Solo editor) Saltar oleada | **F9**. No funciona en el `.exe` de release. |

En el modo Arena se suma el **dash** (Espacio o Shift) y se ven los controles con **F1**.

## Cómo se juega

- **Objetivo:** sobrevivir a las 5 oleadas. La 5.ª trae al jefe, el **Rey Slime**: derrotarlo da la **victoria**. Si la vida llega a 0, es **Game Over**.
- **Enemigos:**
  - **Slime:** patrulla y salta hacia ti.
  - **Murciélago:** vuela en zigzag y embiste.
  - **Hechicero:** mantiene la distancia y lanza orbes si tiene línea de visión.
  - **Rey Slime:** jefe con cargas, anillos de proyectiles e invocaciones. Al 50 % de vida entra en **fase de furia**.
- **Puntos:**

  | Fuente | Puntos |
  |---|---|
  | Slime | 10 |
  | Murciélago | 15 |
  | Hechicero | 25 |
  | Rey Slime | 500 |
  | Moneda | 5 |
  | Oleada superada | 50 × número de oleada |

  Matar seguido activa un **combo** que multiplica los puntos: x2 a partir de 4 muertes y x3 a partir de 8.
- **Botín y ayudas:**
  - Corazones, que curan 20.
  - Mejoras: velocidad, velocidad de ataque, daño y vida máxima.
  - Pociones.
  - Armas de recompensa: espada de hierro tras la oleada 2 y arco largo tras la 3.
  - Superar una oleada cura 25 de vida.
- **Récord:** se guarda en `user://records.cfg`. El volumen de música y efectos y la pantalla completa se guardan en `user://opciones.cfg`.

## Estructura del proyecto

```
codigo/
  autoloads/      GameManager (puntaje, récord, escenas) y AudioManager (música, SFX, volumen)
  supervivencia/  jugador, gestor de oleadas, recogibles, efectos
    enemigos/     enemigo_base.gd (máquina de estados) + slime, murciélago, hechicero, rey slime
  ui/             menú principal, pausa, opciones, instrucciones, HUD, pantallas finales
  arena/          modo Arena 1v1 en red
  inventario/     modelo del inventario y la hotbar
data/             oleadas.json, ítems y configuración en JSON
escenas/
  ui/             menu_principal, hud, menu_pausa, opciones, game_over, victoria
  supervivencia/  nivel principal, enemigos, proyectiles, recogibles
  arena/          modo Arena
assets/           sprites, interfaz, audio (música en assets/audio/musica, SFX en assets/audio/sfx)
herramientas/     generar_assets.py: genera el audio y los sprites propios (no entra en el .exe)
```

## Quién hizo qué

| Integrante | Aportes |
|---|---|
| Vicente Valenzuela | Todo el proyecto: jugador, armas, inventario y hotbar; enemigos, máquina de estados, oleadas y jefe; audio, HUD, menús, opciones y guardado; modo Arena; exportación y documentación |

## Problemas conocidos

- Al cerrar el juego, la consola de Godot puede mostrar avisos de *ObjectDB instances leaked*. No afectan al juego.
- El modo Arena por internet depende de que el router acepte UPnP. Si no lo acepta, hay que abrir a mano el puerto **24680** (UDP) o jugar en la misma red local.
- Los enemigos de la Arena usan arte provisional (una calavera).
- El inventario (tecla E) se hereda del modo historia. En supervivencia no hay minería, así que solo sirve para reordenar armas y pociones.

## Créditos

Ver [CREDITOS.md](CREDITOS.md).
