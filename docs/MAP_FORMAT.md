# Formato `.map`

Un mapa puede ser un archivo de texto `.map` o una escena Godot `.tscn`/`.scn` dentro de `maps/`. El menú descubre los tres formatos al construirse y muestra `map "Nombre"` para `.map`; las escenas usan el nombre raíz o su metadata `map_name`. Mientras el menú está abierto, los cambios se detectan por sondeo cada 1,5 s y **ACTUALIZAR** fuerza un nuevo escaneo. Los `.map` pueden incluir otros archivos para materiales o prefabs.

## Reglas generales y spawns

Una orden por línea; `#` es comentario; los textos con espacios van entre comillas. Coordenadas en metros con `y` hacia arriba; `-z` es norte. `pos` es el centro de una pieza; `size` es su tamaño completo. `rot` y `yaw` usan grados.

```text
map "Ciudad"
meta author "Nombre"
meta description "Arena local"
meta players 4-12
meta modes "TDM"
spawn team A pos -4.5 0.1 33 yaw 0
spawn team B pos 4.5 0.1 -33 yaw 180
waypoint id plaza pos 0 0.1 0
waypoint id tejado pos 3 2.5 -8
navlink from plaza to tejado jump
```

Se pueden declarar varios spawns por equipo. La selección inicial local, la asignación ENet del host y los spawns iniciales/de respawn de bots priorizan puntos a 12 m o más del enemigo más cercano, usando distancia horizontal; si ninguno cumple, eligen el de menor riesgo y conservan un desempate determinista según el índice fallback. En la reaparición de jugadores humanos sigue activo el selector aleatorio existente. `spawn pos ...` sin equipo pertenece a A por compatibilidad. Un waypoint puede conservar la forma legacy `waypoint pos x y z` o declarar un ID único con `waypoint id <id> pos x y z`; los IDs permiten crear enlaces explícitos. `navlink from <id> to <id> [jump]` se resuelve después de leer todos los waypoints, conecta ambos sentidos y emite diagnóstico si falta un ID o el enlace se apunta a sí mismo. `jump` marca un salto que el bot intenta al acercarse al extremo de salida.

Al cargar el mapa en el árbol de escena, `MapBuilder` hornea un `NavigationMesh` asíncrono a partir de colisionadores estáticos de la capa 1 y activa una `NavigationRegion3D` si el bake produce polígonos. Los bots usan `NavigationAgent3D` para seguir esas superficies; la geometría dinámica no se incluye ni provoca un nuevo bake durante la partida. Dijkstra sigue disponible como fallback: conecta automáticamente waypoints a ≤14 m, con diferencia vertical ≤2 m y línea despejada; los `navlink` permiten atravesar discontinuidades mayores y `jump` conserva el salto explícito. La evitación local sigue activa. Si no hay waypoints, se usan posiciones de spawn/centro como fallback. `meta modes "PRACTICE"` marca un mapa de práctica y el menú fija los bots en cero.

## Mapas como escenas Godot

Una escena de mapa debe tener una raíz `Node3D`; su contenido se instancia bajo `MapBuilder` y participa en el bake asíncrono de navegación. Los marcadores son nodos `Marker3D` (o cualquier `Node3D`) en estos grupos:

| Grupo | Uso |
|---|---|
| `map_spawn_a` / `map_spawn_b` | Punto de aparición del equipo; posición global y yaw global se leen del nodo. Añade uno o más por equipo. |
| `map_waypoint` | Punto de ruta de bot. La metadata opcional `waypoint_id` fija su identificador; si falta, se usa el nombre del nodo. |
| `map_navlink` | Enlace entre waypoints. Requiere metadata `from_id` y `to_id`; `jump = true` marca un salto. |
| `map_objective` | Nodo existente con señal `score_awarded`, como los objetivos de Knaw. |
| `map_zone` | Volumen lógico descrito por metadata opcional `zone_type`, `zone_size` (`Vector3`) y `zone_slow`. El origen es la posición global del nodo. |
| `map_named_object` | Objeto que podrá controlarse con triggers de escena; su nombre opcional se establece con metadata `map_object_name` (si no, se usa el nombre del nodo). |

En la raíz se puede definir metadata `map_name`, `author`, `description`, `players` y `modes`. También se acepta un diccionario `map_meta` con esos campos y `map_environment` para los mismos valores de ambiente usados por `.map`. Si la escena incluye un `WorldEnvironment`, se conserva en lugar de crear el entorno predeterminado. Las escenas pueden usar luces, mallas, colisionadores y scripts nativos; los objetivos deben conservar la señal esperada y los cuerpos estáticos deben usar la capa de colisión 1 para contribuir al navmesh. Los grupos de escenas no generan batching automático. Los `.tscn`/`.scn` del proyecto se pueden jugar en local y seleccionar en el modo LAN si todos los participantes tienen los mismos recursos del proyecto.

El mapa `maps/christmas_2026.map` usa el formato de texto existente, se descubre automáticamente y sirve como arena TDM de dos niveles con spawns, waypoints, enlaces de escalera, luces, nieve y triggers.

## Materiales, geometría y UV

```text
texture concrete assets/textures/concrete.png uv 5 rough 0.94 surface concrete resistance 2.0
color orange 1 0.42 0.06 rough 0.25 glow 2.4 glow_range 5 surface metal resistance 3
box concrete pos 0 0.55 12 size 7 1.1 0.55
wedge roof pos 0 2 -4 size 4 2 6 uvface slope 8 3
stairs concrete pos 6 1 -4 size 3 2 6 steps 6
cylinder concrete pos 8 1.5 -8 radius 0.6 height 3 sides 12
sphere marble pos 0 6 0 radius 2
cone roof_tiles pos 20 9 20 radius 5 height 4 sides 14
model assets/third_party/shooter-asset-library/q-downtown-building-large-2.glb pos -33 0 -22 rot 0 0 0 scale 1 1 1 name bloque_noroeste
```

`texture` toma ruta desde `res://`; `color` define material plano. `rough`, `metal`, `alpha`, `surface` y `resistance` pueden acompañar materiales. `glow` y `glow_range` en `color` emiten y crean una luz local omni pequeña; la emisión no es una fuente de luz sin `glow_range`. `surface` y `resistance` se guardan como metadatos para impactos/penetración; no generan un sistema completo de sonidos por superficie.

`box`, `wedge`, `stairs`, `cylinder`, `sphere`, `cone`, `clip` y `bulletclip` son geometría y colisión salvo `nocollide`. `clip` bloquea todo; `bulletclip` bloquea disparos pero deja pasar cuerpos. Las caras UV aceptan `uv`, `uvrot` y `uvface`: `top`, `bottom`, `front`, `back`, `left`, `right`, `slope`; aliases `side`, `ends` y `all`.

`model <ruta> pos x y z [rot x y z] [scale x y z] [name id] [nocollide]` carga una escena local `.glb`, `.gltf` o `.tscn`; la ruta puede empezar por `res://` o ser relativa a la raíz del proyecto. Si se omite `rot` o `scale`, se usan cero y `(1, 1, 1)`; los tres componentes de escala deben ser positivos. Por defecto el parser añade un `StaticBody3D` en capa 1 y un `BoxShape3D` que contiene la unión de las AABB locales de sus `MeshInstance3D`; sirve como bloqueo aproximado para edificios y bake de navmesh, no como colisión detallada ni como acceso a interiores. `nocollide` conserva solo lo visual. Los modelos importados no se fusionan en el batching estático.

Al terminar de construir el mapa, el batching estático procesa `box`, `wedge`, `stairs`, `cylinder`, `sphere` y `cone`. Agrupa por recurso de material y celda espacial de 24×12×24 m; las mallas idénticas usan `MultiMesh` y las demás se fusionan con `SurfaceTool`. Oculta solo las mallas fuente: conserva sus colisionadores y las transformaciones de sus padres. Los objetos con `name`, materiales emisivos/glow y materiales transparentes se excluyen. No se aplica a geometría dinámica ni a los demás comandos.

## Señales y escaleras de mano

```text
sign "SALIDA" pos 10 3 0 yaw -90 color 1 0.8 0.3
ladder pos -17 0 -2.82 top 3.2 normal 0 0 1 mat orange
```

En `ladder`, `pos` es la base junto a la pared; `top` define la altura y `normal` apunta hacia fuera de la pared. `sign` usa texto, posición, yaw y color.

## Ambiente, luces y objetos

```text
sky top 0.02 0.04 0.10 horizon 0.20 0.25 0.40 ground 0.03 0.04 0.06
fog color 0.08 0.10 0.16 density 0.012
sun rot -38 42 0 color 1 0.75 0.55 intensity 0.8 shadow 1
ambient color 0.35 0.45 0.65 energy 0.35
music assets/sounds/noche.wav volume -18
postprocess exposure 1.0 glow 1 glow_intensity 0.55 glow_strength 0.85 glow_bloom 0.08
light pos 0 5 0 type spot direction 0 -1 0 angle 35 color 1 0.8 0.5 intensity 1.4 range 14 shadow 1 flicker 0.6
particle pos 0 4 0 type snow count 200 lifetime 4 area 40 2 40 size 0.09 color 0.8 0.9 1 speed 1
sound pos 0 3 30 file assets/sounds/jingle.wav loop 1 volume -14 range 30
decal concrete pos 0 0.04 0 size 4 0.2 4 rot 0 0 0
breakable concrete pos 0 1 2 size 1 2 0.3 health 40 color 1 0.4 0.1
target pos 0 1.1 -5 size 1.2 1.8 0.2 health 500 reset 2 label "5 m"
zone water pos 0 0 0 size 8 2 8 slow 0.62
```

`light` acepta `type omni|spot`; las spot usan `direction` y `angle`; ambas admiten `range`, `intensity`, `shadow`, `name`, `flicker` y `flicker_speed`. `sun` tiene sombras. El ambiente define cielo, fog y ambient; `postprocess` ajusta exposición (clamp 0.1–4), glow, intensidad/fuerza (0–2) y bloom (0–1). `music` se reproduce en bucle.

`particle` crea partículas de nieve, humo, chispas o confeti; `area` describe volumen de emisión. `decal` proyecta por su eje local -Y. `breakable` tiene salud y efecto visual/sonoro al romperse, sin simulación física detallada por material. `target` crea una diana con salud y reaparición automática tras `reset` segundos. `zone snow|water` ralentiza jugador/bots y altera efectos visuales/sonoros.

Los emisores `particle` y los `decal` definidos en el mapa permanecen mientras se carga ese mapa, por lo que no se gestionan como efectos transitorios. `EffectPool` reutiliza los efectos temporales de disparo y ruptura; el formato aún no genera decals dinámicos de impactos.

## Pickups, objetivos, puertas y triggers

```text
pickup health pos 0 1 0 respawn 15
pickup ammo pos 4 1 0 respawn 20
objective hill name Centro pos 0 0 0 radius 6 score_time 5
objective dom name A pos -8 0 0 radius 5 team A
door concrete pos 10 1 0 size 1 2.2 0.2 label "Entrada"
trigger pos 0 1 0 size 4 3 4 on_enter "message:Hola" once 1 team A
```

Los pickups de salud restauran hasta 40 puntos; los de munición rellenan arma/reserva y reponen granadas según la configuración. `respawn` controla el tiempo de reaparición; 0 los deja agotados después de usarlos. Los objetivos `hill` y `dom` se capturan si solo hay un equipo presente y puntúan periódicamente mientras el equipo conserve control. `team` fija el propietario inicial.

`door` crea una puerta interactiva; el jugador la activa con **E**. Los triggers admiten `on_enter`, `once` y filtro `team`. Eventos: `message:texto`, `toggle:nombre`, `show:nombre`, `hide:nombre`, `light:nombre:on|off|toggle`, `heal:50`, `ammo`, `sound:ruta`, `kill` o `damage`. Las acciones `toggle/show/hide` buscan objetos declarados con `name`; `light:` enciende, apaga o alterna luces `OmniLight3D` y `SpotLight3D` nombradas.

## Includes, prefabs y repetición

```text
include "materials/common.map"
prefab "prefabs/crate_cluster.map" pos 12 0 -4 rot 0 90 0
repeat 8 step 0.5 0 0 box concrete pos -2 1 0 size 0.3 2 0.3
```

`include` expande líneas de otro archivo. La ruta puede ser `res://...` o relativa al archivo actual; se detectan ciclos. `prefab` es un include con transformación: aplica desplazamiento/rotación a `pos` y suma `rot` en comandos compatibles. La rotación no transforma completamente todos los campos angulares del formato.

`repeat N step dx dy dz <comando>` replica `box`, `wedge`, `stairs`, `cylinder`, `sphere`, `cone` o `breakable`; `N` es entero y se limita a 256. El comando replicado debe declarar `pos`.

## Diagnósticos y límites

Los errores de materiales y comandos desconocidos emiten diagnósticos con origen; los includes conservan archivo/línea. Los avisos globales usan el mapa raíz y línea 0. `meta max_objects 1200` configura el aviso de complejidad (default 1200); se emite otro aviso por encima de 100 pickups. El menú marca etiquetas repetidas de mapas, armas y accesorios mediante un registro común, sin distinguir mayúsculas; no compara nombres de archivo. El parser GMDL avisa por encima de 500 piezas. Las líneas inválidas no tienen todas la misma recuperación: algunos comandos se omiten y otros aplican sus valores por defecto.
