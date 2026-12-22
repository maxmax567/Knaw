# Formato `.gmat` — accesorios

Un `.gmat` es un accesorio de texto en `weapons/attachments/`. El menú actual ofrece slots `optic`, `underbarrel`, `barrel`, `mag`, `other` y `ammo`. En armas antiguas, `grip` es alias de `underbarrel`. El arma debe declarar un `slot` compatible.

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

Las piezas se construyen en coordenadas locales del slot. `sight pos` en una óptica alinea ese punto en el centro del ADS. El parser acepta las mismas órdenes de materiales, grupos y geometría que `.gmdl`.

## Requisitos y compatibilidad

```text
requires optic
conflicts other
hide tag iron_sight
```

`requires` declara otro slot requerido; `requires sight` exige una posición `sight`. `conflicts` rechaza accesorios incompatibles que estén seleccionados a la vez. `hide tag` oculta un grupo/pieza etiquetado en el arma. El menú muestra los slots disponibles y diagnósticos de compatibilidad; también marca nombres visibles repetidos entre mapas, armas y accesorios, sin distinguir mayúsculas.

## Stats para accesorios

Los modificadores procesados por el arma incluyen `damage_mult`, `rpm_mult`, `mag_add`, `reserve_add`, `reload_mult`, `spread_hip_mult`, `spread_ads_mult`, `recoil_mult`, `kick_mult`, `ads_fov_add`, `ads_speed_mult`, `velocity_mult`, `sound_pitch_mult`, `walk_mult`, `torso_mult`, `limb_mult` y `flash_scale`. `ammo_type` acepta `default`, `ap`, `hollow_point` o `tracer`; `tracer_color` usa tres componentes RGB.

El accesorio también puede declarar `effect laser ...` o `effect flashlight ...` para instalar el efecto en su slot. Los valores sin modificador no alteran el arma.

> Los modificadores adicionales de ADS/equip/bloom/penetración están en revisión: aunque la capa de arma contempla algunos campos, el parser no los acepta todos como stats de accesorio todavía. Consulta `ROADMAP.md` antes de depender de ellos.
