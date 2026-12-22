# Formato .map

Un mapa es un archivo de texto en `maps/`. El menu lista todos los `.map`
que encuentre y muestra el nombre de la linea `map "Nombre"`.

Reglas generales:

- Una orden por linea. `#` es comentario. Las lineas vacias se ignoran.
- Los textos con espacios van entre comillas: `sign "VAULT 1.1" pos ...`
- Coordenadas estilo Godot en metros: `x` este, `y` arriba, `z` sur.
  Mirar a `-z` es mirar al norte.
- `pos` es el **centro** de la pieza. `size` es el tamano completo.
- `rot` y `yaw` van en grados.
- Si una linea esta mal, sale un warning con su numero y se salta solo
  esa linea. Un material no definido se pinta magenta.

## Nombre, spawns y waypoints

```
map "Ciudad"
spawn team A pos -4.5 0.1 33 yaw 0
spawn team A pos 4.5 0.1 33 yaw 0
spawn team B pos -4.5 0.1 -33 yaw 180
spawn team B pos 4.5 0.1 -33 yaw 180
waypoint pos 0 0.1 0
```

- Pon varios `spawn team A` y varios `spawn team B`: el jugador y los
  bots aparecen en uno al azar de su equipo, tambien al respawnear.
- `yaw 0` mira a `-z`, `yaw 90` a `-x`, `yaw -90` a `+x`, `yaw 180` a `+z`.
- Sin equipo (`spawn pos ...`) se asume equipo A, como en mapas viejos.
- Los `waypoint` son los puntos por los que patrullan los bots. Ponlos
  en calles y zonas transitables; si un mapa no tiene, los bots usan
  los spawns y el centro.

## Materiales

```
texture concrete assets/textures/concrete.png uv 5 rough 0.94
texture road assets/textures/road.png uv 1 9 rough 0.9
color orange 1.0 0.42 0.06 rough 0.25 glow 2.4
```

- `texture nombre ruta`: ruta relativa a la raiz del proyecto.
- `uv 5` repite la textura 5x5 por cara; `uv 1 9` repite 1 en horizontal
  y 9 en vertical. `uvrot 90` gira la textura del material.
- `color nombre r g b`: color plano de 0 a 1. `glow` lo hace emitir luz.
- `rough` mate/brillo, `metal` cuanto de metalico.
- Los materiales se pueden definir en cualquier parte del archivo.

## Cajas y cilindros

```
box concrete pos 0 0.55 12 size 7.0 1.10 0.55
box cyan pos 0 1.04 -2 size 2.3 0.08 0.7 nocollide
cylinder concrete pos 8 1.5 -8 radius 0.6 height 3.0 sides 12
```

Con colision por defecto; `nocollide` deja la pieza solo visual
(marcas del suelo, filos brillantes).

## UV por cara y rotacion de textura

En `box`, `wedge` y `stairs` puedes ajustar la textura por cara:

```
box road pos 0 0.03 0 size 12 0.06 76 nocollide uvface top 1 9 0
box road pos 0 0.045 0 size 76 0.06 12 nocollide uvface top 1 9 90
box windows pos -21 4.5 -21 size 24 9 24 uvface ends 4 1.5 uvface side 4 1.5 uvface top 8 8
box concrete pos 0 1 0 size 4 2 4 uv 2 1 uvrot 90
```

- `uv x y` escala todas las caras de esa pieza; `uvrot grados` las gira.
- `uvface cara x y rot` solo esa cara. El ultimo numero es la rotacion
  de la textura en esa cara (0, 90, 180, 270...).
- Caras: `top`, `bottom`, `front` (+z), `back` (-z), `left` (-x),
  `right` (+x) y `slope` (la pendiente de una cuna).
- Alias: `side` = left+right, `ends` = front+back, `all` = todas.
- Ejemplo carretera: la textura tiene la linea amarilla en vertical.
  En una calle que va en `z`, `uvface top 1 9 0` la estira a lo largo;
  en una calle que va en `x`, `uvface top 1 9 90` la gira para que la
  linea siga la calle.

## Cunas (wedge) y escaleras de peldaños (stairs)

```
wedge dark_metal pos 17 1.4 2.5 size 5.0 2.8 7.0
wedge roof pos 21 7.2 25.5 size 24 2.4 11 uvface slope 8 3
stairs concrete pos -7.4 4.5 -21 size 3.0 9.0 18 steps 18
```

- La cuna tiene la arista alta atras (`-z`), la pendiente bajando hacia
  `+z` y la base plana: encaja contra el suelo y contra muros sin
  huecos, a diferencia de una caja rotada.
- Orientacion con `rot`: `0 0 0` sube hacia `-z`, `0 180 0` sube hacia
  `+z`, `0 -90 0` sube hacia `+x`, `0 90 0` sube hacia `-x`.
- Dos cunas enfrentadas hacen un tejado a dos aguas (ver `ciudad.map`).
- `stairs`: peldaños macizos que suben hacia `-z`. `pos` es el centro
  de todo el bloque, `size` el total y `steps` el numero de peldaños.
  Se orienta igual que la cuna.
- Ambas aceptan `nocollide` y opciones UV.

## Carteles y escaleras de mano

```
sign "SALIDA" pos 10 3 0 yaw -90 color 1.0 0.8 0.3
ladder pos -17 0 -2.82 top 3.2 normal 0 0 1 mat orange
```

En la escalera, `pos` es la base pegada a la pared, `top` la altura a
la que llega y `normal` hacia donde mira, hacia fuera de la pared.

## Ejemplo minimo

```
map "Prueba"
spawn team A pos 0 0.1 10 yaw 0
spawn team B pos 0 0.1 -10 yaw 180
texture concrete assets/textures/concrete.png uv 6 rough 0.94
color orange 1.0 0.42 0.06 glow 2.4
box concrete pos 0 -0.25 0 size 40 0.5 40
wedge concrete pos 0 1.0 -4 size 4.0 2.0 6.0
stairs concrete pos 6 1.0 -4 size 3.0 2.0 6.0 steps 6
box orange pos 0 2.05 -7 size 4.1 0.1 0.4 nocollide
waypoint pos 0 0.1 0
```

## Luces, particulas, sonido, decals, rompibles, zonas y triggers

```text
light pos x y z color r g b intensity 1.5 range 8 shadow 1 name farola
particle pos x y z type snow|smoke|spark|confetti count 200 lifetime 4 area 40 2 40 size 0.09 color r g b speed 1
sound pos x y z file assets/sounds/jingle.wav loop 1 volume -14 range 30
decal material pos x y z size x y z rot x y z
breakable material pos x y z size x y z rot x y z health 40 color r g b
zone snow pos x y z size x y z slow 0.55
zone water pos x y z size x y z slow 0.62
trigger pos x y z size x y z on_enter "message:Hola" once 1 team A
```

- `light` es una OmniLight3D de verdad: ilumina la escena, no solo brilla el material.
- `particle`: nieve cayendo, humo de chimenea, chispas o confeti. `area` es la caja de emision.
- `sound`: AudioStreamPlayer3D posicional. Con `loop 1` repite (viento, musica).
- `decal`: pegatina proyectada a lo largo de su eje -Y local. Suelo: `rot 0 0 0`. Pared que mira a +z: `rot 90 0 0`. El `size` es la caja de proyeccion.
- `breakable`: caja con vida; al romperse suelta confeti del `color` indicado y suena.
- `zone snow|water` (tambien vale empezar la linea con `snow` o `water`): ralentiza al jugador y a los bots dentro, cambia el sonido de pasos y salpica al entrar en agua. `novisual` oculta la caja translucida.
- `trigger`: al entrar un jugador o bot ejecuta el evento. Eventos: `message:texto`, `toggle:nombre`, `show:nombre`, `hide:nombre`, `light:nombre:on|off|toggle`, `heal:50`, `ammo`, `sound:ruta`.
- Cualquier `box`, `wedge`, `stairs`, `cylinder`, `light` o `breakable` puede llevar `name puerta` para que un trigger lo toque.

## Ambiente por mapa, include, meta y geometria nueva

```text
meta author "Tu nombre"
meta description "Lo que se lee en el menu"
meta players 4-12
meta modes "TDM"
sky top 0.02 0.04 0.10 horizon 0.20 0.25 0.40 ground 0.03 0.04 0.06
fog color 0.08 0.10 0.16 density 0.012
sun rot -38 42 0 color 1 0.75 0.55 intensity 0.8 shadow 1
ambient color 0.35 0.45 0.65 energy 0.35
music assets/sounds/noche.wav volume -18
include "materials/comunes.txt"
color cristal 0.6 0.85 1 alpha 0.32 rough 0.08
sphere marble pos 0 6 0 radius 2
cone roof_tiles pos 20 9 20 radius 5 height 4 sides 14
clip pos 0 8 -40 size 80 16 1
bulletclip pos 0 3 0 size 10 6 0.5
light pos 0 5 0 color 1 0.8 0.5 intensity 1.4 range 14 flicker 0.6
```

- Lo que el mapa no declare de ambiente usa los valores de siempre.
  `music` suena en bucle durante la partida (.wav y .ogg).
- `include "ruta"` pega las lineas de otro archivo en ese punto.
  La ruta se busca desde `res://` y luego relativa al mapa. Vale
  para materiales compartidos; los prefabs con `pos` llegan en la 1.4.
- `meta` se muestra en el menu al seleccionar el mapa.
- `alpha` en `color` y `texture`: cristal, agua, hologramas.
- `sphere` y `cone` con colision de verdad (`nocollide` para decorar).
- `clip` es un muro invisible que bloquea todo; `bulletclip` solo
  bloquea disparos y deja pasar jugadores, ideal delante de spawns.
- `flicker 0..1` en una `light`: parpadeo de neon averiado o antorcha.
