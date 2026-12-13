-- Trusted-worker preflight: read a consistent snapshot/receipt BEFORE invoking
-- Godot. A successful preflight is not a reservation; final CAS remains mandatory.
BEGIN;

CREATE FUNCTION tarvoka_online.prepare_order(
    p_match uuid, p_actor uuid, p_request uuid, p_digest text,
    p_expected bigint, p_ruleset text
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, tarvoka_online
AS $$
DECLARE
    row_ record;
BEGIN
    IF p_match IS NULL OR p_actor IS NULL OR p_request IS NULL
       OR p_digest IS NULL OR p_digest !~ '^[0-9a-f]{64}$'
       OR p_expected IS NULL OR p_expected NOT BETWEEN 0 AND 2147483647
       OR p_ruleset IS NULL THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    -- Single statement, one MVCC snapshot for match and accepted receipt.
    SELECT m.revision,m.ruleset,m.snapshot,
           CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END AS seat,
           o.body_sha256,o.base_revision,o.result_revision
      INTO row_
      FROM tarvoka_online.matches m
      LEFT JOIN tarvoka_online.accepted_orders o
        ON o.match_id=m.id AND o.actor_id=p_actor AND o.request_id=p_request
     WHERE m.id=p_match AND p_actor IN (m.seat0,m.seat1);
    IF NOT FOUND THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF row_.ruleset <> p_ruleset THEN
        RETURN jsonb_build_object('ok',false,'code','ruleset_mismatch');
    END IF;
    IF row_.result_revision IS NOT NULL THEN
        IF row_.body_sha256 <> p_digest OR row_.base_revision <> p_expected THEN
            RETURN jsonb_build_object('ok',false,'code','request_id_conflict');
        END IF;
        RETURN jsonb_build_object('ok',true,'code','accepted','revision',row_.result_revision);
    END IF;
    IF row_.revision <> p_expected THEN
        RETURN jsonb_build_object('ok',false,'code','stale_revision','revision',row_.revision);
    END IF;
    IF p_expected=2147483647
       OR row_.snapshot::jsonb->'winner' <> '-1'::jsonb
       OR row_.snapshot::jsonb->'faction' <> to_jsonb(row_.seat) THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',row_.revision);
    END IF;
    -- INTERNAL result only. The HTTP/Android client MUST NOT receive this.
    RETURN jsonb_build_object('ok',true,'code','ready','revision',row_.revision,
        'seat',row_.seat,'snapshot',row_.snapshot);
END;
$$;

CREATE FUNCTION tarvoka_online.load_match_for_actor(p_match uuid,p_actor uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, tarvoka_online
AS $$
    SELECT coalesce((
        SELECT jsonb_build_object('ok',true,'code','ready','revision',m.revision,
            'ruleset',m.ruleset,'seat',CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END,
            'snapshot',m.snapshot)
        FROM tarvoka_online.matches m
        WHERE m.id=p_match AND p_actor IN (m.seat0,m.seat1)
    ),jsonb_build_object('ok',false,'code','unavailable'));
$$;

REVOKE ALL ON FUNCTION tarvoka_online.prepare_order(uuid,uuid,uuid,text,bigint,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.load_match_for_actor(uuid,uuid) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.prepare_order(uuid,uuid,uuid,text,bigint,text) FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.load_match_for_actor(uuid,uuid) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        EXECUTE 'REVOKE SELECT ON tarvoka_online.matches FROM service_role';
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.prepare_order(uuid,uuid,uuid,text,bigint,text) TO service_role';
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.load_match_for_actor(uuid,uuid) TO service_role';
    END IF;
END;
$$;
COMMIT;
