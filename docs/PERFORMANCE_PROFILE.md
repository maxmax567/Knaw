# Perfil comparativo de rendimiento

## Resultado principal

El perfil respalda una optimización acotada en `MapBuilder`: tokenizar una sola vez cada línea ya expandida y reutilizar esos tokens durante la segunda pasada. En la comparación de tres corridas, el tiempo mediano de construcción bajó un 6,13% en `distrito_metro.map` y un 9,84% en `astillero_07.map`. Los otros cuatro mapas no muestran una mejora consistente, así que no se afirma una aceleración general para todos los tamaños.

| Mapa | Antes (ms) | Después (ms) | Cambio |
|---|---:|---:|---:|
| `arena.map` | 80,766 | 82,143 | +1,70% |
| `ciudad.map` | 88,900 | 92,099 | +3,60% |
| `range.map` | 5,505 | 5,411 | −1,71% |
| `distrito_aurora.map` | 131,691 | 131,370 | −0,24% |
| `distrito_metro.map` | 1.076,771 | 1.010,789 | **−6,13%** |
| `astillero_07.map` | 1.411,474 | 1.272,563 | **−9,84%** |

Una repetición posterior con el código optimizado dio medianas de 933,421 ms para metro y 1.300,475 ms para astillero. Ambas quedaron por debajo de su línea base, aunque la variación entre ejecuciones muestra que los porcentajes son orientativos, no una promesa de tiempo exacto. La medición aislada de dos pasadas de tokenización en esos mapas fue de aproximadamente 190 ms y 260 ms, respectivamente.

## Cómo reproducirlo

Con Godot 4.7.2, desde la raíz del repositorio y después de importar recursos:

```sh
godot --headless --path . --editor --quit
godot --headless --path . --script tests/profile_performance.gd
```

La segunda ejecución compara las seis construcciones y mide cuatro partidas. Para recoger además contadores del renderer con el backend gráfico virtual:

```sh
xvfb-run -a godot --path . --rendering-method gl_compatibility --script tests/profile_performance.gd
```

El benchmark usa tres corridas, semilla fija `12639471`, una construcción de calentamiento por mapa, 120 frames de calentamiento y 300 frames físicos muestreados por corrida. Las partidas incluyen `arena` con 0, 8 y 14 bots, y `astillero_07` con 14 bots. Se espera a que el bake de navegación termine antes de tomar muestras. Los monitores `TIME_*` de Godot están en segundos y el script los convierte a milisegundos, según la [referencia de `Performance`](https://docs.godotengine.org/en/4.7/classes/class_performance.html).

## Carga y física después del cambio

En la repetición headless final, el p95 del tiempo de física fue de 2,014 ms en arena con 0 bots, 5,148 ms con 8, 7,130 ms con 14 y 6,169 ms en astillero con 14. Las medianas de espera del bake de navegación fueron 62,833 ms, 64,226 ms, 72,092 ms y 223,835 ms, respectivamente. No hubo muestras headless de tiempo de frame por encima de 16,67 ms; al estar en modo headless, este dato no incluye el coste de renderizado ni predice FPS en pantalla.

El perfil gráfico se ejecutó en Xvfb con Mesa llvmpipe (renderizado por software), no en una GPU física. Las medianas observadas fueron 495 draw calls en arena sin bots, 828 con 8, 1.085 con 14 y 5.375 en astillero con 14. Los p95 de tiempo de frame fueron 145,833 ms, 166,808 ms, 152,335 ms y 544,565 ms. Estos tiempos reflejan el entorno virtual por software y no deben extrapolarse a un equipo con GPU; sirven para registrar los contadores y revelar que ese perfil no valida rendimiento gráfico en hardware real. La documentación de Godot indica que el tiempo de frame incluye el renderizado y que los contadores de primitivas/render dependen del trabajo del renderer ([guía del profiler](https://docs.godotengine.org/en/4.7/tutorials/scripting/debug/the_profiler.html)).

Por esa limitación no se aplicaron más cambios de renderizado a partir de esta corrida: para decidirlos hace falta una comparación A/B en hardware gráfico representativo. El cambio implementado se limita al coste de parseo que sí mostró una reducción repetible en los dos mapas de mayor carga.

## Verificación y avisos

La verificación inicial después de la optimización pasó la suite principal (163 aserciones headless y 171 con Xvfb/GL Compatibility), pooling (15 aserciones), importación de Godot, arranque headless de 120 frames y smoke de juego LAN/IP entre dos procesos, incluido el rechazo de una versión de protocolo incompatible.

En la revalidación del lote completo, Godot 4.7.2 importó el proyecto y arrancó 120 frames; la suite principal pasó 186 aserciones headless y 194 con Xvfb/GL Compatibility, y pooling volvió a pasar 15. Los smokes en dos procesos confirmaron la partida autoritativa (input, daño, snapshots, reaparición y desconexión) y el rechazo de una versión de protocolo incompatible. El benchmark headless y el de Xvfb terminaron con `KNAW_PROFILE_DONE`; en esta ejecución la mediana de construcción fue 1.151,502 ms para `distrito_metro.map` y 1.432,483 ms para `astillero_07.map`. Esta corrida mide el estado actual, no una comparación A/B nueva con el código previo. El p95 de física headless fue 2,298 / 8,216 / 7,604 / 8,421 ms en arena con 0, 8 y 14 bots y en astillero con 14 bots, respectivamente, sin frames headless sobre 16,67 ms. En Xvfb/llvmpipe, los p95 de frame fueron 149,338 / 156,730 / 171,098 / 566,390 ms y las 900 muestras por escenario superaron 16,67 ms; son resultados de renderizado por software y no representan una GPU física.

El benchmark termina con código 0. Una ejecución headless normal informó al cierre 9 instancias ObjectDB y 1 recurso aún en uso; la repetición con `--verbose` finalizó correctamente sin identificar referencias concretas. Los avisos de complejidad de `distrito_metro.map` (4.708 objetos) y `astillero_07.map` (6.503) son esperados porque superan el umbral configurado de 1.200 objetos. Estos avisos de cierre no alteraron el resultado de las corridas ni las verificaciones anteriores.
