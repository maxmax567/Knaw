# Formato .gmcl (coleccion de armas)

Un `.gmcl` guarda varias armas en un solo archivo, con la misma
sintaxis que el `.gmdl` dentro de cada bloque. Va en `weapons/` y en
el menu cada arma del pack sale como entrada propia.

```text
collection "Pack PF"

# Materiales compartidos: todo lo que va antes de la primera arma
# vale para todas. Un material redefinido dentro de un arma gana.
material gunmetal color 0.12 0.13 0.15 rough 0.55 metal 0.55
material polymer color 0.08 0.08 0.09 rough 0.9

weapon "M4A1"
stat damage 30
stat rpm 800
muzzle pos 0 0.035 -0.54
sight pos 0 0.13 -0.28
pose hip pos 0.27 -0.24 -0.60 rot 0 0 0
slot optic pos 0 0.082 -0.04
part box gunmetal pos 0 0.02 0.03 size 0.055 0.085 0.32
end

weapon "AWP"
stat damage 112
stat bullet_velocity 850
part cyl steel pos 0 0.04 -0.52 radius 0.016 height 0.55 rot 90 0 0
end
```

Reglas:

- Cada arma empieza con `weapon "Nombre"` y termina con `end`
  (o al empezar la siguiente).
- Dentro del bloque vale todo lo del `.gmdl`: `stat`, `sound`,
  `muzzle`, `sight`, `eject`, `pose`, `slot`, `anim`, `group`,
  `part`, `material` propio.
- Los `material` de antes de la primera arma son compartidos.
- Los nombres deben ser unicos dentro del pack: el menu y el motor
  identifican cada arma como `archivo.gmcl#Nombre`.
- Sin selector, un `.gmcl` carga su primera arma.
