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
