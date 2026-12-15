# TARVOKA Online + Workshop — foundation V1

2026-12-13. Independent candidate on main 152393b8dd1d9369fa3798370fb965f15c036dbf.
Scope owner: Online/Workshop. No edits to existing offline, UI, art, campaign, or shared workflows. No paid services, accounts, public deployments, committed secrets or billing changes.

## Candidate components
- MatchAuthorityV1: strict revisioned JSON orders, actual BattleSession move/attack/end_turn/purchase/resupply/deploy_camp/attack_camp. Camp prices and policies only from trusted configured scenario. Explicit per-seat fog terrain and roster, own treasury, generic receipts.
- LocalMatchGatewayV1: local 256-bit capabilities, trusted seat binding, bounded per-seat request ID cache, conflict detection and replay across trusted restart. No raw checkpoint in network responses.
- LoopbackMatchServerV1: actual TCP on 127.0.0.1, newline framed JSON, bounded request/reply sizes, concurrent peers, deadlines and partial writes. Development only: no TLS, public bind, HTTP or cloud endpoint.
- LocalMatchJournalV1 + DurableLocalMatchV1: alternating checksum-verified records and single-writer generation compare, persist changed state/receipt before acknowledging. Fail closed on ambiguous write. Credentials supplied separately. No database transaction/multi-process locking or power-loss/fsync guarantee; do not use as a production store.
- CommunityMapV1: authored JSON for existing 10×8, 24×18 and 40×30 boards, two seats, official role stats, terrain and domain occupancy, map-to-elimination-state adapter. No executable payloads/custom assets.
- CommunityMapEditorV1: unit placement/removal/replacement, terrain paint, rename, fog, undo/redo and tactical state validation.
- CommunityMapDraftStoreV1: immutable validated local revisions by SHA-256 content ID; bounded library, no path from map content, temporary write/readback and rename. No cloud publishing or cross-process concurrency.
- CommunityMapCanvasV1 + CommunityMapEditorScreenV1 + CommunityMapEditorPrototype.tscn: standalone editing scene, tap-to-edit, terrain and unit tools, local save/load and validation; not attached to the main menu, no playable preview scene yet.
- LocalHostMainV1: standalone development Godot headless entrypoint, trusted private configuration file, local journal create/recover and loopback-only server. Independent Python process harness uses ephemeral tokens and temporary directory, split frames, both seats and restart.
- Dedicated CI: exact receipts for foundation/engine parity, loopback/reconnect/torn journal, standalone editor/drafts and independent Godot host process. Independent Python-client job can run without Godot. Superseded jobs in this dedicated workflow are coalesced; shared workflows unchanged.
- Local evidence: Python compilation of exact Git blobs 659f3b52dcd345b9a6d61265fbd9f03c6274f70b (process harness) and a8e8b15bee557c53df198bd4185388049d501e5e (separate PostgreSQL race harness), plus 7/7 real local TCP client framing/envelope tests against controlled peer, exact test blob 5a678c10fe60d193ca70c9daeabb152f8b9478e7. This is NOT Godot host or PostgreSQL runtime acceptance. Godot 4.3 and PostgreSQL unavailable locally; public Git checkout failed DNS resolution; Actions observed queued. No merge until exact-head QA and current-main reconciliation.

## Historical work
Draft #370 (13fa82b8) holds MapBlueprintLab and MapScenarioManifest for generated 2/4/6/8-seat geometry. Absent from main. Preserve it; do not merge obsolete full branch or claim 4–8 runtime. Review two-seat conversion later; reconcile UrbanEconomy MAX_SITES=16 before expanding.

## Production boundaries / resume
1. Inspect PR #1746 latest exact-head CI (all three receipts and shared checks), correct any errors, repeat. Preserve concurrent changes. First priority: runtime verification, not another untested expansion. The local environment has no Godot binary/network checkout.
2. Standalone headless host and independent-process test now implemented; validate actual execution. Complete authorized view fields (visible installations, own readiness) and command/response semantics after passing. Local capability tokens are not production accounts.
3. Separate draft #1749 contains private PostgreSQL CAS and durable accepted receipts with fixture/race CI; no deployment or runtime acceptance. Once both candidates pass, wire a trusted worker to it, implement identity binding, authenticated request limits and secure transport. Supabase integration requires later setup; no cloud billing/signup without user action. Keep offline mode untouched.
4. Integrate editor only after native/mobile UI validation; add buildings, weather/biomes, scenario rules and actual battle preview using approved contracts. Current map format is elimination-only, no ranked eligibility.
5. Community publication: server validation, immutable versions, authorship, quotas, reporting/moderation, deletion, download/offline cache. Ranked maps must be curated.
6. Multi-seat engine and teams are separate; expand only after authority, fog, economics, victories and fairness validated. No visual/art changes.

## 2026-12-13 continuation — trusted backend worker
- TrustedOrderWorkerV1.gd: isolated one-shot headless adapter accepts only trusted private input/output paths and bounded snapshot/order/seat/revision, invokes actual MatchAuthorityV1 and returns an internal accepted snapshot or generic rejection. No client endpoint, no cloud, no shared gameplay edits.
- tests/online_trusted_worker_acceptance.py exercises a real worker using a trusted checksum-verified local journal checkpoint: wrong seat, accepted movement, stale revision and end-turn, exact receipt required by dedicated CI. Godot execution still pending.
- Related #1749 now includes PostgreSQL scoped preflight, canonical worker orchestration and process adapter. 16/16 local Python tests passed with mocked DB/engine and real controlled Python subprocesses; not actual PostgreSQL/Godot validation. The one-shot bridge is development-only; production will need a bounded persistent engine pool.
- Resume with latest exact-head CI in both PRs; then build a joint integration candidate and certify actual DB + Godot order, concurrent CAS, replay and projection. Do not add public authentication or deploy until this passes.
