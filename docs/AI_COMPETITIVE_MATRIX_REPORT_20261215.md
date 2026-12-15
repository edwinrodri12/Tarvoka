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

Los tests del agregador son nuevos y todavía no ejecutados. Se conservan las pruebas originales sin cambios.
