# TARVOKA: coordinación de desarrollo

Este registro coordina el trabajo paralelo; no sustituye el diseño aprobado ni los PR como evidencia. Último corte inicial: **2026-12-03 02:57 UTC**. Base del corte: [main 137ae58522e2](https://github.com/edwinrodri12/Tarvoka/commit/137ae58522e2b6cc7cc2d6fafecc6c516cefdfd5). Las reservas son una foto, no una asignación nueva a quien abrió esos PR.

## Prioridades y reservas iniciales

| Prioridad | Frente / alcance en conflicto | Estado y responsable operativo | Evidencia / próximo paso |
| --- | --- | --- | --- |
| P0 | Partida: resultado final, navegación y foco; `scripts/ui/Main.gd` | Reservado por el frente de batalla | [#1071](https://github.com/edwinrodri12/Tarvoka/pull/1071) tiene CI favorable en el corte. No mezclar cambios de navegación ni repetir la integración de [#1067](https://github.com/edwinrodri12/Tarvoka/pull/1067). |
| P0 | Visor público, catálogo compartido e infantería; `scripts/ui/BastionStudioAdapter.gd`, `UnitModels3D.gd`, publicación de Pages | Reservado por el frente del visor e infantería | [#1070](https://github.com/edwinrodri12/Tarvoka/pull/1070), [#1069](https://github.com/edwinrodri12/Tarvoka/pull/1069), [#1059](https://github.com/edwinrodri12/Tarvoka/pull/1059), [#1051](https://github.com/edwinrodri12/Tarvoka/pull/1051), [#1048](https://github.com/edwinrodri12/Tarvoka/pull/1048). Cerrar una unidad requiere verla en el visor general publicado, no solo en su render o en una URL auxiliar. |
| P1 | A07/A08 y M07; catálogo y adaptador compartidos | Reservado por los frentes de unidades aéreas y navales | [#1049](https://github.com/edwinrodri12/Tarvoka/pull/1049), [#1050](https://github.com/edwinrodri12/Tarvoka/pull/1050), [#1053](https://github.com/edwinrodri12/Tarvoka/pull/1053), [#1044](https://github.com/edwinrodri12/Tarvoka/pull/1044). Revisar dependencias y el diff exacto antes de integrar. |
| P1 | Campamentos, HUD estructural e IA | Integración técnica completada; perfiles comerciales pendientes | [#1073](https://github.com/edwinrodri12/Tarvoka/pull/1073) 41/41, [#1081](https://github.com/edwinrodri12/Tarvoka/pull/1081) 20/20, integrados en `main` `ffed56f5`. No repetir PR apilados; liberado el alcance de integración. Próximo: validar main y definir balance autorizado antes de activar perfiles. |
| P1 | C06, logística, guardado y checkpoints asociados | Reservado por el frente de campaña | [#1005](https://github.com/edwinrodri12/Tarvoka/pull/1005), [#1007](https://github.com/edwinrodri12/Tarvoka/pull/1007). Verificar guardado y reanudación antes de proponer cambios relacionados. |
| P1 | Validación de la próxima entrega agrupada | Faro: línea base técnica; no se reserva código de juego | Godot 4.3 oficial instalado con SHA-512 verificado; importación headless de main completada. Falta validar el paquete agrupado en Android físico. |
| P2 | Primer cambio aislado de Faro | Sin comenzar; sin reserva sobre componentes ajenos | Tomar la primera corrección pequeña que tenga reproducción verificable y no toque archivos reservados; si no hay una libre, ampliar pruebas sin inventar un defecto. |

## Procedimiento de reserva y cierre

1. Antes de editar, actualizar `main` y mirar PR abiertos y recientes, ramas sin PR, archivos modificados y dependencias. Usar las entradas de este registro como pista, nunca como sustituto de la consulta en vivo. Un PR antiguo puede seguir siendo relevante; que siga abierto no demuestra que alguien continúe trabajando en él.
2. Anotar el frente, alcance por archivos o subsistema, responsable, bloqueo y siguiente prueba. Publicar la reserva temprana en la descripción de un PR borrador desde una rama independiente (prefijo `faro/` para Faro). Si otro frente toca alguno de esos archivos o su dependencia, ceder el alcance compartido y escoger otra prioridad. El registro ayuda a detectar colisiones: GitHub no bloquea automáticamente a otros colaboradores.
3. Antes de integrar, volver a comparar el diff y la base con GitHub; comprobar el SHA exacto y las pruebas aplicables. Faro solo integra cambios aislados, reversibles y de bajo riesgo con evidencia suficiente. Los cambios importantes, destructivos o de dirección artística se elevan a Edwin. No fusionar por estar verde si incluye dependencias apiladas o trabajo ajeno.
4. Distinguir **local probado**, **CI aprobado**, **integrado**, **publicado** y **verificado en dispositivo**. Un render, un CI verde o un APK compilado no equivalen a validación en el visor público o en un Android real. No generar APK por cada PR: usar entrega agrupada cuando corresponda.
5. Mantener este registro breve. Al cerrar una tarea, apuntar SHA o PR, pruebas, duración aproximada de trabajo y límite encontrado si lo hubo. Faro continúa con la siguiente prioridad viable, sin Codex ni ChatGPT Work y sin modificar la automatización existente. Si un límite o una dependencia impiden avanzar, registrar el bloqueo sin presentarlo como cierre. Evitar volcar conversaciones privadas en el repositorio.

## Bitácora

| UTC | Hecho | Evidencia / duración / límite |
| --- | --- | --- |
| 2026-12-03 02:57 | Revisión inicial de `main`, PR abiertos, solapamientos y entorno 4.3 | Base `137ae58522e2`; ~2 min transcurridos desde el inicio de coordinación. Muestreo REST de 400 PR abiertos, 27 actualizados desde el 2 de diciembre UTC, y 1137 ramas remotas. Por superar el muestreo, revalidar el alcance exacto antes de cada cambio. Sin límite diario observado. |
| 2026-12-03 | Campamentos V1.9.3 y privacidad hotseat integrados; verificación de árboles y cierre de tres PR redundantes | #1073 `9ba3e3d8`, #1081 `ffed56f5`; 61/61 workflows de ambos candidatos, más 19/19 hotseat y 4/4 restauración ya incorporados. Android físico y CI de main pendientes en este corte; no se activa balance no autorizado. |
