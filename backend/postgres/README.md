# Online PostgreSQL contract — isolated candidate

2026-12-13. Base main 152393b8dd1d9369fa3798370fb965f15c036dbf. Independent from PR #1746; no existing game files changed. No cloud account, billing, deployment or credential created. The migration is for a fresh development database ONLY until tested/reviewed; do not apply blindly to an existing Supabase project.

## Contract
- Private schema tarvoka_online, two seats bound to UUIDs, pinned ruleset, bounded authoritative snapshot, revision.
- Service-only commit_accepted_order: row lock, membership, ruleset, exact accepted-request replay or conflict, revision CAS, active seat, terminal status, bounded snapshot envelope. Update and receipt insert share one transaction. No direct client privileges or RLS policies.
- Only a trusted worker authenticates the user, reads the authoritative snapshot, maps identity to seat, applies the exact Godot BattleSession/SaveCodec version, canonicalizes request and hashes its body, and calls the CAS. Never accept candidate snapshots, actor IDs or ruleset decisions from client input. PostgreSQL checks envelope, not tactical legality.
- Accepted receipts survive process restarts and are scoped by match, actor and request UUID. Failed/nonaccepted requests are NOT persisted; they are safe to retry subject to current revision and engine validation, not guaranteed identical error replay. Retention/archival and quotas remain undecided.
- Server must wait for successful transaction COMMIT before acknowledging; a network interruption after commit is handled by retry with same request UUID/digest and revision. Client UUID reuse with different payload is rejected for accepted receipts. No realtime subscription to private tables.
- Direct PostgreSQL worker connection (or trusted backend adapter) only. Do not add the private schema to a public API or ship service_role/database credentials in Godot Android. The service_role grants are a compatibility example; production should use a dedicated restricted role and reviewed RLS/connection policy. Fixture SQL uses a mock BYPASSRLS role in plain PostgreSQL.
- No ranked readiness, public matchmaking, user profile, moderation, multi-seat, backup/retention, or actual Supabase integration claimed.

## Validation
Dedicated PostgreSQL 16 CI service, mock anon/authenticated/service_role, permissions and CAS/rollback tests, two independent connection races (different and same request IDs). These use minimal snapshot envelopes; Godot parity and external security tests remain separate. Local environment has no PostgreSQL server, so CI acceptance is pending. Do not merge until actual logs and current-main scope verified.

## Resume
1. Verify exact-head SQL and race receipts; fix any failures. No cloud deployment.
2. In #1746, pass native Godot, standalone host and UI checks. Design a server-side adapter that maps revision and request UUID/digest, loads the pinned engine state, commits CAS, handles stale conflicts and replays before applying orders.
3. Add JWT verification, private match creation/join, scoped projection, rate limits, authenticated user identity and backend integration tests. Confirm backup policy, storage quotas, migration rollback and monitoring before external beta.

## 2026-12-13 continuation
- Fixed two malformed dollar-quote delimiters in SQL fixture, verified exact readback. Invalid JSONB data exceptions now return generic rejection, with escaped-NUL fixture.
- 002_online_match_preflight.sql adds scoped worker-only match load and consistent match/receipt lookup before engine work. Direct SELECT on matches revoked for service_role. Preflight is not a reservation: final CAS remains mandatory.
- authority_worker.py: canonical bounded order, UUID normalization, stable digest, preflight before engine, exact receipt whitelist, concurrent replay, parameterized DB-API and COMMIT before acknowledgement. Caller must authenticate actor and pin ruleset; engine is injected.
- godot_process_engine.py: one-shot development-only bridge to TrustedOrderWorkerV1.gd in PR #1746. Private temp directory, 0600 input, no shell or public network, bounded file and timeout. Production should replace process-per-order with a bounded persistent worker pool. The adapter expects the trusted command to end in `--` before private paths.
- Local QA actually executed 16/16 Python unit cases, including six real subprocess cases against a controlled Python peer, not Godot. Exact tested Git blobs: authority_worker 3808829fdf8adf1e0bbcbb77ef054cae7cae49d1; test_authority_worker b20d45afb8e730456e5574a9f5d389e5f6eaeb4e; godot_process_engine 30428d563cb74409edf4d140d9846dd67232e455; test_godot_process_engine 9ebca70c977127e6cfd054a831a918f4ecf21f14. Published blobs independently read back equal. PostgreSQL and Godot runtime unavailable locally; CI queued. No external cloud setup.
- Resume: certify SQL migrations/permissions/races and Godot one-shot acceptance on #1746, then make an integration candidate containing both exact tested branches. Run an actual PostgreSQL + Godot end-to-end test of order, replay, concurrent conflict, and fog projection before exposing any HTTP service.
