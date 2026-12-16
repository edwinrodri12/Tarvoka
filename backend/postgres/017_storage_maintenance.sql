-- Bounded, non-destructive operator maintenance. No task is scheduled.
-- Preserve all replay identifiers, accepted orders, matches and results.
BEGIN;
CREATE INDEX invitations_pending_expiry ON tarvoka_online.invitations(expires_at,id) WHERE status='pending';
CREATE INDEX ranked_waiting_expiry ON tarvoka_online.ranked_tickets(expires_at,id) WHERE status='waiting';

CREATE FUNCTION tarvoka_online.expire_lobby_batch(p_limit integer DEFAULT 128)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE now_ timestamptz:=clock_timestamp();
    invites bigint; public_ bigint; ranked bigint;
    invite_bytes bigint; public_bytes bigint;
BEGIN
    IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 256 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    -- Do not take a global lobby/season lock. Skip rows held by a player
    -- operation; the normal authority path rechecks expiry under its lock.
    WITH picked AS MATERIALIZED (
        SELECT id,octet_length(snapshot) AS bytes FROM tarvoka_online.invitations
          WHERE status='pending' AND expires_at<=now_ ORDER BY expires_at,id LIMIT p_limit
          FOR UPDATE SKIP LOCKED
    ), updated AS (
        UPDATE tarvoka_online.invitations t SET status='expired',snapshot=NULL
          FROM picked p WHERE t.id=p.id RETURNING p.bytes
    )
    SELECT count(*),coalesce(sum(bytes),0) INTO invites,invite_bytes FROM updated;
    WITH picked AS MATERIALIZED (
        SELECT id,octet_length(snapshot) AS bytes FROM tarvoka_online.public_tickets
          WHERE status='waiting' AND expires_at<=now_ ORDER BY expires_at,id LIMIT p_limit
          FOR UPDATE SKIP LOCKED
    ), updated AS (
        UPDATE tarvoka_online.public_tickets t SET status='expired',snapshot=NULL
          FROM picked p WHERE t.id=p.id RETURNING p.bytes
    )
    SELECT count(*),coalesce(sum(bytes),0) INTO public_,public_bytes FROM updated;
    WITH picked AS MATERIALIZED (
        SELECT id FROM tarvoka_online.ranked_tickets
          WHERE status='waiting' AND expires_at<=now_ ORDER BY expires_at,id LIMIT p_limit
          FOR UPDATE SKIP LOCKED
    ), updated AS (
        UPDATE tarvoka_online.ranked_tickets t SET status='expired'
          FROM picked p WHERE t.id=p.id RETURNING t.id
    )
    SELECT count(*) INTO ranked FROM updated;
    -- Logical payload removed, not a promise of immediate disk reclamation.
    RETURN jsonb_build_object('ok',true,'invitations',invites,'public_rooms',public_,'ranked',ranked,
        'payload_bytes_removed',invite_bytes+public_bytes,'batch_limit_per_table',p_limit);
END;
$$;

CREATE FUNCTION tarvoka_online.storage_summary()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT jsonb_build_object('ok',true,
      'tables',coalesce((SELECT jsonb_agg(jsonb_build_object('table',c.relname,'total_bytes',pg_total_relation_size(c.oid),
              'estimated_rows',greatest(0,round(c.reltuples::numeric)::bigint)) ORDER BY c.relname)
          FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='tarvoka_online' AND c.relkind='r'
            AND c.relname IN ('matches','accepted_orders','invitations','public_tickets','lobby_identifiers',
              'match_results','ranked_tickets','ranked_entries','ranked_ledger','match_turn_clocks',
              'ranked_players','ranked_seasons','ranked_templates','player_profiles',
              'workshop_submissions','workshop_ratings','workshop_reports','workshop_rating_totals')),'[]'::jsonb),
      'expired_pending_capped',jsonb_build_object(
          'invitations',(SELECT count(*) FROM (SELECT 1 FROM tarvoka_online.invitations WHERE status='pending' AND expires_at<=statement_timestamp() LIMIT 1025) q),
          'public_rooms',(SELECT count(*) FROM (SELECT 1 FROM tarvoka_online.public_tickets WHERE status='waiting' AND expires_at<=statement_timestamp() LIMIT 1025) q),
          'ranked',(SELECT count(*) FROM (SELECT 1 FROM tarvoka_online.ranked_tickets WHERE status='waiting' AND expires_at<=statement_timestamp() LIMIT 1025) q)),
      'expired_count_cap',1025);
$$;

REVOKE ALL ON FUNCTION tarvoka_online.expire_lobby_batch(integer),tarvoka_online.storage_summary() FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer','tarvoka_online_maintenance'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.expire_lobby_batch(integer),tarvoka_online.storage_summary() FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='tarvoka_online_maintenance') THEN
        REVOKE ALL ON ALL TABLES IN SCHEMA tarvoka_online FROM tarvoka_online_maintenance;
        REVOKE ALL ON ALL FUNCTIONS IN SCHEMA tarvoka_online FROM tarvoka_online_maintenance;
        GRANT USAGE ON SCHEMA tarvoka_online TO tarvoka_online_maintenance;
        GRANT EXECUTE ON FUNCTION tarvoka_online.expire_lobby_batch(integer),tarvoka_online.storage_summary() TO tarvoka_online_maintenance;
    END IF;
END;
$$;
COMMIT;
