# PF Movement Godot

Prototipo FPS para Godot 4, centrado en movimiento rápido inspirado en *Phantom Forces*. Incluye mapas, armas configurables, accesorios y bots para partidas locales.

## Ejecutar

1. Descomprime el proyecto y abre `pf_movement_godot/project.godot` con Godot 4.2 o superior.
2. Ejecuta el proyecto con **F5**.
3. En el menú elige mapa, arma, equipo y cantidad/dificultad de bots; pulsa **JUGAR**.

El menú busca los archivos `.map` de `maps/` y `.gmdl` de `weapons/` al iniciar. Reinicia el proyecto para que detecte contenido nuevo.

## Controles

| Acción | Teclas |
|---|---|
| Moverse | WASD |
| Sprint | Shift mantenido o doble toque de W |
| Agacharse / tumbarse | C alterna crouch y prone; Ctrl activa prone |
| Cambiar postura / lanzarse | X alterna postura; al correr o en el aire inicia dive. Z permite levantarse o iniciar dive/super jump según el contexto |
| Saltar / vault | Espacio; cerca de un obstáculo bajo puede hacer vault |
| Slide | Sprint + C o Ctrl; C durante el slide permite prone-slide |
| Salto con impulso | Espacio durante el slide; Shift + Espacio + Z para super jump |
| Escalera | W para subir, S para bajar; Espacio para salir |
| Disparar / apuntar | Clic izquierdo / clic derecho o Q |
| Recargar / cambiar modo | R / V (auto o semi) |
| Menú / reaparecer / ayuda | M / T / H |
| Pantalla completa | F o F11 |
| Liberar el ratón | Esc; clic para volver a capturarlo |

Las combinaciones de movimiento dependen del estado del jugador; H muestra una ayuda dentro del juego.

## Qué incluye

- **Movimiento:** sprint, crouch/prone, slide, dive, vault, air-slide, super jump y escaleras.
- **Armas:** AK-12, MP5 y M870 en `.gmdl`; la colección `.gmcl` añade M4A1 y AWP al menú. El sistema admite daño, caída de daño, cadencia, cargador, dispersión, retroceso, ADS, balas con velocidad/gravedad y casquillos.
- **Accesorios:** formatos `.gmat` con slots y modificadores; se seleccionan desde el menú.
- **Mapas:** `arena.map` y `ciudad.map`, con geometría, texturas, UV, spawns, waypoints, ambiente, luces, partículas, sonidos, decals, zonas, triggers, objetos rompibles y escaleras.
- **Bots y HUD:** bots por equipos que patrullan waypoints y combaten; vida, munición, hitmarker, daño recibido, marcador y respawn.

## Estructura

- `scripts/player.gd`: movimiento, combate del jugador y respawn.
- `scripts/weapon.gd` y `scripts/gmdl.gd`: arma, disparo y lector de `.gmdl`.
- `scripts/menu.gd`: selección de mapas, armas, accesorios y bots.
- `scripts/map_builder.gd`: lectura y construcción de mapas.
- `scripts/bot.gd`: IA básica de bots.
- `scripts/hud.gd`: interfaz durante la partida.
- `maps/`: mapas `.map`; `materials/`: materiales compartidos.
- `weapons/`: armas `.gmdl`, colecciones `.gmcl` y accesorios `.gmat`.
- `assets/`: texturas y sonidos usados por el proyecto.
- `docs/`: referencia de los formatos y hoja de ruta.

## Límites actuales

- Los modos de fuego son auto/semi; no hay ráfagas configurables, ciclo de cerrojo/bomba ni recarga por cartucho.
- El retroceso es simple; no se admiten patrones de retroceso declarados en el archivo.
- Aún no hay hot reload ni un validador completo de contenido.
- El HUD no tiene killfeed, indicador direccional de daño ni contador numérico de daño.
- Los bots usan waypoints; no hay navmesh ni navegación por objetivos. Tampoco hay pickups, modos de objetivo, prefabs o loadouts persistentes.

## Formatos y hoja de ruta

- [`docs/MAP_FORMAT.md`](docs/MAP_FORMAT.md)
- [`docs/GMDL_FORMAT.md`](docs/GMDL_FORMAT.md)
- [`docs/GMAT_FORMAT.md`](docs/GMAT_FORMAT.md)
- [`docs/GMCL_FORMAT.md`](docs/GMCL_FORMAT.md)
- [Hoja de ruta del proyecto](docs/ROADMAP.md)
