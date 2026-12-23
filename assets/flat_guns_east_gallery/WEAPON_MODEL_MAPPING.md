# Mapeo visual: armas GMDL ↔ Flat Guns East

Esta tabla relaciona las armas `weapons/*.gmdl` con el GLB más cercano del pack **Flat Guns East**. `scripts/weapon_preview.gd` la lee para mostrar en el selector la estación correspondiente de `weapons_gallery.tscn`. Son proxies por familia/silueta, no réplicas exactas ni modelos de juego: el preview no sustituye ni convierte los `.gmdl`, que siguen siendo la fuente de estadísticas y comportamiento.

| Arma del juego | Modelo GLB | Correspondencia |
|---|---|---|
| `ak12.gmdl` — AK-12 | `Rifle_Assault_East.glb` | Fusil de asalto; aproximación de familia. |
| `awp.gmdl` — AWP | `Sniper_Rifle_East.glb` | Rifle de francotirador genérico; no reproduce el AWP exacto. |
| `desert_eagle.gmdl` — Desert Eagle | `Pistol_Full_East.glb` | Pistola de tamaño completo; aproximación de silueta. |
| `m14_ebr.gmdl` — M14 EBR | `Rifle_Battle_East.glb` | Rifle de batalla; no reproduce el chasis EBR exacto. |
| `m4a1.gmdl` — M4A1 | `Rifle_Assault_East.glb` | Fusil de asalto genérico. Se reutiliza el mismo proxy que para el AK-12 porque el pack solo trae un modelo de asalto. |
| `m870.gmdl` — M870 | `Shotgun_Pump_East.glb` | Escopeta de corredera; coincidencia de tipo. |
| `mp5.gmdl` — MP5 | `SMG_Full_East.glb` | Subfusil de tamaño completo; aproximación de familia. |
| `p90.gmdl` — P90 | `SMG_Compact_East.glb` | Subfusil/PDW compacto; aproximación de familia. |
| `spas12.gmdl` — SPAS-12 | `Shotgun_Auto_East.glb` | Escopeta semiautomática/automática genérica; no reproduce el diseño SPAS-12 exacto. |
| `vector.gmdl` — Vector .45 | `SMG_Compact_East.glb` | Subfusil compacto; se reutiliza el proxy porque el pack solo trae dos modelos SMG para tres armas del juego. |

## Variantes adicionales del pack

- `Pistol_Compact_East.glb`: no hay un GMDL de pistola compacta al que asignarlo directamente; se muestra como modelo extra.
- `Sniper_Material_East.glb`: variante adicional de francotirador. En la galería se etiqueta como alternativa visual del AWP; el modelo recomendado para `awp.gmdl` es `Sniper_Rifle_East.glb`.

El pack tiene dos pistolas y dos subfusiles; Knaw tiene una pistola y tres subfusiles. Por eso el mapeo más fiel requiere dos reutilizaciones y deja una pistola como extra. Los nombres descriptivos de la tabla reflejan el tipo de asset publicado, no una identificación de modelos de armas reales específicos.
