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
