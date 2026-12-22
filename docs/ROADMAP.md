# Hoja de ruta — PF Movement Godot

## Objetivo y reglas

Mejorar el prototipo sin romper los mapas, armas ni accesorios existentes. Toda función nueva debe ser opcional: un archivo antiguo debe seguir cargando y conservar su comportamiento si no declara las nuevas opciones.

Los ejemplos de sintaxis de esta hoja son propuestas para extender los formatos, no comandos que el motor ya soporte.

## Base que ya existe

No volver a planificar como pendiente lo que ya está implementado:

- Movimiento arcade, bots por equipos, HUD básico, hitmarker, salud, munición y marcador.
- Armas `.gmdl`, colecciones `.gmcl`, accesorios `.gmat`, slots actuales y balística básica.
- Mapas `.map` con `include`, metadatos, ambiente, iluminación y `flicker`, escaleras, waypoints, zonas snow/water, triggers, partículas, sonidos, decals, clips y objetos rompibles.

El README y las guías de formatos deben distinguir claramente entre funciones disponibles, funciones parciales y esta hoja de ruta.

## Prioridad 0 — fiabilidad y flujo de trabajo

### Validador y recarga

- Añadir recarga en caliente de `weapons/` y `maps/` mediante vigilante de archivos o un atajo que no choque con los atajos del editor Godot. Si el arma equipada sigue existiendo, conservarla.
- Mostrar errores en consola y en el menú sin cerrar la partida: archivo y línea originales, stat desconocido o inválido, material/accesorio inexistente, slot incompatible, sight requerido ausente y nombres duplicados.
- Conservar el material magenta como pista visual, acompañándolo de un diagnóstico legible.
- Al expandir `include`, conservar el archivo y número de línea de origen para que el diagnóstico apunte al archivo correcto.

### Pruebas de compatibilidad

- Cargar todos los mapas, armas, colecciones y accesorios incluidos.
- Añadir pruebas de archivos antiguos para asegurar que los valores por defecto y las sintaxis existentes (`stat auto`, `sound ruta pitch`) siguen funcionando.
- Añadir archivos de prueba con errores y comprobar que el validador informa de ellos sin bloquear la partida.

## Prioridad 1 — manejo y combate

### Manejo del arma

Añadir stats opcionales por arma para diferenciar sensaciones sin cambiar el daño:

```text
stat ads_time 0.28        # segundos para entrar en ADS
stat equip_time 0.45      # tiempo de equipamiento
stat sprint_time 0.22     # demora al disparar después de correr
stat walk_mult 0.94       # velocidad al caminar
stat bloom 0.004          # dispersión que añade cada disparo seguido
stat bloom_max 0.03
stat bloom_recover 0.025  # recuperación por segundo
stat spread_move_mult 1.6
```

Mantener retroceso simple; el bloom aporta variación al spray sin exigir patrones de retroceso.

### Modos de fuego y ciclo

```text
modes auto semi burst
stat burst_count 3
stat burst_delay 0.18
cycle pump                 # bolt | pump | lever | none
stat cycle_time 0.9
stat chamber 1             # bala extra en recámara cuando corresponda
```

Compatibilidad: `stat auto 1` equivale a `modes auto semi`; `stat auto 0`, a `modes semi`.

### Recargas y sonidos

```text
stat reload 2.0
stat reload_empty 2.6
reload_type shells         # mag | shells
stat reload_shell 0.55     # insertar cartuchos uno a uno; interrumpible

sound shoot assets/sounds/shoot_rifle.wav pitch 1.0
sound reload assets/sounds/reload_mag.wav
sound empty assets/sounds/click.wav
sound cycle assets/sounds/bolt.wav
sound draw assets/sounds/draw.wav
sound ads assets/sounds/ads.wav
```

La forma antigua `sound ruta pitch x` seguirá definiendo el sonido de disparo. Añadir, más adelante, atenuación para bots y sonidos de impacto por superficie.

### Feedback de combate

- Diferenciar hitmarker de impacto, headshot y eliminación, con opciones de sonido.
- Añadir killfeed, indicador de dirección del daño y vista ampliada del marcador con Tab.
- Ofrecer números de daño opcionales y aviso de cargador bajo.
- Conservar el click al disparar con el cargador vacío.

## Prioridad 2 — modelos y accesorios

### Piezas animables

Extender los grupos actuales con etiquetas y animaciones por pieza, sin cambiar las armas viejas:

```text
group slide pos 0 0.05 0 tag slide
part box chrome pos 0 0 -0.05 size 0.046 0.06 0.27 parent slide
group mag pos 0 -0.12 0 tag mag
part box black pos 0 0 0 size 0.04 0.16 0.055 parent mag

anim shoot move slide offset 0 0 0.045 time 0.05 return 0.09
anim cycle move pump offset 0 0 0.07 time 0.18
anim reload hide mag from 0.25 to 0.7
```

`from`/`to` son fracciones de la animación. Añadir poses sprint/inspect y sway/bob configurables.

### Slots y efectos de accesorios

- Conservar `mag` y `grip`; `grip` será alias de `underbarrel`.
- Incorporar `underbarrel`, `other` y `ammo`, además de optic/barrel.
- En `.gmat`, admitir piezas ocultables por etiqueta, conflictos y requisitos de otros slots.
- Añadir laser y linterna; munición AP, hollow point y trazadora; modificadores para ADS, equipamiento, velocidad, bloom y penetración.
- Añadir stats opcionales como `penetration`, `torso_mult`, `limb_mult`, `ammo_type`, `flash_scale` y color de trazadora. Los valores textuales deben tener tipos documentados, no convertirse silenciosamente a cero.

### Granada y melee

Reutilizar piezas, materiales y animaciones para granadas y armas cuerpo a cuerpo. Definir daño, alcance/radio, velocidad, fusible y animación en archivos de contenido.

## Prioridad 3 — mapas y modos

### Pickups, objetivos y spawn

```text
pickup health pos x y z respawn 15
pickup ammo pos x y z respawn 20
objective hill pos x y z radius 6
objective dom pos x y z radius 5 team neutral
```

Extender el formato de trigger existente con una acción de eliminación para volúmenes de vacío/lava, evitando crear una sintaxis paralela para escaleras o agua, que ya existen. Añadir puertas interactivas, puntos de aparición más seguros y protección breve al reaparecer.

### Luces y superficies

- Añadir luces spot y parámetros de dirección/ángulo; hacer que `glow` emita iluminación local real.
- Incorporar `surface` en materiales para impactos, pasos y resistencia a penetración:

```text
color crate 0.5 0.35 0.2 rough 0.9 surface wood
```

- Ampliar los objetos rompibles con materiales y respuesta física apropiada.

### Contenido reutilizable y bots

- Añadir `repeat` y `prefab` con transformaciones sencillas; `include` de materiales ya existe.
- Avanzar desde waypoints hacia navegación por objetivos, con enlaces de salto manuales donde hagan falta.
- Crear un campo de tiro con distancias conocidas para probar el daño y el falloff.

## Prioridad 4 — interfaz, acabado y rendimiento

### Interfaz inspirada en shooters tácticos

- Mejorar jerarquía visual y legibilidad del menú, selector de mapa y arma, tarjetas de accesorios, HUD, marcador y killfeed.
- Añadir barras comparativas de estadísticas y una gráfica de caída de daño.
- Usar una identidad visual coherente y propia; la referencia a Phantom Forces es de estilo, no una instrucción para copiar sus recursos.

### Render y rendimiento

- Añadir sombras de sol, bloom moderado, exposición por mapa y efectos de partículas por superficie.
- Reutilizar instancias mediante pools para partículas, trazadoras, casquillos y decals.
- Fusionar geometría estática por material e instanciar piezas repetidas.
- Dar avisos configurables cuando un arma o mapa supere límites de complejidad.

### Perfil y progresión

- Guardar loadouts en perfil: primaria, secundaria, melee, granada y accesorios; permitir varias clases.
- Incorporar packs con metadatos y aviso ante nombres en conflicto, desbloqueos, skins y modos como Gun Game.

Dejar multijugador LAN, ragdoll y texturas PBR para una fase posterior: requieren más trabajo que las mejoras de manejo, contenido y UI.
