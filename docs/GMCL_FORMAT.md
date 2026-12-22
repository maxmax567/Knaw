# Formato `.gmcl` — colección de armas

Un `.gmcl` almacena varias armas en un archivo dentro de `weapons/`. El menú muestra cada arma del pack como una opción independiente. Los materiales definidos antes del primer bloque `weapon` se comparten.

```text
collection "Pack PF"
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

Cada arma empieza con `weapon "Nombre"` y termina con `end` o con el siguiente `weapon`. Dentro del bloque se usa la sintaxis `.gmdl`: stats, modos/ciclos/recarga, sonidos, ataques especiales, efectos, poses, grupos, animaciones, slots, materiales y piezas. Una redefinición de material dentro del arma prevalece para ese bloque.

El selector interno identifica una entrada como `archivo.gmcl#Nombre`; sin selector, el loader usa la primera arma. El menú escanea colecciones al construirse; volver al menú las vuelve a descubrir. Cada arma de la colección participa en el registro global de nombres visibles junto con mapas, armas sueltas y accesorios; las colisiones se marcan sin distinguir mayúsculas.

Consulta [`GMDL_FORMAT.md`](GMDL_FORMAT.md) para la lista de comandos y [`GMAT_FORMAT.md`](GMAT_FORMAT.md) para accesorios.
