# Modern tempo laboratory — 2026-12-15

Base `95f63514`. The completed modern fixed cohort (CI 49629217053, job 152845355022) produced 240 games, 233 decided and 7 censored. Every currently eligible opening/credit intervention still gave only 4/16 wins to the starter; uncapped baseline gave 12/16. Elimination-only had 7/16 censored. Urgency both without native opening gave 6/16, responder-only 8/16 but asymmetric policy is not a fair release rule. Wait for calibration before drawing population conclusions.

Eight extra diagnostic arms, modern only:
- External early ending of starter phase after 3, 4, 5 or 6 successful orders, no native opening field.
- Native opening 3 with external responder cap of 3, 4 or 5 orders on its first phase only.
- Native opening 3 plus symmetric relay_urgency.

These are **QA early end-turn policies**, not new game rules or validated UI. The AI cannot see an external cap, so an external 3 is not guaranteed equivalent to native 3. Compare both before interpreting dose-response. All individual actions, capture, income, state hashes and saved game constraints still go through Session. Initial hashes for external arms must equal baseline; reply arms and live urgency equal opening_3. Both first and reply actual order counts reported.

Run fixed and calibration with both controls (320 games). Do not include holdout until selecting finalists; do not mix different SHAs.
```bash
python3 -m unittest discover -s tools -p test_run_initiative_experiments.py
python3 tools/run_initiative_experiments.py run --godot godot --ruleset modern --cohort fixed calibration --candidate baseline opening_3 modern_external_3 modern_external_4 modern_external_5 modern_external_6 modern_reply_3 modern_reply_4 modern_reply_5 modern_live_urgency --jobs 2 --out /tmp/modern-tempo
```
A promising candidate requires a native authority implementation and a second full comparison with cap-aware AI, save and UI rules, before any promotion. No such product change is authorized yet. The previous selector excludes these new diagnostics by design; review new candidates in a separate predeclared selection plan after calibration. No Godot validation yet for this branch.

## Fixed cohort complete; execute the predeclared calibration cohort
CI 49630770824 / job 152850929122 PASS, source 3639637b03cbc19c0d8b8c495879d3f6abd34a47. Downloaded actual ZIP 16922769382: 160 rows, 160 resolved, 11,240 authoritative orders. All ten arms, 16 games each. Compared exact final state hashes with the native opening control. External cap 3 has a different initial state (no native opening field) but all 16 final hashes match native opening 3; this equivalence is observed in these fixed fixtures only.
| Arm | Starter | Responder | Winner changes from native 3 |
|---|---:|---:|---:|
| baseline | 12 | 4 | 8 |
| opening_3 | 4 | 12 | 0 |
| external_3 | 4 | 12 | 0 |
| external_4 | 4 | 12 | 4 |
| external_5 | 4 | 12 | 8 |
| external_6 | 10 | 6 | 6 |
| reply_3 | 10 | 6 | 10 |
| reply_4 | 4 | 12 | 4 |
| reply_5 | 6 | 10 | 6 |
| live_urgency | 4 | 12 | 4 |

No monotonic relationship between first cap and wins. All alternatives need the already planned independent calibration cohort (same code SHA, four generated seeds). Execute all ten arms, no cherry picking; 160 additional games. The frozen reserve of the earlier 900-game experiment is excluded. These are external QA constraints, not native game rules.

Predeclared follow-up decision before looking at this calibration result: compare external_4/5/6 and reply_3/4/5 against native opening_3 separately by cohort; require better overall initiative parity, no increase in censored games, no worsening in either cohort or fog stratum, no increase in fixed-physical-side pairs or worst template skew. Report external_3 and live_urgency as diagnostic controls. If any passes, evaluate native cap-aware implementation in a fresh branch with its own new held-out seeds; do not promote from external caps. If none passes, preserve current rules and record negative result. The strict selection rule follows the earlier selector's criteria; it is not a human balance certification.

## Evidence auditor — 15 Dec 2026
Use `tools/assess_modern_tempo.py` for the predeclared decision. It validates all 40 shard receipts per cohort, exact source SHA, raw logs against JSONL, matched pairs, native/external-3 final hashes, censoring and all six frozen selection criteria. A fixed-only run is diagnostic and cannot generate a shortlist.
```bash
python3 -m unittest discover -s tools -p test_assess_modern_tempo.py
python3 tools/assess_modern_tempo.py --fixed /tmp/fixed.zip --fixed-only --output /tmp/fixed-audit.json
python3 tools/assess_modern_tempo.py --fixed /tmp/fixed.zip --calibration /tmp/calibration.zip --output /tmp/tempo-assessment.json
```
Local verification: six tests passed, runner blob 82eb899f8803ccd9fd68df3d22245dd4b9e08c03; auditor f9a014ac1572dab5594be78cb741a2855edf9d87, tests 735c8943fb23d39f727ac16f665c2ca32189d3ea. Real ZIP 16922769382 validated: 160 games and matching original logs, complete=false until calibration. No selection or old holdout reuse.
