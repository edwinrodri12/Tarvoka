# Consolidación de matriz competitiva

Rama independiente sobre `b7712d9`, no cancela la CI de los ocho fragmentos. Solo analizar los ZIP de la ejecución [49629174039](https://github.com/edwinrodri12/Tarvoka/actions/runs/49629174039) y comprobar que corresponden al mismo commit; el formato original no incrusta SHA en cada fila. El informe rechaza fragmentos incompletos, duplicados, errores, precios inconsistentes y daños ilegales. Por defecto exige los 1024 enfrentamientos. `--allow-partial` produce un diagnóstico explícitamente incompleto.

Primer fragmento terminado: shard 1, job 152845205435, 128 parejas, 1728 comprobaciones, 512 legales; recibo exacto PASS. En la muestra al alcance mínimo sin niebla ni cobertura:

| Rol atacante | Parejas legales | Intercambios de valor positivos | Negativos | Neutros |
|---|---:|---:|---:|---:|
| artillery | 16 | 16 | 0 | 0 |
| assault | 16 | 16 | 0 | 0 |
| engineer | 16 | 10 | 6 | 0 |
| apc | 16 | 11 | 4 | 1 |

No hubo ataques legales de daño cero en las 64 parejas legales de esta muestra. No usar estas cifras para rebalancear sin comprobar utilidad, captura, producción, movilidad, logística, clima y contramedidas. La métrica es coste proporcional al HP intercambiado, no ingresos reales ni una clasificación de calidad.

```bash
python3 -m unittest discover -s tools -p test_analyze_competitive_matchups.py
python3 tools/analyze_competitive_matchups.py /tmp/matchups-*.zip --output /tmp/competitive-summary.json
```

Validación local completada: cinco pruebas Python PASS (test_complete, test_illegal_damage, test_missing_receipt_and_rows, test_mixed_price, test_partial_and_duplicate). Se verificó igualdad exacta de los blobs locales con los del commit 38d0c60: agregador a7e0c195c8fe5836aae3a9e63c8cd74b5512d3f4 y tests 791c9ec9ab1c19f39bcab0fa6a5700fdfd517ec6. Se descargó y procesó el ZIP real 16923890705 (matchups-1, mismo job), con `--allow-partial`; resultado 128 filas, complete=false, 1728 intercambios, 512 legales. Se conservan las pruebas originales sin cambios. Los siete fragmentos restantes siguen pendientes.

## Cuarta parte ampliada (quinta ejecución)
Cuatro fragmentos completos 0–3, artefactos 16925175339, 16923890705, 16923053572, 16924837081, todos de CI 49629174039. Consolidado local: 512 filas, 7.680 comprobaciones, 1.792 legales, cero ataques de daño cero en la muestra reportada al alcance mínimo. No completar por extrapolación los cuatro fragmentos restantes.

Hallazgo de diseño: line y assault tienen exactamente los mismos campos de intercambio al atacar a los 32 roles a distancia mínima (16 legales cada uno), pero cuestan 200 y 250 créditos. Catálogo: HP 10 vs 9, movimiento 3, ataque 5, defensa 0, visión 3, alcance 1, reacción 55%, munición 6, combustible 0; ambos capturan y pueden recibir servicio de campamentos. No se halló bonificación urbana específica para assault en TerrainTactics.gd. No afirmar dominancia global: recibir daño, rutas de campaña, servicios, desbloqueos y composición también cuentan. El ingeniero sí dispone de construcción de campamento en CampTactics.gd. El nuevo detector identifica firmas de ataques equivalentes a distinto precio, con el mismo dominio y mínimo alcance y 32 objetivos verificados. Excluye unidades sin ataques legales y precios iguales. Es un diagnóstico, no una propuesta de precios ni una modificación de reglas.
