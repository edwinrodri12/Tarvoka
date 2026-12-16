-- Casual public rooms and quick pairing. Service-only; no production migration.
BEGIN;
CREATE TABLE tarvoka_online.public_tickets (
    id uuid PRIMARY KEY,
    actor uuid NOT NULL,
    template text NOT NULL CHECK (template ~ '^[a-z0-9._-]{1,64}$'),
    ruleset text NOT NULL CHECK (ruleset ~ '^[a-z0-9._-]{1,80}$'),
    mode text NOT NULL CHECK (mode IN ('room','quick')),
    snapshot text,
    digest bytea NOT NULL CHECK (octet_length(digest)=32),
    status text NOT NULL CHECK (status IN ('waiting','matched','cancelled','expired')),
    opponent uuid,
    matched_at timestamptz,
    match_id uuid REFERENCES tarvoka_online.matches(id),
    created_at timestamptz NOT NULL,
    expires_at timestamptz NOT NULL,
    CHECK (expires_at>created_at),
    CHECK ((status='waiting')=(snapshot IS NOT NULL)),
    CHECK (snapshot IS NULL OR octet_length(snapshot) BETWEEN 2 AND 1048576),
    CHECK ((status='matched')=(match_id IS NOT NULL)),
    CHECK ((status='matched')=(opponent IS NOT NULL)),
    CHECK ((status='matched')=(matched_at IS NOT NULL)),
    CHECK (opponent IS NULL OR actor<>opponent)
);
CREATE UNIQUE INDEX public_ticket_waiting_actor ON tarvoka_online.public_tickets(actor) WHERE status='waiting';
CREATE INDEX public_ticket_join_quota ON tarvoka_online.public_tickets(opponent,matched_at) WHERE status='matched' AND mode='room';
CREATE INDEX public_ticket_quota ON tarvoka_online.public_tickets(actor,created_at);
CREATE INDEX public_ticket_pool ON tarvoka_online.public_tickets(ruleset,template,digest,created_at,id) WHERE status='waiting';
CREATE INDEX public_ticket_list ON tarvoka_online.public_tickets(ruleset,id) WHERE status='waiting' AND mode='room';
CREATE INDEX public_ticket_expiry ON tarvoka_online.public_tickets(expires_at) WHERE status='waiting';
ALTER TABLE tarvoka_online.public_tickets ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.public_tickets FROM PUBLIC;

CREATE FUNCTION tarvoka_online.create_public_ticket(
    p_id uuid,p_actor uuid,p_template text,p_ruleset text,p_mode text,p_snapshot text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    entry tarvoka_online.public_tickets%ROWTYPE;
    rival tarvoka_online.public_tickets%ROWTYPE;
    d bytea;
    now_ timestamptz;
    parsed jsonb;
BEGIN
    IF p_id IS NULL OR p_actor IS NULL OR p_template IS NULL OR p_template !~ '^[a-z0-9._-]{1,64}$'
       OR p_ruleset IS NULL OR p_ruleset !~ '^[a-z0-9._-]{1,80}$'
       OR p_mode IS NULL OR p_mode NOT IN ('room','quick')
       OR p_snapshot IS NULL OR octet_length(p_snapshot) NOT BETWEEN 2 AND 1048576 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    BEGIN
        parsed:=p_snapshot::jsonb;
    EXCEPTION WHEN data_exception THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END;
    IF (jsonb_typeof(parsed)='object' AND parsed->'version'='1'::jsonb
        AND parsed->'faction'='0'::jsonb AND parsed->'winner'='-1'::jsonb) IS NOT TRUE THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    d:=sha256(convert_to(p_snapshot,'UTF8'));
    -- Serialize short lobby transactions only, NOT combat. A later sharding
    -- revision must preserve single waiting ticket and idempotency semantics.
    PERFORM pg_advisory_xact_lock(739462,109);
    now_:=clock_timestamp();
    UPDATE tarvoka_online.public_tickets SET status='expired',snapshot=NULL
      WHERE status='waiting' AND expires_at<=now_;
    SELECT * INTO entry FROM tarvoka_online.public_tickets WHERE id=p_id;
    IF FOUND THEN
        IF entry.actor<>p_actor THEN
            RETURN jsonb_build_object('ok',false,'code','unavailable');
        END IF;
        IF entry.template<>p_template OR entry.ruleset<>p_ruleset OR entry.mode<>p_mode OR entry.digest<>d THEN
            RETURN jsonb_build_object('ok',false,'code','room_conflict');
        END IF;
        IF entry.status='matched' THEN
            RETURN jsonb_build_object('ok',true,'code','matched','id',p_id,'match_id',entry.match_id);
        END IF;
        RETURN jsonb_build_object('ok',true,'code',entry.status,'id',p_id);
    END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id=p_id) THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.public_tickets WHERE actor=p_actor AND status='waiting') THEN
        RETURN jsonb_build_object('ok',false,'code','room_conflict');
    END IF;
    IF (SELECT count(*) FROM tarvoka_online.public_tickets WHERE actor=p_actor AND created_at>now_-interval '1 day')>=32 THEN
        RETURN jsonb_build_object('ok',false,'code','room_limit');
    END IF;
    IF p_mode='quick' THEN
        IF (SELECT count(*) FROM tarvoka_online.public_tickets WHERE opponent=p_actor AND mode='room' AND status='matched' AND matched_at>now_-interval '1 day')>=32 THEN
            RETURN jsonb_build_object('ok',false,'code','room_limit');
        END IF;
        SELECT * INTO rival FROM tarvoka_online.public_tickets
         WHERE status='waiting' AND actor<>p_actor AND template=p_template AND ruleset=p_ruleset AND digest=d
         ORDER BY created_at,id LIMIT 1 FOR UPDATE;
        IF FOUND THEN
            INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
              VALUES(rival.id,rival.actor,p_actor,p_ruleset,rival.snapshot)
              ON CONFLICT(id) DO NOTHING;
            IF NOT FOUND THEN
                RETURN jsonb_build_object('ok',false,'code','unavailable');
            END IF;
            UPDATE tarvoka_online.public_tickets SET status='matched',snapshot=NULL,opponent=p_actor,matched_at=now_,match_id=rival.id
              WHERE id=rival.id;
            INSERT INTO tarvoka_online.public_tickets
                (id,actor,template,ruleset,mode,digest,status,opponent,matched_at,match_id,created_at,expires_at)
              VALUES(p_id,p_actor,p_template,p_ruleset,p_mode,d,'matched',rival.actor,now_,rival.id,now_,now_+interval '15 minutes');
            RETURN jsonb_build_object('ok',true,'code','matched','id',p_id,'match_id',rival.id);
        END IF;
    END IF;
    -- Global live queue bound; expiry removes snapshots, not replay tombstones.
    IF (SELECT count(*) FROM tarvoka_online.public_tickets WHERE status='waiting')>=1024
       OR (SELECT coalesce(sum(octet_length(snapshot)),0) FROM tarvoka_online.public_tickets WHERE status='waiting')+octet_length(p_snapshot)>67108864 THEN
        RETURN jsonb_build_object('ok',false,'code','room_limit');
    END IF;
    INSERT INTO tarvoka_online.public_tickets
        (id,actor,template,ruleset,mode,snapshot,digest,status,created_at,expires_at)
      VALUES(p_id,p_actor,p_template,p_ruleset,p_mode,p_snapshot,d,'waiting',now_,now_+interval '15 minutes');
    RETURN jsonb_build_object('ok',true,'code','waiting','id',p_id);
END;
$$;

CREATE FUNCTION tarvoka_online.act_public_ticket(p_id uuid,p_actor uuid,p_ruleset text,p_action text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE entry tarvoka_online.public_tickets%ROWTYPE;
BEGIN
    IF p_id IS NULL OR p_actor IS NULL OR p_ruleset IS NULL
       OR p_action IS NULL OR p_action NOT IN ('status','join','cancel') THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    PERFORM pg_advisory_xact_lock(739462,109);
    SELECT * INTO entry FROM tarvoka_online.public_tickets WHERE id=p_id FOR UPDATE;
    IF NOT FOUND OR entry.ruleset<>p_ruleset THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF p_action='join' THEN
        IF entry.mode<>'room' OR entry.actor=p_actor THEN
            RETURN jsonb_build_object('ok',false,'code','unavailable');
        END IF;
        IF entry.status='matched' AND entry.opponent=p_actor THEN
            RETURN jsonb_build_object('ok',true,'code','matched','id',p_id,'match_id',entry.match_id);
        END IF;
        IF entry.status<>'waiting' OR entry.expires_at<=clock_timestamp() THEN
            RETURN jsonb_build_object('ok',false,'code','unavailable');
        END IF;
        UPDATE tarvoka_online.public_tickets SET status='expired',snapshot=NULL
          WHERE actor=p_actor AND status='waiting' AND expires_at<=clock_timestamp();
        IF EXISTS(SELECT 1 FROM tarvoka_online.public_tickets WHERE actor=p_actor AND status='waiting') THEN
            RETURN jsonb_build_object('ok',false,'code','room_conflict');
        END IF;
        IF (SELECT count(*) FROM tarvoka_online.public_tickets WHERE opponent=p_actor AND mode='room' AND status='matched' AND matched_at>clock_timestamp()-interval '1 day')>=32 THEN
            RETURN jsonb_build_object('ok',false,'code','room_limit');
        END IF;
        INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
          VALUES(p_id,entry.actor,p_actor,entry.ruleset,entry.snapshot) ON CONFLICT(id) DO NOTHING;
        IF NOT FOUND THEN
            RETURN jsonb_build_object('ok',false,'code','unavailable');
        END IF;
        UPDATE tarvoka_online.public_tickets SET status='matched',snapshot=NULL,opponent=p_actor,matched_at=clock_timestamp(),match_id=p_id WHERE id=p_id;
        RETURN jsonb_build_object('ok',true,'code','matched','id',p_id,'match_id',p_id);
    END IF;
    IF entry.actor<>p_actor THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF entry.status='waiting' AND entry.expires_at<=clock_timestamp() THEN
        UPDATE tarvoka_online.public_tickets SET status='expired',snapshot=NULL WHERE id=p_id;
        entry.status:='expired';
    END IF;
    IF p_action='cancel' AND entry.status='waiting' THEN
        UPDATE tarvoka_online.public_tickets SET status='cancelled',snapshot=NULL WHERE id=p_id;
        entry.status:='cancelled';
    END IF;
    IF entry.status='matched' THEN
        RETURN jsonb_build_object('ok',true,'code','matched','id',p_id,'match_id',entry.match_id);
    END IF;
    RETURN jsonb_build_object('ok',true,'code',entry.status,'id',p_id);
END;
$$;

CREATE FUNCTION tarvoka_online.list_public_rooms(p_actor uuid,p_ruleset text,p_after uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    items jsonb;
    cursor_ uuid;
BEGIN
    IF p_actor IS NULL OR p_ruleset IS NULL OR p_ruleset !~ '^[a-z0-9._-]{1,80}$' THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    WITH candidates AS MATERIALIZED (
        SELECT id,template,floor(extract(epoch FROM expires_at))::bigint AS expires
          FROM tarvoka_online.public_tickets
          WHERE ruleset=p_ruleset AND status='waiting' AND mode='room' AND actor<>p_actor
            AND expires_at>statement_timestamp() AND (p_after IS NULL OR id>p_after)
          ORDER BY id LIMIT 33
    ), page AS (SELECT * FROM candidates ORDER BY id LIMIT 32)
    SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'template',template,'expires',expires) ORDER BY id),'[]'::jsonb),
           CASE WHEN (SELECT count(*) FROM candidates)>32 THEN (SELECT id FROM page ORDER BY id DESC LIMIT 1) END
      INTO items,cursor_ FROM page;
    RETURN jsonb_build_object('ok',true,'items',items,'next',cursor_);
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.create_public_ticket(uuid,uuid,text,text,text,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.act_public_ticket(uuid,uuid,text,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.list_public_rooms(uuid,text,uuid) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.public_tickets FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.create_public_ticket(uuid,uuid,text,text,text,text) FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.act_public_ticket(uuid,uuid,text,text) FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.list_public_rooms(uuid,text,uuid) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.create_public_ticket(uuid,uuid,text,text,text,text) TO service_role;
        GRANT EXECUTE ON FUNCTION tarvoka_online.act_public_ticket(uuid,uuid,text,text) TO service_role;
        GRANT EXECUTE ON FUNCTION tarvoka_online.list_public_rooms(uuid,text,uuid) TO service_role;
    END IF;
END;
$$;
COMMIT;
