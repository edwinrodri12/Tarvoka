# Selección de candidatos sin contaminar la reserva

Este analizador está en una rama separada basada en `95f63514` para no cancelar la CI de 900 partidas de calibración y mapas fijos. No modifica Godot, ni políticas, ni reglas. La matriz de simulación se mantiene fijada al SHA que generó la evidencia; el selector puede analizar sus ZIP sin descomprimirlos.

1. Esperar a que la CI [49629217053](https://github.com/edwinrodri12/Tarvoka/actions/runs/49629217053) complete los cuatro grupos. Descargar artefactos completos, no usar solo los log PASS.
2. En esta rama, ejecutar `python3 -m unittest discover -s tools -p test_select_initiative_candidates.py`.
3. `python3 tools/select_initiative_candidates.py select /ruta/a/artefactos/*.zip --output /tmp/frozen-plan.json`. Rechaza datos incompletos, fuentes mezcladas y cualquier fila holdout. Registra hash de la evidencia sin tiempos de CPU, estratos por mapa/niebla/cohorte y patrones de pares por iniciativa.
4. Congelar el plan (guardar en evidencia del PR). No elegir candidatos según resultados de reserva. Ejecutar los brazos impresos de cada modalidad en worktree limpio del **SHA de simulación original**, con `--cohort holdout --candidate baseline opening_3 ...`. No ejecutar el resto de brazos en reserva.
5. `python3 tools/select_initiative_candidates.py holdout /ruta/reserva/*.zip --plan /tmp/frozen-plan.json --output /tmp/holdout-assessment.json`.

Criterio conservador propuesto, no aprobado como regla comercial: sin incremento de censura, mejor paridad global, sin aumento del sesgo por niebla o cohorte de selección, del peor mapa ni de pares con ganador fijo por bando físico. Hasta dos candidatos por modalidad. Si ninguno cumple, no elegir ninguno. En reserva también se comprueba que no aumentan las victorias del mismo bando físico independientemente del iniciador. No usar precisión estadística falsa con mapas deterministas. Las variantes sin apertura, eliminación de relés y políticas exclusivas de un bando son diagnósticas; no entran en la selección de cambios competitivos universales.

La primera ronda de la muestra inicial confirma que la modalidad moderna con apertura 3 ya concede al respondedor una ventaja media de 1.625 unidades, 12 HP y 1.125 relés, aunque su saldo es menor (-368.75 créditos). La compensación combinada no mejora la tasa de victoria de esa muestra. En clásico, apertura 3 deja igual número de unidades y HP tras la primera ronda, pero el iniciador conserva 100 créditos más y gana 10/12 partidas. Son señales para investigar, no pruebas causales: el gasto y el ingreso ocurren antes del corte de ronda. Una corrección monetaria uniforme no está justificada.

## Seguimiento de evidencia (cuarta ejecución)
Verificación local exacta del runner y selector original (2fbca21): 8 + 5 tests PASS. Hashes Git de los cuatro blobs coinciden con GitHub: runner b6dde265bfb2aa60a0008228f992a68114b95336; tests runner 0217f1e987d6fe1bc175d755e360fa59fce48bd2; selector 4606eb680bf2d2f22c020f0ae6b2dcbb477f8088; tests selector 85d14dc1cc10d7ca7cce24e6eb2bb235183b6853.

Artefactos reales de CI 49629217053: 16923050563 (modern fixed), 16922582611 (classic calibration), 16923886120 (classic fixed). El runner validó 660 filas, 45 grupos, 49.959 órdenes reejecutadas; 653 partidas terminadas y 7 censuradas. SHA fuente 95f63514c8f513e30c6f2f42295687383956f124; huella **parcial** d39370766fbc32b8f0634c6e8f30d67ee3255f9ae515de7bc0a8547fe966d62a. Selector rechazó correctamente la ausencia de modern calibration. No se abrió reserva. Sin modificar las reglas de ranking predefinidas, reforzar que la selección exige todos los 15 brazos de entrenamiento (900 filas), incluso diagnósticos. No omitir variantes fallidas.

## Cierre de calibración y congelación — 15 dic 2026
La nueva versión del selector 12420b1 superó 6/6 tests locales (blobs idénticos: a60d75d7a70c9701f1f5fabb2aad9195a28c1bbe y 77dd38c42cc499da45c6fac77773101955fdf82d). CI 49629217053: los cuatro jobs de simulación y el analizador pasaron. Se descargó el cuarto artefacto 16923566601. Análisis local de los 900 registros completos: 60 grupos, 884 resueltas, 16 censuradas (todas eliminación moderna), 72.382 órdenes reejecutadas, 489 victorias de iniciador y 395 respondedor sumando brazos heterogéneos. Huella completa: 2798929a8aa9d63a2f7f5ddf0c31bd84c2ef7b7a5b16a0f2f2621baf901d1852. No confundir la suma de brazos con una tasa de equilibrio.

| Variante | Clásica primero/segundo | Moderna primero/segundo |
|---|---:|---:|
| baseline | 25/3 | 22/10 |
| opening_3 | 16/12 | 10/22 |
| opening_3_round | 10/18 | 10/22 |
| opening_3_reply_100 | 16/12 | 10/22 |
| opening_3_reply_200 | 16/12 | 10/22 |
| opening_1 | 7/21 | 16/16 |
| opening_2 | 11/17 | 8/24 |
| combined | 4/24 | 8/24 |

**Shortlist vacía en las dos modalidades.** La apertura moderna de una orden parece 50/50 global, pero falla el requisito preestablecido de no empeorar el sesgo de una cohorte: fixed 4/12, calibration 12/4 (riesgo 0.25 frente a 0.125 del control en calibration). La apertura clásica actual es la mejor de los candidatos permitidos en paridad global, aunque no es certificación PvP. La política de urgencia simétrica sin límite inicial es diagnóstica y no se promociona.

Plan congelado **antes de consultar la reserva** en docs/AI_INITIATIVE_FROZEN_PLAN_20261215.json. Proyección compacta del resultado real del selector, conserva exactamente schema, source, training_sha256, listas vacías y brazos de reserva; perfiles completos reproducibles con los cuatro ZIP. Ejecutar exclusivamente baseline y opening_3 para ambas modalidades (64 partidas) en SHA 95f63514. No utilizar estos resultados para escoger ni afinar candidatos posteriores; nuevas familias deben tener una reserva nueva y predeclarada. No modificar criterios por resultados observados. El flujo CI adicional solo ejecuta este plan.

## Auditoría reproducible de registros originales
La ejecución siguiente añade tools/verify_initiative_artifacts.py. Verifica los archivos .log/.jsonl y summary.json de cada ZIP contra el parser original de Godot, la matriz predeclarada, SHA fuente y huella del plan congelado. No extrae archivos, rechaza duplicados, ficheros inesperados, errores de Godot, muestras incompletas o selección alterada. Emite SHA-256 de cada ZIP y recuentos auditados.
```bash
python3 -m unittest discover -s tools -p test_verify_initiative_artifacts.py
python3 tools/verify_initiative_artifacts.py training /tmp/initiative-*.zip --plan docs/AI_INITIATIVE_FROZEN_PLAN_20261215.json --output /tmp/training-audit.json
python3 tools/verify_initiative_artifacts.py holdout /tmp/frozen-reserve-classic.zip /tmp/frozen-reserve-modern.zip --plan docs/AI_INITIATIVE_FROZEN_PLAN_20261215.json --output /tmp/reserve-audit.json
```
Pruebas locales 3/3 PASS, 14/14 previas runner/selector también PASS. Blobs auditor e06607ebdfb36c50c35c6745b6e958ed85a56441 y tests 6c8f2f1d41e62eada372f0ee0c885fa0e2dbb1c3. Auditoría real de los 4 ZIP 16923050563,16922582611,16923886120,16923566601: 900 filas, 225 fragmentos, 72382 órdenes; todos los recibos limpios y filas coinciden con sus logs. Los cuatro summary.json se regeneraron idénticos. La huella 2798929a8aa9d63a2f7f5ddf0c31bd84c2ef7b7a5b16a0f2f2621baf901d1852 y ambas listas vacías coinciden con el plan. Esto refuerza la evidencia existente, no cuenta como 900 nuevas partidas. No reiniciar la CI de reserva, su SHA permanece fijado; usar el auditor al descargar sus dos ZIP.
