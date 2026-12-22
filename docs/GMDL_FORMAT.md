# Formato .gmdl

Un arma es un archivo de texto en `weapons/`. El menu lista todos los
`.gmdl` que encuentre y muestra el nombre de la linea `weapon "Nombre"`.
El modelo es low poly sin texturas: cajas y cilindros de colores planos,
como las armas de Phantom Forces en Roblox.

Reglas: una orden por linea, `#` comentario, textos entre comillas.
Ejes del modelo: `-z` es hacia donde apunta el canon, `y` arriba,
`x` a la derecha. Las medidas van en metros y `pos` es el centro
de cada pieza. `rot` va en grados.

## Nombre y stats

```
weapon "AK-12"
stat damage 34
stat headshot_mult 1.6
stat rpm 750
stat mag 30
stat reserve 120
stat reload 2.1
stat auto 1
stat pellets 1
stat spread_hip 0.026
stat spread_ads 0.004
stat recoil 0.0105
stat kick 0.028
stat ads_fov 54
stat ads_speed 1.0
muzzle pos 0 0.035 -0.56
pose hip pos 0.27 -0.245 -0.62 rot 0 0 0
pose ads pos 0 -0.137 -0.62 rot 0 0 0
```

- `damage`: dano por bala (o por perdigon). Cae con la distancia.
- `headshot_mult`: multiplicador si el tiro da por encima de 1.42 m.
- `rpm`: cadencia. `mag` cargador, `reserve` reserva, `reload` segundos.
- `auto 1` automatica (con V cambias a semi); `auto 0` solo semi.
- `pellets`: perdigones por tiro (escopetas).
- `spread_hip` / `spread_ads`: dispersion sin apuntar / apuntando.
- `recoil`: cuanto sube la mira por tiro. `kick`: cuanto retrocede
  el modelo hacia la camara.
- `ads_fov`: FOV al apuntar. `ads_speed`: multiplicador de velocidad
  apuntando (1.0 normal, mas = mas agil).
- `muzzle`: punta del canon, de donde salen trazadoras y fogonazo.
- `pose hip` / `pose ads`: posicion y rotacion del modelo sin apuntar
  y apuntando. Para que las miras cuadren al apuntar, la punta de la
  mira delantera tiene que quedar a la altura del centro de pantalla:
  con `ads pos y = -0.137`, la mira va a `y = 0.137` en el modelo.

Cualquier stat que no pongas usa un valor por defecto razonable.

## Materiales y piezas

```
material gunmetal color 0.13 0.14 0.16 rough 0.55 metal 0.55
material wood color 0.38 0.24 0.13 rough 0.85
part box gunmetal pos 0 0.015 0.05 size 0.055 0.09 0.32
part box polymer pos 0 -0.085 0.145 size 0.045 0.135 0.062 rot -20 0 0
part cyl steel pos 0 0.035 -0.39 radius 0.016 height 0.17 rot 90 0 0 sides 8
part cyl gunmetal pos 0 0.095 -0.28 radius 0.028 height 0.018 rot 90 0 0 sides 10 top 0.02
```

- `material nombre color r g b` con `rough`, `metal` y `glow` opcionales.
- `part box material pos ... size ... rot ...`
- `part cyl material pos ... radius ... height ... rot ... sides n`:
  el cilindro va en vertical; `rot 90 0 0` lo tumba hacia `-z` (canones).
  `top` es el radio de arriba si quieres un cono truncado.
- Los brazos son piezas mas: un guante y una manga por brazo, como en
  `ak12.gmdl`.
- Material no definido = magenta, para ver el fallo.

## Armas incluidas

- `ak12.gmdl`: rifle automatico equilibrado.
- `mp5.gmdl`: subfusil rapido, poco retroceso, agil apuntando.
- `m870.gmdl`: escopeta de 8 perdigones, semi, recarga lenta.

Para hacer una nueva: copia una, cambia stats y piezas, y aparecera
en el menu al arrancar.

## Slots y accesorios

En el arma defines ranuras y en `weapons/attachments/*.gmat` accesorios que encajan (ver docs/GMAT_FORMAT.md):

```text
# En el arma
slot optic pos 0 0.085 -0.06
slot grip pos 0 -0.025 -0.34
slot barrel pos 0 0.035 -0.56
slot mag pos 0 -0.10 -0.02

# En weapons/attachments/acog.gmat
attachment "ACOG x4" optic
stat ads_fov_add -14
stat ads_speed_mult 0.88
stat spread_ads_mult 0.65
sight pos 0 0.045 0
part cyl body pos 0 0.045 -0.01 radius 0.026 height 0.13 rot 90 0 0
```

Modificadores de accesorio: `damage_mult`, `rpm_mult`, `mag_add`, `reserve_add`, `reload_mult`, `spread_hip_mult`, `spread_ads_mult`, `recoil_mult`, `kick_mult`, `ads_fov_add`, `ads_speed_mult`, `velocity_mult`, `sound_pitch_mult`. Se eligen en el menu.

## Balistica, sonido, sight, eject, grupos y geometria

```text
sound assets/sounds/shoot_rifle.wav pitch 1.0
stat damage_min 13
stat falloff_start 28
stat falloff_end 95
stat bullet_velocity 720
stat bullet_gravity 2.2
sight pos 0 0.137 -0.30
eject pos 0.045 0.055 0.03 rot 0 0 -55
group scope pos 0 0.1 -0.1 rot 0 0 0
part cyl body pos 0 0 0 radius 0.026 height 0.13 rot 90 0 0 parent scope
part wedge polymer pos 0 -0.04 0.2 size 0.05 0.08 0.12
part sphere steel pos 0.04 0.03 0.05 radius 0.014
anim reload dip 0.095 tilt 0.62
anim draw dip 0.22 time 0.4
anim shoot roll 0.02
```

- `damage_min` + `falloff_start/end`: caida de dano por distancia. Sin `damage_min` vale el 35% del dano.
- `bullet_velocity 0` es hitscan; con velocidad la bala viaja, cae con `bullet_gravity` y se ve la trazadora moverse.
- `sight pos` alinea el ADS automaticamente: ya no hay numero magico, el motor pone ese punto en el centro. Si el accesorio optico trae su propio `sight`, manda el del accesorio.
- `eject pos rot`: de donde salen los casquillos y hacia donde.
- `group nombre pos rot parent otro` + `part ... parent nombre`: jerarquia de piezas.
- `part wedge` (cuna, arista alta atras) y `part sphere radius`.
- `anim reload/draw/shoot`: animaciones procedurales de recarga, desenfundado y giro al disparar.

## Varias armas en un archivo: .gmcl

Ver `docs/GMCL_FORMAT.md`. Resumen: materiales compartidos arriba y
cada arma entre `weapon "Nombre"` y `end`, con esta misma sintaxis.
