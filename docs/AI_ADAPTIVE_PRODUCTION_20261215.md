# Adaptive production — experimental opt-in (15 Dec 2026)

Base `9e48d96`. No gameplay values changed. `BasicAI.step(state,{"adaptive_production":true})` optionally considers an affordable air/naval counter across producers before ordinary modern reinforcement; default and classic rules unchanged. Demand uses visible armed hostile aircraft and ships; friendly units able to fire on each domain reduce the deficit. Score uses coverage gaps and attack/cost, not private enemy ammunition, unseen terrain or treasury. Existing legal purchase checks, supply budget, production limit and camp reserve remain authoritative. Emergency logistics bypasses the experimental branch. No new save fields, no artificial cash or extra actions.

Limitations: counts are not tactical reach, route feasibility or damage predictions; multirole coverage may be overestimated, and the test is not proof of stronger AI. No transport/cargo/EW/powers introduced. Before enabling, run mirrored policy tests, then cross-play against the original policy with the same opening and maps. Measure purchase distribution, outcome, stalls, supply and latency. Do not merge into other experimental branches before reconciliation.

```bash
python3 tools/run_isolated_godot_qa.py --godot godot --timeout 120 --require-receipt tests/test_ai_adaptive_production.gd 'PASS adaptive production: four mirrored fog cases, legal counters, private stock independence and budget fallback' tests/test_ai_adaptive_production.gd
```
