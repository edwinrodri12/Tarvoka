# TARVOKA Online + Workshop — foundation V1

2026-12-13. Independent candidate on main 152393b8dd1d9369fa3798370fb965f15c036dbf.
Scope owner: Online/Workshop. No edits to existing offline, UI, art, or campaign files.
No paid services, accounts, deployments, secrets or billing changes authorized here.

## Implemented candidate
- MatchAuthorityV1: trusted-host restore/checkpoint, strict JSON order envelope, 2 authenticated seats supplied by future transport, optimistic revision check, actual BattleSession move/attack/end_turn, bounded inputs, generic receipts, narrow fog-safe roster view. No full save exposed by receipts/views.
- CommunityMapV1: bounded authored JSON, three existing board sizes, 2 seats, official role stats, unique occupancy by domain, terrain painting, map-to-elimination-state adapter, no executable payloads or external assets. Content does not grant ranked eligibility.
- Dedicated Godot 4.3 regression and CI, exact PASS receipt required. Results must be observed for exact head before merge.

## Existing work and non-duplication
Historical draft #370 (13fa82b8) contains MapBlueprintLab and MapScenarioManifest for generated 2/4/6/8-seat geometry. Its files are absent from current main. Preserve it; do not merge its obsolete full branch or declare 4–8 seats playable. Later implement a reviewed conversion for its two-seat geometry into the authored-map contract; reconcile facilities with UrbanEconomy MAX_SITES=16 before expanding.

## Production boundaries
This is in-process authority, not an online server. The seat argument and checkpoint methods are host-only interfaces. Do not expose either to untrusted clients. Before external deployment:
1. Wire local HTTP adapter with authenticated identity mapped server-side to seat; reject unknown match and cross-match access. Add typed player-visible terrain/fog/economy projection; current view only contains roster.
2. Persist authoritative snapshot and revision atomically (compare-and-swap) with request-ID deduplication and response replay, authorization per operation, bounded concurrency/rate limits, logs without private game state. Revision alone prevents duplicate effects but does not return prior receipts.
3. Add remaining approved orders via BattleSession, economy and camps, using strict schemas and engine parity. Define non-leaking error/timing behavior and test negative fog cases; current prototype is not a security certification.
4. Add actual two-client transport/reconnect tests and Android UI. No new balance or rules.
5. Use local development first; evaluate Supabase PostgreSQL/Auth and a provider-independent headless Godot service. Never expose service-role credentials or raw saves; server owns persistence and policy. No cloud billing or signup without user action.
6. Workshop UI uses local versioned map documents, undo/redo, placement and preview. Add approved facilities, weather/biomes, validation and authoring controls before public upload. Community publishing needs server validation, immutable version hashes, verified authorship, quotas, reporting/moderation, safe names, deletion and offline cache. Only curated maps eligible for ranked.
7. Multi-seat core (4/6/8), teams, authoritative visibility and fairness remain separate work. Do not imply support from content geometry alone.

## Resume
Review exact-head workflow, fix any compile or semantic failures, confirm branch diff contains only this scope. Next implementation after passing: complete order schemas and local adapter with two-client reconnect and atomic revision/idempotency store. No merge until validated against current main.
