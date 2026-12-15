# IA y equilibrio competitivo — laboratorio de iniciativa, 15-12-2026

Base auditada: `9e48d969a1fb2a6cad1dc5582354b7ca14fb4e3d` en integration/qa-playable-43-b24c4c4. Rama experimental independiente. No cambia reglas productivas, partidas guardadas, interfaz ni los valores de economía aprobados.

## Evidencia anterior (Codex, no repetida aquí)
- Economía: 23/24 victorias del iniciador (incluye entrenamiento asimétrico).
- Aislamiento con ejércitos iguales: legacy 11/12; round_scoring 10/12; opening_only 10/12; elimination 10/12. Total 41/48 (85,4%). No agrupar como estimación poblacional: son intervenciones y mapas repetidos.
- Eliminar relés no elimina la ventaja; no atribuir causalidad exclusiva a puntuación. La economía oficial ya concede ingreso al respondedor en su primer turno, no al iniciador al crear la partida. No modificar esta cadencia sin ensayos específicos.
- BasicAI usa observaciones con niebla, contraataque público, supervivencia, abastecimiento y producción legal. Existe relay_urgency opcional. PR históricos #777, #771, #788, #784, #783, #764, #760 y #758: revisar antes de adoptar políticas.

## Nuevo laboratorio
15 candidatos: baseline, round_scoring, opening_3, opening_3_round, opening_3_reply_100, opening_3_reply_200, elimination, reply_100, reply_200, opening_1, opening_2, combined (límite 2 + ronda + 100), urgency_both, urgency_first, urgency_second. El crédito solo se modifica en el estado inicial del ensayo, en favor del respondedor; moderno usa 250/500 por ingreso urbano de 250 en vez de 100. El moderno ya puntúa por ronda: round_scoring es control negativo. Las variantes de política usan las opciones existentes; no son niveles de dificultad aprobados.

Cada escenario × niebla × iniciador produce cuatro partidas legales, con replay de acciones, hashes de estado, control de presupuesto y codificación de guardado. El límite es 60 fases; cinco fases vacías detienen el ensayo. Una partida no terminada no equivale a empate. Telemetría: acciones, compras, capturas, créditos, HP, unidades vivas, relés, puntuación, p95 por partida; moderno incluye roles producidos y dominios. Medición de CPU no acredita Android.

Cohortes: fixed (3 clásicos, 4 modernos), calibration (104,201,306,403), holdout (1104,2201,3306,4403), una semilla por plantilla. 12/16 partidas por candidato en fixed, 16/16 en cada cohorte sembrada. Matriz completa = 1380 partidas (44+48 por candidato). No asumir que semillas son independientes ni representativas de jugadores humanos.

## Punto de reanudación para Codex
Desde worktree limpio de la rama experimental, con Godot 4.3 y recursos importados si el motor lo requiere:

```bash
python3 tools/run_initiative_experiments.py run --godot godot --ruleset classic --cohort fixed --jobs 2 --out /tmp/initiative-classic-fixed
python3 tools/run_initiative_experiments.py run --godot godot --ruleset modern --cohort fixed --jobs 2 --out /tmp/initiative-modern-fixed
python3 tools/run_initiative_experiments.py run --godot godot --ruleset classic modern --cohort calibration --jobs 2 --out /tmp/initiative-calibration
# Solo tras elegir candidatos sin consultar la reserva:
python3 tools/run_initiative_experiments.py run --godot godot --ruleset classic modern --cohort holdout --candidate baseline opening_3 combined opening_3_reply_100 --jobs 2 --out /tmp/initiative-holdout
python3 tools/run_initiative_experiments.py analyze /tmp/initiative-classic-fixed /tmp/initiative-modern-fixed /tmp/initiative-calibration /tmp/initiative-holdout --output /tmp/initiative-summary.json
```

Los dos candidatos adicionales del comando de reserva son ejemplos, no ganadores. El runner exige SHA limpio, perfil aislado, recibo PASS exacto, cuatro juegos por shard, ausencia de errores y grupo completo; no sobrescribe evidencia. El informe rechaza mezclas de SHA y duplicados y muestra transiciones emparejadas, censura y resultados por mapa. Si falla una partida, conservar log y corregir antes de repetir en un directorio nuevo.

Criterios de promoción propuestos, no reglas aprobadas: reducir sesgo respecto a baseline en ambas reglas y reserva; no sustituir victorias por bloqueos; inspeccionar por mapa y niebla; no introducir acciones ilegales, cambios inesperados de hash o regresiones. No elegir ganador con doce partidas ni extrapolar a PvP. Repetir el test antiguo y suites fog, supply, production, AI parity. Comparar p95 con hardware y carga iguales; medir Android real.

Pendientes explícitos: ejecución Godot de los nuevos ensayos, resultados comparativos, calibrar candidato, mapas grandes 24×18/40×30, facciones/comandantes, editor de mapa y distribución de posiciones, transportes/poderes/tecnologías, niveles y adaptación, paridad con niebla y perfiles móviles. No existe aprobación para un cambio productivo. No mezclar esta rama con main hasta revisar solapamientos y resultados.

## Diferencia entre línea histórica y configuración jugable
TouchBoard.new_game llama a Session.start con balanced_opening=true. La auditoría económica antigua llama al motor sin ese campo (baseline histórico); opening_3 representa la apertura jugable en estas configuraciones de economía/relés. El informe compara ambas líneas de referencia de forma obligatoria. Los brazos opening_3_round y opening_3_reply_* aíslan cada cambio sobre la apertura existente, en vez de confundir supresión del límite con compensación. La configuración moderna opening_3_round es otro control negativo. La selección de facciones/comandantes todavía es identidad visual, no un conjunto de poderes activos: ver FACTION_COMMANDER_SELECTION_IMPLEMENTATION.md. No inventar modificadores. El test_ai_certified_map_league.gd ya cubre mapas certificados de 10×8, 24×18 y 40×30 con clima, niebla y apertura de tres órdenes; reutilizar esa batería en lugar de atribuir su trabajo a esta entrega.

## Rama subordinada: guarded advance
En ai/guarded-advance-experiment-20261215 se añade una política opcional `guarded_advance` al final de la selección táctica. Mantiene el avance por distancia, toma hasta 12 candidatos de bajo coste de ruta y reordena con AIInfluence.assess sobre la observación pública. No simula el turno enemigo, no impone veto de peligro ni cambia la lógica normal por defecto. Las pruebas de privacidad y paridad verifican ambos bandos, manipulación de munición privada, unidad oculta, replay autoritativo, tamaño máximo de la lista y guardado. Ejecutar primero:

```bash
python3 tools/run_isolated_godot_qa.py --godot godot --timeout 120 --require-receipt tests/test_ai_guarded_advance.gd 'PASS guarded advance: bounded public-risk ranking, mirrored legal replay, fog privacy and unchanged default' tests/test_ai_guarded_advance.gd
python3 -m unittest discover -s tools -p test_run_initiative_experiments.py
python3 tools/run_initiative_experiments.py run --godot godot --ruleset classic modern --cohort fixed --candidate baseline opening_3 opening_3_guarded_both opening_3_guarded_first opening_3_guarded_second --jobs 2 --out /tmp/initiative-guarded-fixed
```

Tres brazos adicionales hacen 18 candidatos y 1656 partidas posibles en esta rama. El análisis exige hash inicial idéntico al control jugable para brazos guarded y contabiliza motivos de órdenes. No mezclar evidencia con la rama anterior (SHA distinto). Solo evaluar reserva tras escoger con calibración. La política es una candidata táctica, no un nivel de dificultad certificado. No activar globalmente hasta comprobar resultados y p95.
