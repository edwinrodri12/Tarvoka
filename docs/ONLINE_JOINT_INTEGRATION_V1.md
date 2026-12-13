# Online + Workshop / PostgreSQL joint acceptance

2026-12-13. Candidate only; not merged into main, no public endpoint, no cloud account or charges.

## Provenance
- Base main: 152393b8dd1d9369fa3798370fb965f15c036dbf.
- Exact parent #1746: 65cf789e960104b090b6aad0af6dd4d04df8a6da.
- Exact parent #1749: a8815cb806b463e499dbbf98366ed1144b721d34.
- Two-parent integration commit: 455aaa0d30a2ed3e3c14914689bdb69e654ed9a4.
- Compare against each parent verified only other parent's added files. Original branches unchanged. Future fixes must be reconciled with these parents before main integration; do not merge all drafts independently.

## Implemented in integration
- Trusted Godot worker supports a read-only per-seat projection in addition to orders; scoped PostgreSQL load and private process adapter connect the existing pieces.
- projection_worker.py validates exact public response keys, dimensions, fog/terrain consistency, bounded units/positions, revision and own treasury. Rejects hidden enemy records, unexpected private fields and internal exceptions. It cannot independently prove the Godot sight calculation correct; Godot remains authoritative.
- Joint PostgreSQL/Godot acceptance creates isolated matches from a real Godot checkpoint, loads both seat projections, rejects nonmembers/cross-match/wrong-turn/hidden attacks, accepts movement and end turn, verifies exact replay after the turn changed, and races two real engine invocations against PostgreSQL CAS for distinct and duplicate request IDs. Requires exact PASS receipt. No real account auth, HTTP/TLS, multi-seat or deployment yet.
- Dedicated CI starts PostgreSQL 16 with QA-only credentials and downloads Godot 4.3; uses pinned psycopg 3.2.3. Existing independent checks retained.

## Actual local evidence
13/13 new tests passed: 10 projection validation cases with mocked store/engine, 3 actual controlled Python subprocess cases. Exact tested Git blobs: projection_worker.py 4985c33879dd4d08fcf24c811b2ec241330d41ec; test_projection_worker.py f9262ae1c406d5c637daf71c9fee13fd15caf0f0; godot_process_engine.py 054d9636fb18590045f339b7a67a04aa6f2f0a95; test_projection_process.py 2fe7cea99937cec2357f4949f23be117fcdf1676. Published blobs matched. No local Godot or PostgreSQL binary/driver available. Prior parent runtime jobs observed queued; actual integrated runtime remains unverified.

## Acceptance / resume
1. Inspect latest joint and parent CI jobs; resolve compile, runtime, SQL or dependency failures and re-run. Require all independent and joint receipts. Verify current-main diff and reconcile any concurrent parent changes.
2. If verified, preserve one coherent merge route with a single candidate containing both parents; close superseded drafts only after safe integration, retaining history.
3. After runtime acceptance, complete own-unit action/readiness and authorized installations in projection, persistent worker pool, strict authenticated identity binding, secure transport, resource limits and mobile UI. No cloud billing, production credentials or deployment before explicit infrastructure setup.
4. Workshop stays local prototype; add approved facilities/biomes, real battle preview and mobile tests after native editor acceptance. Community publication and moderation remain pending.
