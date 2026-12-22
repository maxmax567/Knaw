# PF Movement Godot

Prototipo FPS local para Godot 4, centrado en movimiento rápido, combate configurable, mapas de texto y bots. El proyecto declara compatibilidad desde Godot 4.2 y se ha compilado y probado aquí con Godot 4.7.2.

## Ejecutar

1. Abre `project.godot` en Godot 4.
2. Ejecuta el proyecto con **F5**.
3. Elige mapa, arma, equipo y cantidad/dificultad de bots; pulsa **JUGAR**.

Al abrir el menú se escanean `maps/*.map`, `weapons/*.gmdl`, las armas de `*.gmcl` y los accesorios en `weapons/attachments/`. Volver al menú con **M** lo vuelve a crear y escanea de nuevo. **F6** vuelve a cargar el mapa y el arma equipada durante la partida; no vigila cambios en segundo plano.

## Multiplayer LAN/IP

Abre **LAN / IP** en el menú. El anfitrión pulsa **CREAR PARTIDA** y los demás introducen su IP y el mismo puerto (por defecto, UDP `24567`) antes de pulsar **UNIRSE A IP**. El anfitrión decide el mapa y aloja la partida; se admiten hasta cuatro jugadores contando al anfitrión.

El host simula movimiento y combate, recibe input fiable de los clientes a 30 Hz y distribuye snapshots autoritativos a 20 Hz. Los clientes interpolan jugadores remotos y corrigen su estado local con los snapshots; score, killfeed, muerte y respawn también se replican. La sesión comprueba el protocolo v2 y vuelve al menú si se rechaza la versión o se pierde el host.

### Multiplayer incluido

- **LAN/IP con anfitrión autoritativo:** ENet sobre UDP, puerto configurable, asignación equilibrada de equipos y avatares remotos básicos. La sesión de red juega en modo clásico sin bots.
- **Verificación:** `tests/test_network_smoke.gd` prueba el juego completo con procesos Godot separados en localhost, además del rechazo de una versión de protocolo incompatible. No se ha verificado aún una conexión entre máquinas en una LAN física ni a través de Internet.
- **Límites de red:** no hay matchmaking, relay/NAT traversal, autenticación, servidor dedicado ni chat de voz. En redes externas puede ser necesario permitir o redirigir el puerto UDP elegido en el firewall/router.

## Controles

| Acción | Teclas |
|---|---|
| Moverse / sprint | WASD / Shift mantenido o doble toque de W |
| Saltar / vault / super jump | Espacio, según el obstáculo y el estado; las combinaciones de slide/dive modifican el salto |
| Postura, slide y dive | C, Ctrl, X y Z; dependen del estado del jugador |
| Disparar / apuntar | Clic izquierdo / clic derecho o Q |
| Recargar / cambiar modo / cambiar arma | R / V / 1 (primaria) o 2 (secundaria; no disponible en Gun Game) |
| Granada / melee | G / B |
| Inspeccionar arma / interactuar | I / E |
| Números de daño | F3 (activar/desactivar) |
| Reaparecer / menú / ayuda | T / M / H |
| Recargar contenido de la partida | F6 |
| Marcador de equipos | Mantén Tab |
| Pantalla completa / liberar ratón | F o F11 / Esc |

H abre la ayuda integrada. Las combinaciones de postura, slide, dive, vault y salto dependen del movimiento actual.

## Qué incluye

- **Movimiento:** sprint, crouch/prone, slide, dive, vault, air-slide, super jump y escaleras.
- **Armas y contenido:** AK-12 detallada, M14 EBR, MP5, M870, AWP, Desert Eagle, M4A1, P90, SPAS-12 y Vector; `coleccion_pf.gmcl` también ofrece M4A1 y AWP. El formato admite ráfagas, ciclos, recargas por cartucho, recámara, balística, tipos de munición, accesorios, granadas y melee configurables.
- **Accesorios:** óptica, agarre/underbarrel, cañón, cargador, otros y munición; el menú muestra requisitos y diagnósticos de compatibilidad.
- **Multiplayer:** modo LAN o conexión directa por IP con host autoritativo; ver [Multiplayer LAN/IP](#multiplayer-lanip) y sus límites actuales.
- **Comparativa de armas:** el menú abre una gráfica de daño frente a distancia para comparar dos armas, junto con daño máximo/mínimo, RPM y cargador. La caída entre distancias usa interpolación lineal según los valores del arma.
- **Mapas:** `arena.map`, `ciudad.map`, `range.map`, `distrito_rojo.map`, `distrito_aurora.map`, `distrito_metro.map` y `astillero_07.map`; geometría, texturas y UV por cara, spawns por equipo, waypoints con ID y `navlink`, ambiente, luces omni/spot y flicker, partículas, sonido, decals, zonas, triggers, pickups, objetivos, puertas, rompibles y dianas reactivas. `model` carga escenas locales GLB/glTF/TSCN con collider estático aproximado para navegación. El batching estático agrupa `box`, `wedge`, `stairs`, `cylinder`, `sphere` y `cone` por material/zona: instancia geometría idéntica, fusiona la restante y conserva colisiones. [Atribución y licencia de los modelos urbanos](assets/third_party/shooter-asset-library/ATTRIBUTION.md).
- **Bots y HUD:** combate local por equipos; los bots buscan objetivos neutrales o del contrario y usan `NavigationAgent3D` sobre navmesh horneado en runtime desde colisionadores estáticos. Dijkstra y los `navlink` de salto siguen como fallback; se conserva la evitación local. Incluye vida, munición, hitmarker, killfeed, dirección del daño, daño numérico opcional, marcador y reaparición.
- **Recarga de contenido:** F6 vuelve a cargar mapa y arma equipada conservando munición/reserva hasta sus nuevas capacidades y el modo de fuego si sigue disponible.
- **Perfil y modos:** tres clases persistentes guardan primaria, secundaria, melee, granadas, accesorios independientes por arma y skin. Las bajas dan 100 XP; el nivel desbloquea armas y skins. El menú aplica los bloqueos y `Gun Game` recorre el catálogo completo por bajas. Se guarda localmente en `user://knaw_profile.json`.

## Formatos y pruebas

- [`docs/GMDL_FORMAT.md`](docs/GMDL_FORMAT.md): armas y accesorios de modelo.
- [`docs/GMAT_FORMAT.md`](docs/GMAT_FORMAT.md): accesorios.
- [`docs/GMCL_FORMAT.md`](docs/GMCL_FORMAT.md): colecciones de armas.
- [`docs/MAP_FORMAT.md`](docs/MAP_FORMAT.md): mapas.
- [`docs/ROADMAP.md`](docs/ROADMAP.md): estado completo, parcial y pendiente.
- [`docs/PERFORMANCE_PROFILE.md`](docs/PERFORMANCE_PROFILE.md): perfil comparativo reproducible y sus límites.

La suite headless se ejecuta con:

```sh
godot --headless --path . --editor --quit
godot --headless --path . --script tests/run_tests.gd
godot --headless --path . --script tests/test_profile_store.gd
godot --headless --path . --script tests/test_effect_pool.gd
godot --headless --path . --quit-after 120
# En dos terminales, smoke de partida LAN/IP local:
KNAW_SMOKE_ROLE=game_host KNAW_SMOKE_PORT=24567 godot --headless --path . --script tests/test_network_smoke.gd
KNAW_SMOKE_ROLE=game_client KNAW_SMOKE_PORT=24567 godot --headless --path . --script tests/test_network_smoke.gd
# En otra pareja de terminales, smoke de protocolo incompatible:
KNAW_SMOKE_ROLE=protocol_host KNAW_SMOKE_PORT=24568 godot --headless --path . --script tests/test_network_smoke.gd
KNAW_SMOKE_ROLE=protocol_client KNAW_SMOKE_PORT=24568 godot --headless --path . --script tests/test_network_smoke.gd
# Backend gráfico virtual para verificar posiciones MultiMesh:
xvfb-run -a godot --path . --rendering-method gl_compatibility --script tests/run_tests.gd
# Perfil reproducible de mapas y runtime:
godot --headless --path . --script tests/profile_performance.gd
# Contadores de render con backend virtual (llvmpipe; no representa una GPU física):
xvfb-run -a godot --path . --rendering-method gl_compatibility --script tests/profile_performance.gd
```

Las suites comprueban compatibilidad legacy, diagnósticos de contenido, mapas y recursos instalados, carga de edificios GLB, sus colliders y ruta de navmesh alrededor de ellos, dianas y daño, clamps de postprocesado, avisos de complejidad, ataques especiales, F6, navegación y reutilización del cache de aristas entre bots, batching estático, perfil/loadouts persistentes, desbloqueos, skins y Gun Game. La suite principal pasó **186 aserciones headless** y **194 con Xvfb/GL Compatibility**. También pasaron importación de Godot 4.7.2 y arranque headless de 120 frames; las verificaciones previas de pooling (15 aserciones), benchmark reproducible y smoke de red se conservan en [`docs/PERFORMANCE_PROFILE.md`](docs/PERFORMANCE_PROFILE.md) y esta hoja de ruta. Los diagnósticos de fixtures inválidas y complejidad GMDL son esperados. Xvfb registró mensajes de texturas liberadas al cerrar, tras completar correctamente las 194 aserciones.

## Límites conocidos

- F6 es una recarga manual, no un watcher de archivos. Los nuevos archivos aparecen al crear el menú; F6 solo recarga el contenido actualmente seleccionado.
- El navmesh se hornea de forma asíncrona al cargar el mapa, a partir de colisionadores estáticos de la capa 1; los bots siguen la superficie con `NavigationAgent3D`. Está verificada una ruta de bot que rodea una pared. Si no hay superficie útil o la ruta del grafo exige un salto, se conserva Dijkstra: conecta waypoints visibles a ≤14 m y ≤2 m de diferencia vertical; `navlink` añade enlaces bidireccionales y `jump` ejecuta el impulso de salto. El bake no se actualiza automáticamente ante cambios de geometría durante la partida. El campo de tiro `range.map` ofrece cinco dianas reactivas a distancias marcadas.
- El perfil se guarda como JSON local sin cifrar en `user://knaw_profile.json`; el progreso no se sincroniza entre dispositivos.
- `EffectPool` reutiliza las trazadoras del jugador y los bots, los casquillos, los impactos y el confeti de objetos rompibles. Las partículas ambientales y decals declarados en mapas son contenido estático; no se generan decals dinámicos de impactos.
- El batching solo cubre `box`, `wedge`, `stairs`, `cylinder`, `sphere` y `cone` estáticos, agrupados por recurso de material y celdas de 24×12×24 m. Excluye objetos con nombre, emisión/glow o transparencia; mantiene las colisiones fuente y no procesa geometría dinámica ni otros comandos.
- El parser avisa si un arma supera 500 piezas; el menú marca nombres duplicados entre mapas, armas y accesorios, comparando las etiquetas visibles sin distinguir mayúsculas.
- En este checkout, `astillero_07.map` (6.503 objetos) y `distrito_metro.map` (4.708) superan el umbral de aviso de complejidad de 1.200 objetos, aunque ambos mapas se construyen correctamente.
- El multiplayer se ha probado entre procesos en localhost; la conexión entre equipos de una LAN física y el acceso desde Internet aún no se han probado. La sesión actual es de hasta cuatro jugadores, sin bots y en modo clásico.
- Se añadieron dos optimizaciones de bots: cache compartido de aristas de waypoints por partida (se vacía al iniciar o recargar con F6) y descarte por distancia al cuadrado en `separation()` antes de calcular la raíz. El perfil reproducible también respaldó reutilizar los tokens de líneas expandidas: la mediana de construcción bajó 6,13% en `distrito_metro.map` y 9,84% en `astillero_07.map`; no hubo una mejora consistente en mapas pequeños. La evaluación de render en GPU física sigue pendiente; resultados y límites en [`docs/PERFORMANCE_PROFILE.md`](docs/PERFORMANCE_PROFILE.md).
- No hay ragdoll ni materiales PBR.
- La detección compara nombres visibles de recursos, no los nombres de archivo.
