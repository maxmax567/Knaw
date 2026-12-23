# Perfil comparativo de rendimiento

## Resultado principal

La construcción de mapas ahora tiene dos optimizaciones CPU adicionales respaldadas por A/B, además de la reutilización de tokens documentada abajo: las firmas de batching usan hashes de vértices/UV y verifican igualdad exacta antes de fusionar, y `MapBuilder` reutiliza mallas de caja/cuñas idénticas dentro de cada mapa, con la clave incluyendo tipo, tamaño y opciones UV. Los materiales siguen siendo overrides por instancia; no se comparte ni altera su apariencia.

El benchmark integral de tres corridas, comparando la medición anterior a estos dos cambios con el código final, da estas medianas:

| Mapa | Antes (ms) | Después (ms) | Cambio |
|---|---:|---:|---:|
| `arena.map` | 80,247 | 73,120 | −8,88% |
| `ciudad.map` | 86,726 | 79,976 | −7,78% |
| `range.map` | 4,415 | 4,077 | −7,66% |
| `distrito_aurora.map` | 123,954 | 109,544 | −11,63% |
| `distrito_metro.map` | 960,161 | 581,571 | **−39,43%** |
| `astillero_07.map` | 1.323,790 | 783,881 | **−40,79%** |

El A/B build-only de siete muestras separó los cambios en los dos mapas más grandes. El hash con verificación exacta redujo `distrito_metro.map` de 1.001,486 ms a 671,283 y 674,340 ms en dos ejecuciones (−32,97% y −32,67%); `astillero_07.map` bajó de 1.323,793 ms a 916,196 y 909,250 ms (−30,79% y −31,31%). Al añadir la caché de mallas, dos repeticiones quedaron además por debajo del estado solo-hash: metro, 555,515 y 618,983 ms (−17,62% y −8,21%); astillero, 763,008 y 800,482 ms (−16,08% y −11,96%). En las seis mediciones se conservaron los mismos conteos de geometría y batching; en los dos mapas grandes, metro conserva 4.708 objetos/743 lotes y astillero 6.503/968.

La optimización anterior de reutilización de tokens se conserva. Su A/B histórico de tres corridas redujo las medianas 6,13% en `distrito_metro.map` y 9,84% en `astillero_07.map`; no mostró una mejora general en los mapas pequeños. Una repetición posterior de aquel estado tokenizado dio medianas de 933,421 ms y 1.300,475 ms, respectivamente. La medición aislada de dos pasadas de tokenización fue de aproximadamente 190 ms y 260 ms. Son resultados de una iteración previa, no la comparación que sustenta las dos optimizaciones nuevas.

| Mapa | Antes (ms) | Después (ms) | Cambio |
|---|---:|---:|---:|
| `arena.map` | 80,766 | 82,143 | +1,70% |
| `ciudad.map` | 88,900 | 92,099 | +3,60% |
| `range.map` | 5,505 | 5,411 | −1,71% |
| `distrito_aurora.map` | 131,691 | 131,370 | −0,24% |
| `distrito_metro.map` | 1.076,771 | 1.010,789 | **−6,13%** |
| `astillero_07.map` | 1.411,474 | 1.272,563 | **−9,84%** |

## Cómo reproducirlo

Con Godot 4.7.2, desde la raíz del repositorio y después de importar recursos:

```sh
godot --headless --path . --editor --quit
godot --headless --path . --script tests/profile_performance.gd
godot --headless --path . --script tests/profile_map_builder.gd
```

El benchmark integral compara seis construcciones y cuatro partidas. El benchmark build-only usa una construcción de calentamiento y siete muestras por mapa para A/B más cortos. Para recoger además contadores del renderer con el backend gráfico virtual:

```sh
xvfb-run -a godot --path . --rendering-method gl_compatibility --script tests/profile_performance.gd
```

El benchmark usa tres corridas, semilla fija `12639471`, una construcción de calentamiento por mapa, 120 frames de calentamiento y 300 frames físicos muestreados por corrida. Las partidas incluyen `arena` con 0, 8 y 14 bots, y `astillero_07` con 14 bots. Se espera a que el bake de navegación termine antes de tomar muestras. Los monitores `TIME_*` de Godot están en segundos y el script los convierte a milisegundos, según la [referencia de `Performance`](https://docs.godotengine.org/en/4.7/classes/class_performance.html).

## Carga y física después de las optimizaciones

El perfil integral final (tres corridas, semilla fija) midió p95 de física de 3,802 ms en arena con 0 bots, 3,548 ms con 8, 5,531 ms con 14 y 6,602 ms en astillero con 14. Las medianas de espera del bake fueron 71,644 ms, 62,910 ms, 63,684 ms y 204,505 ms, respectivamente; cada corrida terminó con navmesh `lista` y conteos de polígonos estables. No hubo muestras headless de tiempo de frame por encima de 16,67 ms; esto no incluye el coste de renderizado ni predice FPS en pantalla. Las dos optimizaciones nuevas se dirigieron a la construcción de mapas: estos valores de runtime se registran como control y no se presentan como una mejora A/B de física o IA.

El perfil gráfico se ejecutó en Xvfb con Mesa llvmpipe (renderizado por software), no en una GPU física. Las medianas observadas fueron 495 draw calls en arena sin bots, 828 con 8, 1.085 con 14 y 5.375 en astillero con 14. Los p95 de tiempo de frame fueron 145,833 ms, 166,808 ms, 152,335 ms y 544,565 ms. Estos tiempos reflejan el entorno virtual por software y no deben extrapolarse a un equipo con GPU; sirven para registrar los contadores y revelar que ese perfil no valida rendimiento gráfico en hardware real. La documentación de Godot indica que el tiempo de frame incluye el renderizado y que los contadores de primitivas/render dependen del trabajo del renderer ([guía del profiler](https://docs.godotengine.org/en/4.7/tutorials/scripting/debug/the_profiler.html)).

Por esa limitación no se aplicaron cambios de renderizado: para decidirlos hace falta una comparación A/B en hardware gráfico representativo. Las optimizaciones medidas aquí se limitan a CPU durante el parseo/build y no cambian el render.

## Técnicas revisadas para optimizar

La documentación oficial de Godot 4.7 ofrece estas diez líneas de trabajo. Son recomendaciones para investigar por cuello de botella; fuera de la reutilización de tokens, el hash seguro y la caché de mallas medidos arriba, esta lista no afirma mejoras de Knaw sin una comparación A/B.

| Técnica | Aplicación práctica en Knaw | Condición o límite |
|---|---|---|
| Perfilado de CPU/GPU | Usar Profiler para separar script, física y tiempo de frame, y Visual Profiler para el coste de render CPU/GPU. Registrar draw calls, primitivas, objetos y navegación; añadir monitores propios solo para conteos útiles (efectos, agentes, tamaño del pool). | El profiler añade coste; los monitores y renderers no siempre ofrecen métricas comparables. Repetir con la misma escena, resolución, renderer, cámara y hardware. [Profiler](https://docs.godotengine.org/en/4.7/tutorials/scripting/debug/the_profiler.html), [monitores Performance](https://docs.godotengine.org/en/4.7/classes/class_performance.html), [monitores personalizados](https://docs.godotengine.org/en/4.7/tutorials/scripting/debug/custom_performance_monitors.html). |
| Occlusion culling | Probar oclusores estáticos sencillos en interiores con paredes opacas; excluir jugadores, enemigos, objetos móviles, partículas y efectos del horneado. | No suele ayudar en espacios abiertos sin oclusión; los objetos móviles no deben ser oclusores horneados. Revisar falsos positivos y comparar CPU/GPU, primitivas y draw calls. [Guía de occlusion culling](https://docs.godotengine.org/en/4.7/tutorials/3d/occlusion_culling.html). |
| Mesh LOD y HLOD | Dejar que Godot genere Mesh LOD para modelos importados y probar HLOD con una representación lejana de grupos de edificios o props estáticos. | LOD reduce vértices; HLOD también puede reducir instancias, pero su AABB y rango determinan el culling. Revisar popping, sombras, reflejos y legibilidad. No aplicarlo a personajes, armas o gameplay sin necesidad. [Mesh LOD](https://docs.godotengine.org/en/4.7/tutorials/3d/mesh_lod.html), [Visibility Ranges](https://docs.godotengine.org/en/4.7/tutorials/3d/visibility_ranges.html). |
| MultiMesh e instanciación | Reservar MultiMesh para muchas copias idénticas y no interactivas; separar por celdas para conservar culling espacial. | Una instancia MultiMesh se dibuja o descarta como conjunto: no hay culling individual de sus copias. Definir un `custom_aabb` correcto. No sustituye el batching existente. [MultiMesh](https://docs.godotengine.org/en/4.7/classes/class_multimesh.html), [optimización 3D](https://docs.godotengine.org/en/4.7/tutorials/performance/optimizing_3d_performance.html). |
| Transparencia y overdraw | Localizar solapamientos con `DEBUG_DRAW_OVERDRAW`; probar Alpha Scissor en rejillas/siluetas binarias y separar pequeñas zonas transparentes de una superficie opaca. Reducir capas y tamaño en pantalla de humo/VFX. | El modo de depuración sustituye materiales, así que confirma con los materiales reales. Alpha Scissor pierde alpha intermedio; Depth Pre-Pass no resuelve todo el orden de capas transparentes. [Optimización GPU](https://docs.godotengine.org/en/4.7/tutorials/performance/gpu_optimization.html), [StandardMaterial3D](https://docs.godotengine.org/en/4.7/tutorials/3d/standard_material_3d.html). |
| Luces y sombras | Conservar sombras para la luz principal y fuentes cercanas que aporten lectura de juego; revisar sombras, distancia y tamaño del shadow atlas para luces decorativas o lejanas. | No existe un coste fijo por luz: probar en el renderer/GPU objetivo y revisar artefactos o popping. PCSS y sombras de alta resolución son especialmente costosos. [Luces y sombras](https://docs.godotengine.org/en/4.7/tutorials/3d/lights_and_shadows.html), [Light3D](https://docs.godotengine.org/en/4.7/classes/class_light3d.html). |
| Batching, fusión y materiales | Mantener los lotes estáticos actuales compactos y con visibilidad similar; reutilizar materiales cuando no cambie el aspecto. Verificar si Forward+ ya instancia automáticamente meshes idénticas antes de duplicar esa vía manualmente. | Fusionar reduce draw calls, pero una malla grande pierde culling independiente y puede aumentar trabajo oculto. Medir junto con overdraw, shaders, superficies y memoria. [Optimización 3D](https://docs.godotengine.org/en/4.7/tutorials/performance/optimizing_3d_performance.html). |
| Texturas y VRAM | Inventariar texturas 3D por familia y probar compresión VRAM, mipmaps y límites de tamaño de importación; mantener UI, iconos y pixel art con ajustes apropiados a su calidad. | Los mipmaps aumentan memoria alrededor de un 33%; Lossy reduce principalmente el archivo, no necesariamente la VRAM. Validar artefactos y medir memoria GPU en el dispositivo objetivo. [Importación de imágenes](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_images.html), [configuración de escenas 3D](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_3d_scenes/import_configuration.html). |
| Física y consultas | Usar formas simples en actores, reducir formas innecesarias, filtrar rayos con `collision_mask` y limitar los resultados de ShapeCast. Ejecutar consultas directas en `_physics_process()`. | Las simplificaciones pueden cambiar impactos, cobertura y navegación. Medir tiempo de física y consultas; una forma cóncava puede ser adecuada para arquitectura estática grande, no para cuerpos dinámicos. [Colisiones 3D](https://docs.godotengine.org/en/4.7/tutorials/physics/collision_shapes_3d.html), [ray casting](https://docs.godotengine.org/en/4.7/tutorials/physics/ray-casting.html). |
| Navegación e IA | No reasignar el objetivo ni reiniciar rutas de cada bot en cada frame; repartir recálculos y usar avoidance solo en agentes que lo necesiten. Revisar tamaño y complejidad del navmesh. | Mantener el movimiento esperado y la calidad de ruta. Medir `TIME_NAVIGATION_PROCESS` y contadores `NAVIGATION_3D_*`; no reducir avoidance o resolución de navmesh a ciegas. [Optimización de navegación](https://docs.godotengine.org/en/4.7/tutorials/navigation/navigation_optimizing_performance.html), [NavigationAgent3D](https://docs.godotengine.org/en/4.7/classes/class_navigationagent3d.html). |

### Regla de aceptación

Cambiar una variable por experimento, calentar la escena, repetir las corridas y conservar tanto métricas como revisión visual. Registrar percentiles y picos de tiempo de frame/CPU/física, no solo un promedio o una caída de draw calls. Los cambios de render y VRAM siguen pendientes de comparaciones con GPU representativa: Xvfb con llvmpipe no permite concluir cuál de esas técnicas acelera Knaw. Se conservan las optimizaciones existentes —reutilización de tokens, batching estático, pooling y caches de navegación— y las dos nuevas mejoras de construcción que superaron A/B.

## Diagnóstico de recursos al cerrar

La suite principal más reciente pasó 215/215 aserciones en dos ejecuciones Xvfb/GL Compatibility consecutivas. En modo `--headless` predeterminado pasó 207 aserciones una vez, pero una repetición falló exactamente tres aserciones de ruta de navegación; forzar `--rendering-method gl_compatibility` sin Xvfb reprodujo esos tres fallos. Por eso, la suite completa de navegación se considera reproducible con el comando Xvfb documentado, no con `--headless`. El test espera sincronización del mapa, dos iteraciones de NavigationServer y hasta 30 frames de consultas; no se cambió la lógica de navegación del juego. La causa exacta de la diferencia entre DisplayServer headless y Xvfb no queda demostrada por estas pruebas.

Cada ejecución aprobada con Xvfb/GL Compatibility emite ocho avisos de `Texture with GL ID ... leaked 349524 bytes` al cerrar (349.524 bytes cada uno). Los casos aislados relacionan los avisos con cuatro instancias de `ProceduralSkyMaterial` (dos texturas por instancia); el test del preview de armas no los reproduce. El tamaño y el renderer coinciden exactamente con el [issue upstream #126039](https://github.com/godotengine/godot/issues/126039), que atribuye dos texturas RGBA internas de 256×256 con mipmaps a una fuga de apagado en GLES3. Añadir esperas al cierre de los menús no cambió la cuenta. En tres recargas sucesivas del mapa bajo el renderer normal no hubo avisos ni crecimiento observado; por tanto, estos resultados apuntan a una fuga de cierre del backend Godot Compatibility, no a una acumulación de memoria de Knaw durante gameplay. Este entorno es Xvfb/Mesa llvmpipe; un contribuidor del issue no pudo reproducirlo en Godot 4.7.2 con AMD, por lo que no se generaliza a otras GPUs.

El smoke ENet inicial sí dejaba dos referencias ObjectDB en el host, `AudioStreamWAV` y `AudioStreamPlaybackWAV`. `tests/test_network_smoke.gd` ahora detiene y libera los players WAV temporales, vacía `Sounds.cache`, espera dos frames y deja 100 ms al mixer. Las tres parejas host/cliente —partida, protocolo y validación— se repitieron con código 0 y sin avisos ObjectDB; la corrección queda limitada al cleanup del test, no cambia la lógica ENet ni el sonido durante juego.

## Verificación y avisos

La verificación inicial después de la optimización pasó la suite principal (163 aserciones headless y 171 con Xvfb/GL Compatibility), pooling (15 aserciones), importación de Godot, arranque headless de 120 frames y smoke de juego LAN/IP entre dos procesos, incluido el rechazo de una versión de protocolo incompatible.

En la revalidación de galería, perfiles y red, Godot 4.7.2 importó el proyecto y arrancó 120 frames; la suite principal pasó 193 aserciones headless y 201 con Xvfb/GL Compatibility, ProfileStore pasó su suite y pooling volvió a pasar 15. Los smokes en dos procesos confirmaron partida autoritativa, validación de inputs/configuración y rechazo de una versión de protocolo incompatible. Las mediciones benchmark siguientes pertenecen a la revalidación de rendimiento anterior: ambas ejecuciones terminaron con `KNAW_PROFILE_DONE`; la mediana de construcción fue 1.151,502 ms para `distrito_metro.map` y 1.432,483 ms para `astillero_07.map`. Esa corrida mide el estado registrado entonces, no una comparación A/B nueva con el código previo. El p95 de física headless fue 2,298 / 8,216 / 7,604 / 8,421 ms en arena con 0, 8 y 14 bots y en astillero con 14 bots, respectivamente, sin frames headless sobre 16,67 ms. En Xvfb/llvmpipe, los p95 de frame fueron 149,338 / 156,730 / 171,098 / 566,390 ms y las 900 muestras por escenario superaron 16,67 ms; son resultados de renderizado por software y no representan una GPU física.

El benchmark termina con código 0. Una ejecución headless normal informó al cierre 9 instancias ObjectDB y 1 recurso aún en uso; la repetición con `--verbose` finalizó correctamente sin identificar referencias concretas. Los avisos de complejidad de `distrito_metro.map` (4.708 objetos) y `astillero_07.map` (6.503) son esperados porque superan el umbral configurado de 1.200 objetos. Estos avisos de cierre no alteraron el resultado de las corridas ni las verificaciones anteriores.
