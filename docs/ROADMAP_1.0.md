# Knaw — hoja de ruta breve hasta 1.0

## Objetivo

Publicar una versión 1.0 estable del FPS, con el juego local pulido y multiplayer LAN/IP probado entre equipos físicos. El detalle histórico y técnico sigue en [ROADMAP.md](ROADMAP.md).

## Hitos

1. **Base de juego — completado.** Movimiento, combate, bots, mapas, objetivos, perfiles, interfaz y LAN/IP autoritativo de hasta cuatro jugadores están implementados. Las suites actuales pasan; la red se ha probado entre procesos en localhost.
2. **Cierre de respawn — pendiente.** Sustituir la selección aleatoria del respawn humano automático y de la tecla T por selección segura; verificar que conserva el comportamiento local y de red.
3. **Prueba LAN real — pendiente.** Jugar una partida entre al menos dos equipos en la misma LAN y validar conexión, partida, puntuación, muerte/respawn y salida/desconexión. Corregir cualquier fallo reproducible. La prueba de localhost ya está cubierta.
4. **Validación de rendimiento y candidato 1.0 — pendiente.** Medir en hardware gráfico representativo; optimizar solo si el perfil demuestra una mejora necesaria. Hacer una importación limpia, ejecutar las suites headless/gráfica y ENet, confirmar el arranque y actualizar la documentación de versión y límites conocidos.

## Criterios de salida

- Los hitos pendientes están completados y sus pruebas pasan en Godot.
- La partida LAN física se ha completado sin fallos bloqueantes.
- No quedan errores conocidos que impidan jugar; las limitaciones y avisos reproducibles están descritos.
- README, esta hoja breve y la hoja detallada reflejan el mismo estado.

## Fuera del alcance de 1.0

Multiplayer por Internet, matchmaking, relay/NAT traversal, autenticación, servidores dedicados, chat de voz, ragdoll y materiales PBR.
