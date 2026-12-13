-- Provider-independent PostgreSQL persistence candidate (not deployed).
-- A trusted authority worker alone may read/insert matches and submit a
-- candidate calculated by the pinned Godot ruleset. Never expose this schema
-- or this function directly to a game client, including authenticated users.
BEGIN;
CREATE SCHEMA tarvoka_online;
REVOKE ALL ON SCHEMA tarvoka_online FROM PUBLIC;

CREATE TABLE tarvoka_online.matches (
    id uuid PRIMARY KEY,
    seat0 uuid NOT NULL,
    seat1 uuid NOT NULL,
    ruleset text NOT NULL CHECK (ruleset ~ '^[a-z0-9._-]{1,80}$'),
    revision bigint NOT NULL DEFAULT 0 CHECK (revision BETWEEN 0 AND 2147483647),
    snapshot text NOT NULL CHECK (octet_length(snapshot) BETWEEN 2 AND 1048576),
    updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CHECK (seat0 <> seat1),
    CHECK ((
        jsonb_typeof(snapshot::jsonb) = 'object'
        AND snapshot::jsonb->'version' = '1'::jsonb
        AND snapshot::jsonb->'faction' IN ('0'::jsonb, '1'::jsonb)
        AND snapshot::jsonb->'winner' IN ('-1'::jsonb, '0'::jsonb, '1'::jsonb)
    ) IS TRUE)
);

CREATE TABLE tarvoka_online.accepted_orders (
    match_id uuid NOT NULL REFERENCES tarvoka_online.matches(id) ON DELETE CASCADE,
    actor_id uuid NOT NULL,
    request_id uuid NOT NULL,
    body_sha256 text NOT NULL CHECK (body_sha256 ~ '^[0-9a-f]{64}$'),
    base_revision bigint NOT NULL CHECK (base_revision BETWEEN 0 AND 2147483646),
    result_revision bigint NOT NULL CHECK (result_revision = base_revision + 1),
    PRIMARY KEY (match_id, actor_id, request_id),
    UNIQUE (match_id, result_revision)
);

ALTER TABLE tarvoka_online.matches ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.accepted_orders ENABLE ROW LEVEL SECURITY;
-- Deliberately no client policies. The owner executes the private CAS.
REVOKE ALL ON ALL TABLES IN SCHEMA tarvoka_online FROM PUBLIC;

CREATE FUNCTION tarvoka_online.commit_accepted_order(
    p_match uuid, p_actor uuid, p_request uuid, p_digest text,
    p_expected bigint, p_ruleset text, p_candidate text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, tarvoka_online
AS $$
DECLARE
    current_match tarvoka_online.matches%ROWTYPE;
    receipt tarvoka_online.accepted_orders%ROWTYPE;
    candidate_json jsonb;
    actor_seat integer;
BEGIN
    IF p_match IS NULL OR p_actor IS NULL OR p_request IS NULL
       OR p_digest IS NULL OR p_digest !~ '^[0-9a-f]{64}$'
       OR p_expected IS NULL OR p_expected NOT BETWEEN 0 AND 2147483647
       OR p_ruleset IS NULL THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    -- Same row lock serializes concurrent requests for ONE match; different
    -- matches remain independent. Membership is checked before receipts.
    SELECT * INTO current_match FROM tarvoka_online.matches
      WHERE id = p_match FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF p_actor = current_match.seat0 THEN
        actor_seat := 0;
    ELSIF p_actor = current_match.seat1 THEN
        actor_seat := 1;
    ELSE
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF p_ruleset <> current_match.ruleset THEN
        RETURN jsonb_build_object('ok',false,'code','ruleset_mismatch');
    END IF;
    SELECT * INTO receipt FROM tarvoka_online.accepted_orders
      WHERE match_id=p_match AND actor_id=p_actor AND request_id=p_request;
    IF FOUND THEN
        IF receipt.body_sha256 <> p_digest OR receipt.base_revision <> p_expected THEN
            RETURN jsonb_build_object('ok',false,'code','request_id_conflict');
        END IF;
        RETURN jsonb_build_object('ok',true,'code','accepted','revision',receipt.result_revision);
    END IF;
    IF current_match.revision <> p_expected THEN
        RETURN jsonb_build_object('ok',false,'code','stale_revision','revision',current_match.revision);
    END IF;
    IF p_expected = 2147483647
       OR current_match.snapshot::jsonb->'winner' <> '-1'::jsonb
       OR current_match.snapshot::jsonb->'faction' <> to_jsonb(actor_seat) THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',current_match.revision);
    END IF;
    IF p_candidate IS NULL OR octet_length(p_candidate) NOT BETWEEN 2 AND 1048576 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_transition');
    END IF;
    BEGIN
        candidate_json := p_candidate::jsonb;
    EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_transition');
    END;
    IF (jsonb_typeof(candidate_json)='object'
        AND candidate_json->'version'='1'::jsonb
        AND candidate_json->'faction' IN ('0'::jsonb,'1'::jsonb)
        AND candidate_json->'winner' IN ('-1'::jsonb,'0'::jsonb,'1'::jsonb)) IS NOT TRUE THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_transition');
    END IF;
    -- Both changes commit or roll back together. This is storage CAS, NOT
    -- validation of combat semantics; only a trusted worker may call it.
    UPDATE tarvoka_online.matches
       SET revision=p_expected+1, snapshot=p_candidate, updated_at=clock_timestamp()
       WHERE id=p_match;
    INSERT INTO tarvoka_online.accepted_orders
      (match_id,actor_id,request_id,body_sha256,base_revision,result_revision)
      VALUES (p_match,p_actor,p_request,p_digest,p_expected,p_expected+1);
    RETURN jsonb_build_object('ok',true,'code','accepted','revision',p_expected+1);
END;
$$;

REVOKE ALL ON FUNCTION tarvoka_online.commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text) FROM PUBLIC;
-- Supabase roles are optional so the exact same migration can run on plain
-- PostgreSQL. No public schema RPC or client credential is created here.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN
        EXECUTE 'REVOKE ALL ON SCHEMA tarvoka_online FROM anon';
        EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA tarvoka_online FROM anon';
        EXECUTE 'REVOKE ALL ON FUNCTION tarvoka_online.commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text) FROM anon';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN
        EXECUTE 'REVOKE ALL ON SCHEMA tarvoka_online FROM authenticated';
        EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA tarvoka_online FROM authenticated';
        EXECUTE 'REVOKE ALL ON FUNCTION tarvoka_online.commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text) FROM authenticated';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        EXECUTE 'GRANT USAGE ON SCHEMA tarvoka_online TO service_role';
        EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA tarvoka_online FROM service_role';
        EXECUTE 'GRANT SELECT ON tarvoka_online.matches TO service_role';
        EXECUTE 'GRANT INSERT (id,seat0,seat1,ruleset,snapshot) ON tarvoka_online.matches TO service_role';
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text) TO service_role';
    END IF;
END;
$$;
COMMIT;
