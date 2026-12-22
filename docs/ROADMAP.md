# Hoja de ruta — PF Movement Godot

## Resumen ejecutivo

1. **Fiabilidad y ritmo de contenido — completado:** recarga manual, diagnósticos de errores y pruebas de compatibilidad para mapas y armas.
2. **Manejo y ciclos de armas — implementado, con límites específicos:** ADS/equipamiento, dispersión progresiva, ráfagas, cerrojo/bomba y recarga por cartucho, manteniendo compatibles los archivos actuales.
3. **Objetivos y navegación — parcial:** hay modos de objetivo, navegación de bots con navmesh y fallback por rutas/enlaces de salto; los límites del bake y la lógica avanzada se detallan abajo.
4. **Integración y acabado — mayormente completado:** pruebas de contenidos, feedback, interfaz, pooling y batching; las funciones parciales se describen en su sección.
5. **Multiplayer LAN/IP — base implementada y verificada localmente:** host autoritativo, hasta cuatro jugadores y sincronización de input/estado.

Tras verificar multiplayer, esta continuación implementó dos optimizaciones concretas de bots y añadió un perfil reproducible de carga/runtime. El perfil respaldó además reutilizar tokens durante la construcción de mapas grandes; las cifras y los límites de la medición gráfica se detallan en [Perfil comparativo de rendimiento](PERFORMANCE_PROFILE.md).

## Criterio de estado

Las mejoras se marcan como **completas** cuando están implementadas y verificadas en el proyecto, **parciales** cuando hay una versión limitada pero no cubre el objetivo original y **pendientes** cuando todavía no están implementadas. Los formatos nuevos mantienen defaults para que los archivos antiguos sigan funcionando.

## Completado y verificado

### Fiabilidad y flujo de contenido

- El menú descubre mapas, armas sueltas, colecciones y accesorios al crearse. **F6** recarga mapa y arma equipada, preserva munición/reserva/modo disponible y actualiza objetivos y `navlink` recibidos por los bots.
- Los formatos conservan sintaxis legacy como `stat auto` y `sound ruta pitch`. El parser informa stats desconocidos/no válidos, slots duplicados y requisitos de sight con archivo y línea.
- Los diagnósticos de `include` conservan el archivo/línea original. Los avisos globales de mapa (complejidad y nombres de objetos duplicados) identifican el mapa raíz y usan línea 0.
- Los errores de material mantienen el material magenta y dejan un diagnóstico. El menú reúne los nombres visibles de mapas, armas (incluidas entradas de colecciones) y accesorios; marca colisiones sin distinguir mayúsculas.
- Las pruebas recorren mapas, armas, colecciones y accesorios incluidos, compatibilidad legacy, fixtures inválidas, ataques especiales, recámara, modos, F6 y descubrimiento de armas; comprueban objetivos y `navlink` tras F6, rutas por grafo y reutilización de sus aristas entre bots, salto explícito, bake runtime de navmesh, ruta de bot alrededor de obstáculos, carga de GLB, colliders, dianas, postprocesado, aviso GMDL (>500 piezas), comparativa, registro común de nombres y el loadout completo. El batching comprueba las seis primitivas, sus posiciones, transformaciones jerárquicas, exclusiones y colisiones. Esta integración pasó 186 aserciones principales headless y 194 con Xvfb/GL Compatibility; además, Distrito Rojo importó cuatro instancias de modelos, bloqueó el raycast del edificio y el navmesh encontró un rodeo. Las verificaciones previas de pooling (15 aserciones), importación, arranque de 120 frames, benchmark y smoke multiplayer entre procesos Godot 4.7.2 siguen vigentes.

### Manejo, combate e interfaz

- Stats de ADS/equipamiento/sprint, movimiento, bloom, dispersión y retroceso simple; modos auto/semi/burst, `cycle`, `chamber` y recarga de cargador o por cartucho.
- Disparo hitscan o proyectil, caída de daño, penetración configurada, multiplicadores por zona corporal, trazadoras y casquillos.
- Ataques de granada con daño radial/fusible y melee con alcance/cooldown, configurables por arma.
- Accesorios con slots, alias `grip`/`underbarrel`, requisitos/conflictos, piezas ocultables, óptica/sight, láser y linterna; modificadores de arma y tipos AP, hollow point y tracer.
- HUD con killfeed, hitmarker, dirección del daño, números de daño con F3, aviso de munición baja y marcador de equipos con Tab. El modo burst se etiqueta como BURST.
- El menú compara dos armas en una gráfica de daño frente a distancia e indica daño, RPM y cargador. El falloff se interpola linealmente entre `falloff_start` y `falloff_end`; se verificó la construcción del modal y la carga de sus dos series.

### Multiplayer LAN/IP

- `NetworkSession` usa ENet/UDP, puerto configurable (por defecto `24567`), un máximo de cuatro jugadores y protocolo v2; una versión incompatible se rechaza de forma explícita.
- El host es autoridad de movimiento, salud, daño, combate, score y respawn. Los clientes envían input fiable a 30 Hz; el host simula a los jugadores y transmite snapshots a 20 Hz con entrega `unreliable_ordered`. El cliente diferencia su jugador local de las réplicas remotas, interpola avatares y recibe score/eventos de killfeed.
- Se balancean equipos según el roster actual, sin depender del ID de peer asignado por ENet. `tests/test_network_smoke.gd` pasó con dos procesos Godot en localhost: conexión, movimiento/input, daño, muerte, score, respawn, desconexión del host y rechazo de versión incompatible.

### Mapas

- Geometría y materiales, UV por cara, ambiente, sol con sombra, niebla, exposición y bloom ajustables por mapa, luces omni/spot con flicker, emisión local `glow`, partículas, sonido, decals, zonas snow/water, triggers, puertas, rompibles y escaleras.
- `model` carga escenas locales `.glb`, `.gltf` o `.tscn` y crea un collider estático aproximado a partir de las AABB de sus mallas para física y navegación; `nocollide` lo omite. `maps/distrito_rojo.map` integra tres modelos únicos del pack Quaternius Downtown City Megakit (cuatro instancias), con spawns equilibrados, cobertura lateral, objetivo central y waypoints. Los modelos del pack se distribuyen bajo CC0 1.0; su atribución está en `assets/third_party/shooter-asset-library/ATTRIBUTION.md`.
- Pickups de salud/munición, objetivos hill/dom, múltiples spawns por equipo, `include`, `prefab` con transform simple y `repeat` geométrico.
- Aviso por complejidad de mapa (por defecto más de 1200 objetos) y por más de 100 pickups.
- Campo de tiro en `range.map` con cinco dianas reactivas, distancias marcadas, daño, reposición y cero bots en modo `PRACTICE`.
- El parser avisa si un arma supera 500 piezas; se probaron los clamps de exposición y glow.

### Efectos transitorios

- El autoload `EffectPool` reutiliza trazadoras del jugador y bots, casquillos, impactos y partículas de ruptura; conserva hasta 48 instancias inactivas por tipo. Los emisores y decals del mapa son persistentes, y actualmente no hay decals dinámicos de impactos que requieran pooling.

### Rendimiento y geometría estática

- El batching agrupa `box`, `wedge`, `stairs`, `cylinder`, `sphere` y `cone` por recurso de material y celda de 24×12×24 m. Usa `MultiMesh` para geometría idéntica y `SurfaceTool` para fusionar las restantes; mantiene colisionadores y transformaciones jerárquicas. Omite objetos con nombre, emisión/glow y transparencia. Verificado con fixture y suites headless/gráfica.
- Las aristas calculadas para Dijkstra se guardan en un diccionario compartido por los bots de la partida; se vacía al iniciar otra partida o recargar con F6. Una prueba confirma que una segunda instancia reutiliza el cache y conserva la ruta/navlinks. `separation()` compara primero distancias al cuadrado y solo calcula la raíz dentro del radio original de 1,3 m. El perfil en `tests/profile_performance.gd` midió seis mapas y cuatro escenarios runtime; reutilizar tokens redujo el tiempo mediano de construcción 6,13% en `distrito_metro.map` y 9,84% en `astillero_07.map`, sin mejora consistente en los mapas pequeños. El p95 de física headless quedó entre 2,014 y 7,130 ms en los escenarios medidos. Resultados reproducibles en [PERFORMANCE_PROFILE.md](PERFORMANCE_PROFILE.md).

### Perfil, desbloqueos y modos

- Tres clases persistentes guardan primaria, secundaria, melee, granadas, accesorios independientes por arma y skin. Las bajas suman 100 XP; el nivel se deriva del XP y desbloquea armas/skins. El menú deshabilita opciones bloqueadas y pasa el payload completo a partida; se comprobó aplicación de ataques, alternancia 1/2 con munición independiente y skin sin mutar el material fuente.
- `Gun Game` avanza por baja del jugador a través de las seis armas del catálogo, impide cambiar a la secundaria y se completa al llegar al final sin desbordar la secuencia.

## Parcial

- **Navegación de bots:** el mapa hornea de forma asíncrona un `NavigationMesh` desde colisionadores estáticos de la capa 1; `NavigationAgent3D` sigue una ruta de superficie verificada alrededor de una pared. Dijkstra por waypoints visibles (≤14 m, diferencia vertical ≤2 m) y enlaces bidireccionales `navlink` siguen activos como fallback, con salto explícito y propagación verificada tras F6. El bake es inicial por carga: no incorpora geometría dinámica ni se actualiza ante cambios durante la partida.
- **Recarga:** F6 evita volver al menú y conserva el estado esencial, pero no hay watcher de sistema de archivos. El menú vuelve a escanear al reconstruirse; F6 no añade un arma nueva a la lista abierta.
- **Granada y melee:** los ataques son jugables y configurables, pero no existen clases separadas de equipo, modelos propios de arma melee ni secuencias completas de animación/equipamiento para estos objetos.
- **Reutilización de mapas:** `prefab`/`include` rota y traslada la posición de las líneas compatibles; en esta fase no constituye una jerarquía de escenas con parámetros ni transformación completa de todos los campos angulares.
- **Iluminación:** el mapa admite luces omni/spot, sol, sombras, glow y postprocesado por mapa. La acción `light:` de trigger solo controla luces omni.
- **Objetivos y spawn:** hill/dom capturan y puntúan por equipo; los bots eligen objetivos neutrales o enemigos; los spawns se eligen entre puntos del equipo y el jugador tiene protección breve tras reaparecer. No se evalúa seguridad del spawn ni hay lógica avanzada de rondas.
- **Alcance de red:** la verificación de multiplayer fue entre procesos en localhost; aún no se probó entre equipos de una LAN física ni por Internet. La sesión actual es de hasta cuatro jugadores, modo clásico y sin bots; no incluye matchmaking, relay/NAT traversal, autenticación, servidor dedicado ni voz. Las conexiones externas pueden requerir habilitar/redirigir el puerto UDP elegido.
- **Validación de complejidad:** mapas y armas generan avisos por cantidad de objetos/piezas y pickups; son diagnósticos, no límites de rendimiento. En esta integración, `astillero_07.map` (6.503 objetos) y `distrito_metro.map` (4.708) se construyen correctamente, pero superan el umbral configurado de 1.200 y emiten el aviso. El registro del menú compara nombres visibles, no sus nombres de archivo.
- **Rotura:** los objetos rompibles tienen salud y efecto visual/sonido; no simulan una respuesta física detallada por material.

## Pendiente

- **Validación de render en GPU física:** la pasada GL Compatibility se ejecutó bajo Xvfb con Mesa llvmpipe por software; registra contadores de renderer, pero sus tiempos no representan hardware gráfico real. Para priorizar más optimizaciones de render falta una comparación en GPU y resolución representativas. El perfil CPU/mapa y la comparación de construcción ya están completados; no se aplicaron cambios adicionales sin evidencia A/B adecuada.

## Fuera de esta fase

Ragdoll y texturas PBR quedan para una etapa posterior.
