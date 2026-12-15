# Contratos competitivos — 15 diciembre 2026

Rama independiente ai/competitive-matchup-contracts-20261215, base 9e48d96. Solo QA, sin cambios de atributos, precios, habilidades o reglas. La auditoría anterior no barrió todas las combinaciones de combate. Este bloque complementa test_modern_arsenal, test_counterfire_doctrine, test_terrain_tactics y test_eight_faction_selection.

- test_competitive_matchup_matrix.gd: 32×32 pares dirigidos de roles; distancia adyacente, mínimo, máximo y fuera de alcance sin repeticiones; ambos lados reflejados, niebla sí/no y bosque para defensores terrestres. Prueba autoridad de Session.attack, integridad del estado, consumo de munición, contrafuego, proyectiles de un solo uso, vista previa privada y guardado. Una fila por par a alcance mínimo sin niebla/cobertura, total 1024. El valor ponderado por HP es una aproximación de intercambio, NO créditos realmente transferidos ni clasificación estratégica. No usarla sola para nerfs; unidades de apoyo tienen valor fuera del duelo.
- test_faction_competitive_neutrality.gd: 56 asignaciones ordenadas de ocho identidades × dos mapas × dos iniciadores × dos modos de niebla = 448 casos. Compara orden IA y fin de turno contra estado sin decoración, tras eliminar exclusivamente visual_factions; preserva identidad y guardado. La documentación FACTION_COMMANDER_SELECTION_IMPLEMENTATION.md especifica que las identidades son visuales y no conceden poderes. El contrato debe ser revisado cuando existan habilidades aprobadas; no implementar modificadores de facción de forma unilateral.

## Ejecución propuesta
```bash
for shard in 0 1 2 3 4 5 6 7; do
  TARVOKA_MATCHUP_SHARD="$shard" python3 tools/run_isolated_godot_qa.py --godot godot --timeout 600 --require-receipt tests/test_competitive_matchup_matrix.gd 'PASS competitive matchup matrix: mirrored range/domain/cover/fog contracts and legal exchange accounting' tests/test_competitive_matchup_matrix.gd > "/tmp/matchup-$shard.log" 2>&1 || exit 1
done
python3 tools/run_isolated_godot_qa.py --godot godot --timeout 240 --require-receipt tests/test_faction_competitive_neutrality.gd 'PASS faction competitive neutrality: 448 ordered identity cases preserve AI action, turn, economy and saves' tests/test_faction_competitive_neutrality.gd
```

Conservar resultados por SHA y verificar 1024 filas únicas en los ocho fragmentos, sin errores. No hay resultados Godot nuevos certificados aún. Pendiente: coste de oportunidad de producción, composiciones equivalentes por presupuesto, movilidad real, suministro, capturas, poder de comandantes (no implementado en esta base) y pruebas humanas.
