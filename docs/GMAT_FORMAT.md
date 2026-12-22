# Formato .gmat (accesorios)

Un `.gmat` es un accesorio: optica, agarre, canon o cargador.
Va en `weapons/attachments/` y se elige en el menu. Encaja en el
`slot` del mismo nombre que declare el arma.

```text
attachment "ACOG x4" optic
stat ads_fov_add -14
stat ads_speed_mult 0.88
stat spread_ads_mult 0.65
sight pos 0 0.045 0
material body color 0.10 0.10 0.11 rough 0.55 metal 0.4
material lens color 0.15 0.45 0.85 glow 0.7
part cyl body pos 0 0.045 -0.01 radius 0.026 height 0.13 rot 90 0 0 sides 12
```

- Primera linea: `attachment "Nombre" slot`, con slot `optic`,
  `grip`, `barrel` o `mag` (o el que declare el arma).
- El modelo se construye en el origen del slot: las `part` usan
  coordenadas locales respecto a la ranura.
- `sight pos` en una optica manda sobre el del arma: el ADS se
  centra en ese punto.
- Modificadores con `stat`: `damage_mult`, `rpm_mult`, `mag_add`,
  `reserve_add`, `reload_mult`, `spread_hip_mult`,
  `spread_ads_mult`, `recoil_mult`, `kick_mult`, `ads_fov_add`,
  `ads_speed_mult`, `velocity_mult`, `sound_pitch_mult`.
- Vale todo lo demas del `.gmdl`: `material`, `group`, `part`
  con `box`, `cyl`, `wedge` y `sphere`.
- Los accesorios viejos en `.gmdl` dentro de `attachments/` se
  siguen leyendo, pero el formato de accesorios es `.gmat`.
