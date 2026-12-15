# Adaptive cross-play — 15 Dec 2026

Branch based on `7c0f636` (experimental counter-production). Reuses the established modern relay league, adding opt-in telemetry and a separate fixture. Historical tests retain their original policy and result fields. No changes to runtime or combat rules.

Four arms per map and initiative: ordinary vs ordinary, adaptive starter only, adaptive responder only, adaptive on both sides. 4 seeds × 2 fog conditions × 2 initiative sides × 4 arms × 3 board sizes = 192 games. Independent research seeds 28120–28123, not the initiative holdout. Weather varies across templates. Uses native 3-order opening, 60 phase cap, legal replay, immutable input, and each resulting action's save roundtrip. Reports counter purchases, purchases by role, supply actions, CPU/decision counts, reason distribution, per-side wins, initial and final hashes. Unactivated policies must reproduce the matched baseline final state. No claim of improvement without changed decisions and cross-play evidence.

The CI first runs the focused adaptive-production contract, then compact map shards; medium and large only run on compact success. Each template can run separately via TARVOKA_ADAPTIVE_TEMPLATE=0..3 (16 games each). For local use, run only after the focused contract succeeds:
```bash
export TARVOKA_QA_SOURCE=$(git rev-parse HEAD)
for size in compact medium large; do
  TARVOKA_ADAPTIVE_SIZE=$size python3 tools/run_isolated_godot_qa.py --godot godot --timeout 600 --require-receipt tests/test_ai_adaptive_crossplay.gd 'PASS adaptive crossplay: paired modern games, legal replay, per-order save parity and activation telemetry' tests/test_ai_adaptive_crossplay.gd
done
```

Potential trade-offs: immediate counter purchases can delay capture, spending and supplies; a platform's actual range, deployment accessibility and cost of relocating are not represented by the current deficit metric. Evaluate both initiative sides and all sizes separately; no win-rate extrapolation to human play. If no activations, add targeted coastal/air-pressure fixtures before trying new heuristics. No activation by default.
