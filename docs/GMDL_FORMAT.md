# Formato `.gmdl`

Un `.gmdl` describe un arma en texto plano dentro de `weapons/`. El menú lo descubre al construirse y muestra el nombre de `weapon "Nombre"`. Al escanear, compara las etiquetas visibles de mapas, armas y accesorios sin distinguir mayúsculas, y marca nombres repetidos; el nombre de archivo no es la clave. Reiniciar o volver al menú vuelve a escanear los recursos; F6 solo recarga el arma ya seleccionada. Las colecciones `.gmcl` y los accesorios `.gmat` se describen en sus guías.

Una orden por línea; `#` inicia comentario; los textos con espacios van entre comillas. Las medidas de las piezas están en metros: `-z` apunta hacia delante, `y` arriba y `x` a la derecha. `pos` indica el centro; `rot` usa grados.

## Stats del arma

```text
weapon "Rifle"
stat damage 34
stat damage_min 12
stat falloff_start 28
stat falloff_end 95
stat headshot_mult 1.6
stat rpm 750
stat mag 30
stat chamber 1
stat reserve 120
stat reload 2.1
stat reload_empty 2.6
reload_type mag
stat reload_shell 0.55
modes auto semi burst
stat burst_count 3
stat burst_delay 0.18
cycle pump
stat cycle_time 0.9
stat pellets 1
stat spread_hip 0.026
stat spread_ads 0.004
stat recoil 0.0105
stat kick 0.028
stat ads_fov 54
stat ads_speed 1.0
stat ads_time 0.28
stat equip_time 0.45
stat sprint_time 0.22
stat walk_mult 0.94
stat bloom 0.004
stat bloom_max 0.03
stat bloom_recover 0.025
stat spread_move_mult 1.6
stat bullet_velocity 720
stat bullet_gravity 2.2
stat penetration 1.0
stat torso_mult 1.0
stat limb_mult 1.0
stat ammo_type ap
stat flash_scale 1.0
stat tracer_color 1 0.72 0.3
```

`stat` acepta números para daño/caída, cadencia, cargador, dispersión, retroceso, manejo, ciclo, recarga, penetración y multiplicadores; `ammo_type` es texto y `tracer_color` requiere tres componentes numéricos. Los valores omitidos conservan defaults legacy.

- `mag` es el tamaño nominal del cargador; `chamber` suma capacidad adicional. Con `chamber 1`, una `mag 7` admite 8 cartuchos en total. La recarga y F6 respetan esa capacidad.
- `modes` acepta `auto`, `semi` y `burst`; V recorre los modos en el orden declarado. `stat auto 1` sigue siendo alias compatible de `modes auto semi`; `stat auto 0`, de `modes semi`.
- `cycle` admite `bolt`, `pump`, `lever` o `none`; `cycle_time` define el intervalo del ciclo.
- `reload_type` acepta `mag` o `shells`. Con `shells`, `reload_shell` marca el tiempo por cartucho. `reload_empty` es un tiempo opcional al recargar desde vacío.
- `bullet_velocity 0` es hitscan; una velocidad positiva crea proyectil y usa `bullet_gravity`. `damage_min`/`falloff_start`/`falloff_end` configuran caída de daño.
- `ammo_type`: `default`, `ap`, `hollow_point` o `tracer`. AP puede penetrar según `penetration` y resistencia del material; hollow point modifica daño corporal; tracer prolonga el efecto de trazadora.
- `tracer_color` configura el color RGB de trazadora.

## Ataques especiales y efectos de accesorio

```text
grenade damage 80 radius 5 fuse 2.4 speed 11 count 1
melee damage 36 range 1.8 cooldown 0.55
effect laser color 0.2 0.8 1 range 24 energy 1
effect flashlight color 1 0.82 0.58 range 24 energy 1
```

Todos los valores de `grenade` y `melee` deben ser no negativos; `count` debe ser entero. Estos ajustes se aplican al arma: G lanza granada y B ejecuta el ataque melee. `effect` acepta `laser` o `flashlight`; su geometría/alcance dependen del slot y de sus parámetros.

## Sonidos, poses y animación

```text
sound shoot assets/sounds/shoot_rifle.wav pitch 1.0
sound reload assets/sounds/reload_mag.wav
sound empty assets/sounds/click.wav
sound cycle assets/sounds/bolt.wav
sound draw assets/sounds/draw.wav
sound ads assets/sounds/ads.wav
sound hit assets/sounds/hitmarker.wav
sound headshot assets/sounds/headshot.wav
sound kill assets/sounds/kill.wav
muzzle pos 0 0.035 -0.56
eject pos 0.045 0.055 0.03 rot 0 0 -55
pose hip pos 0.27 -0.245 -0.62 rot 0 0 0
pose ads pos 0 -0.137 -0.62 rot 0 0 0
pose sprint pos 0.34 -0.34 -0.55 rot 16 -22 6
pose inspect pos 0.25 -0.12 -0.52 rot -14 32 10
anim reload dip 0.095 tilt 0.62
anim draw dip 0.22 time 0.4
anim shoot roll 0.02
```

La forma antigua `sound ruta pitch x` sigue asignando el sonido de disparo. Las acciones reconocidas son `shoot`, `reload`, `empty`, `cycle`, `draw`, `ads`, `hit`, `headshot` y `kill`. `muzzle` define el punto de salida; `eject` define salida y rotación del casquillo. `pose` admite `hip`, `ads`, `sprint` e `inspect`.

Para piezas animables, `group nombre ... tag nombre` crea un grupo etiquetado; `part ... parent grupo` anida piezas. También se admiten animaciones `move` y `hide` por evento, por ejemplo `anim reload hide mag from 0.25 to 0.7` o `anim shoot move slide offset 0 0 0.04 time 0.05 return 0.09`. Los porcentajes `from`/`to` son fracciones del avance de la recarga.

## Materiales, geometría y slots

```text
material gunmetal color 0.13 0.14 0.16 rough 0.55 metal 0.55
material wood color 0.38 0.24 0.13 rough 0.85
part box gunmetal pos 0 0.015 0.05 size 0.055 0.09 0.32
part cyl steel pos 0 0.035 -0.39 radius 0.016 height 0.17 rot 90 0 0 sides 8
part wedge polymer pos 0 -0.04 0.2 size 0.05 0.08 0.12
part sphere steel pos 0.04 0.03 0.05 radius 0.014
group optic pos 0 0.1 -0.1 rot 0 0 0 tag optic
slot optic pos 0 0.085 -0.06
slot grip pos 0 -0.025 -0.34
slot barrel pos 0 0.035 -0.56
slot mag pos 0 -0.10 -0.02
sight pos 0 0.137 -0.30
```

`part` admite `box`, `cyl`, `wedge` y `sphere`. `cyl` se crea vertical y se tumba con `rot 90 0 0`; `top` ajusta el radio superior. `material` admite color, `rough`, `metal` y emisión `glow`. Si el material no existe, se muestra magenta y se emite un diagnóstico.

`slot` declara el punto de montaje. El alias `grip` se normaliza a `underbarrel`. `sight pos` alinea automáticamente el punto al centro del ADS; un sight del accesorio puede reemplazar el del arma.

## Armas incluidas

El proyecto contiene `ak12.gmdl` (279 comandos `part`), `m14_ebr.gmdl` (275), `mp5.gmdl`, `m870.gmdl`, `awp.gmdl`, `desert_eagle.gmdl`, `m4a1.gmdl`, `p90.gmdl`, `spas12.gmdl` y `vector.gmdl`. La colección `coleccion_pf.gmcl` también incluye M4A1 y AWP; el menú marca nombres visibles duplicados. El parser emite una advertencia cuando un arma supera 500 comandos `part`; el batching estático de mapas no procesa geometría de armas.

Para colecciones, consulta [`GMCL_FORMAT.md`](GMCL_FORMAT.md); para accesorios, [`GMAT_FORMAT.md`](GMAT_FORMAT.md).
