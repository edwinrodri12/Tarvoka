-- Surrender is an online terminal event, not a fabricated combat snapshot.
-- Existing offline SaveCodec invariants remain unchanged.
BEGIN;
ALTER TABLE tarvoka_online.matches ADD COLUMN resigned_seat smallint
    CHECK (resigned_seat IN (0,1));
ALTER TABLE tarvoka_online.matches ADD CONSTRAINT resignation_requires_live_snapshot
    CHECK (resigned_seat IS NULL OR (revision>0 AND snapshot::jsonb->'winner'='-1'::jsonb));

CREATE OR REPLACE FUNCTION tarvoka_online.commit_accepted_order(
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
    IF current_match.resigned_seat IS NOT NULL OR p_expected = 2147483647
       OR current_match.snapshot::jsonb->'winner' <> '-1'::jsonb
       OR current_match.snapshot::jsonb->'faction' <> to_jsonb(actor_seat) THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',current_match.revision);
    END IF;
    IF p_candidate IS NULL OR octet_length(p_candidate) NOT BETWEEN 2 AND 1048576 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_transition');
    END IF;
    BEGIN
        candidate_json := p_candidate::jsonb;
    EXCEPTION WHEN data_exception THEN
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

CREATE OR REPLACE FUNCTION tarvoka_online.prepare_order(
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
    SELECT m.revision,m.ruleset,m.snapshot,m.resigned_seat,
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
    IF row_.resigned_seat IS NOT NULL OR p_expected=2147483647
       OR row_.snapshot::jsonb->'winner' <> '-1'::jsonb
       OR row_.snapshot::jsonb->'faction' <> to_jsonb(row_.seat) THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',row_.revision);
    END IF;
    -- INTERNAL result only. The HTTP/Android client MUST NOT receive this.
    RETURN jsonb_build_object('ok',true,'code','ready','revision',row_.revision,
        'seat',row_.seat,'snapshot',row_.snapshot);
END;
$$;

CREATE OR REPLACE FUNCTION tarvoka_online.load_match_for_actor(p_match uuid,p_actor uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, tarvoka_online
AS $$
    SELECT coalesce((
        SELECT jsonb_build_object('ok',true,'code','ready','revision',m.revision,
            'ruleset',m.ruleset,'seat',CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END,
            'snapshot',m.snapshot) || CASE WHEN m.resigned_seat IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('resigned_seat',m.resigned_seat) END
        FROM tarvoka_online.matches m
        WHERE m.id=p_match AND p_actor IN (m.seat0,m.seat1)
    ),jsonb_build_object('ok',false,'code','unavailable'));
$$;

CREATE OR REPLACE FUNCTION tarvoka_online.list_inbox(p_actor uuid,p_kind text,p_after uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE result_ jsonb;
BEGIN
    IF p_actor IS NULL OR p_kind IS NULL OR p_kind NOT IN ('matches','invitations') THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    IF p_kind='matches' THEN
        WITH selected AS (
            (SELECT id,seat1 AS opponent,ruleset,revision,0 AS seat,snapshot,resigned_seat
              FROM tarvoka_online.matches WHERE seat0=p_actor AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            UNION ALL
            (SELECT id,seat0 AS opponent,ruleset,revision,1 AS seat,snapshot,resigned_seat
              FROM tarvoka_online.matches WHERE seat1=p_actor AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            ORDER BY id LIMIT 33
        ), numbered AS (
            SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected
        )
        SELECT jsonb_build_object(
            'ok',true,
            'items',coalesce(jsonb_agg(jsonb_build_object('id',id,'opponent',opponent,'ruleset',ruleset,
                'revision',revision,'seat',seat,'active_seat',CASE WHEN snapshot::jsonb->'faction'='0'::jsonb THEN 0 ELSE 1 END,
                'winner',CASE WHEN resigned_seat IS NOT NULL THEN 1-resigned_seat WHEN snapshot::jsonb->'winner'='-1'::jsonb THEN -1
                    WHEN snapshot::jsonb->'winner'='0'::jsonb THEN 0 ELSE 1 END) ORDER BY id) FILTER (WHERE n<=32),'[]'::jsonb),
            'next',CASE WHEN count(*)>32 THEN max(id::text COLLATE "C") FILTER (WHERE n<=32) ELSE NULL END)
          INTO result_ FROM numbered;
    ELSE
        WITH selected AS (
            (SELECT id,invitee AS opponent,ruleset,template,expires_at,'outgoing' AS direction
              FROM tarvoka_online.invitations WHERE creator=p_actor AND status='pending'
              AND expires_at>statement_timestamp() AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            UNION ALL
            (SELECT id,creator AS opponent,ruleset,template,expires_at,'incoming' AS direction
              FROM tarvoka_online.invitations WHERE invitee=p_actor AND status='pending'
              AND expires_at>statement_timestamp() AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            ORDER BY id LIMIT 33
        ), numbered AS (
            SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected
        )
        SELECT jsonb_build_object('ok',true,
            'items',coalesce(jsonb_agg(jsonb_build_object('id',id,'opponent',opponent,'ruleset',ruleset,
                'template',template,'direction',direction,'expires_epoch',floor(extract(epoch FROM expires_at))::bigint)
                ORDER BY id) FILTER (WHERE n<=32),'[]'::jsonb),
            'next',CASE WHEN count(*)>32 THEN max(id::text COLLATE "C") FILTER (WHERE n<=32) ELSE NULL END)
          INTO result_ FROM numbered;
    END IF;
    RETURN result_;
END;
$$;

CREATE FUNCTION tarvoka_online.surrender_match(
    p_match uuid,p_actor uuid,p_request uuid,p_digest text,p_expected bigint,p_ruleset text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    m tarvoka_online.matches%ROWTYPE;
    receipt tarvoka_online.accepted_orders%ROWTYPE;
    seat_ smallint;
BEGIN
    IF p_match IS NULL OR p_actor IS NULL OR p_request IS NULL OR p_digest IS NULL
       OR p_digest !~ '^[0-9a-f]{64}$' OR p_expected IS NULL
       OR p_expected NOT BETWEEN 0 AND 2147483647 OR p_ruleset IS NULL THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    SELECT * INTO m FROM tarvoka_online.matches WHERE id=p_match FOR UPDATE;
    IF NOT FOUND OR p_actor NOT IN (m.seat0,m.seat1) THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF m.ruleset<>p_ruleset THEN
        RETURN jsonb_build_object('ok',false,'code','ruleset_mismatch');
    END IF;
    SELECT * INTO receipt FROM tarvoka_online.accepted_orders
      WHERE match_id=p_match AND actor_id=p_actor AND request_id=p_request;
    IF FOUND THEN
        IF receipt.body_sha256<>p_digest OR receipt.base_revision<>p_expected THEN
            RETURN jsonb_build_object('ok',false,'code','request_id_conflict');
        END IF;
        RETURN jsonb_build_object('ok',true,'code','accepted','revision',receipt.result_revision);
    END IF;
    IF m.revision<>p_expected THEN
        RETURN jsonb_build_object('ok',false,'code','stale_revision','revision',m.revision);
    END IF;
    IF m.resigned_seat IS NOT NULL OR m.snapshot::jsonb->'winner'<>'-1'::jsonb OR m.revision=2147483647 THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',m.revision);
    END IF;
    -- Unlike a tactical order, either authenticated participant may resign.
    seat_:=CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END;
    UPDATE tarvoka_online.matches SET resigned_seat=seat_,revision=p_expected+1,updated_at=clock_timestamp()
      WHERE id=p_match;
    INSERT INTO tarvoka_online.accepted_orders(match_id,actor_id,request_id,body_sha256,base_revision,result_revision)
      VALUES(p_match,p_actor,p_request,p_digest,p_expected,p_expected+1);
    RETURN jsonb_build_object('ok',true,'code','accepted','revision',p_expected+1);
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.surrender_match(uuid,uuid,uuid,text,bigint,text) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.surrender_match(uuid,uuid,uuid,text,bigint,text) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.surrender_match(uuid,uuid,uuid,text,bigint,text) TO service_role;
    END IF;
END;
$$;
COMMIT;
