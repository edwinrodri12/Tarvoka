-- Private directed invitations. Fresh isolated QA database only.
BEGIN;
CREATE TABLE tarvoka_online.invitations (
    id uuid PRIMARY KEY,
    creator uuid NOT NULL,
    invitee uuid NOT NULL,
    template text NOT NULL CHECK (template ~ '^[a-z0-9._-]{1,64}$'),
    ruleset text NOT NULL CHECK (ruleset ~ '^[a-z0-9._-]{1,80}$'),
    snapshot text,
    snapshot_digest bytea NOT NULL CHECK (octet_length(snapshot_digest)=32),
    status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','joined','cancelled','expired')),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    expires_at timestamptz NOT NULL,
    CHECK (creator<>invitee),
    CHECK (expires_at>created_at),
    CHECK ((status='pending')=(snapshot IS NOT NULL)),
    CHECK (snapshot IS NULL OR octet_length(snapshot) BETWEEN 2 AND 1048576)
);
CREATE INDEX invitations_creator_created ON tarvoka_online.invitations(creator,created_at);
ALTER TABLE tarvoka_online.invitations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.invitations FROM PUBLIC;

CREATE FUNCTION tarvoka_online.create_invitation(
    p_id uuid,p_creator uuid,p_invitee uuid,p_template text,p_ruleset text,p_snapshot text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    entry tarvoka_online.invitations%ROWTYPE;
    digest_ bytea;
    parsed jsonb;
    now_ timestamptz;
BEGIN
    IF p_id IS NULL OR p_creator IS NULL OR p_invitee IS NULL OR p_creator=p_invitee
       OR p_template IS NULL OR p_template !~ '^[a-z0-9._-]{1,64}$'
       OR p_ruleset IS NULL OR p_ruleset !~ '^[a-z0-9._-]{1,80}$'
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
    digest_:=sha256(convert_to(p_snapshot,'UTF8'));
    -- Serialize creators, including simultaneous quota checks.
    PERFORM pg_advisory_xact_lock(hashtextextended(p_creator::text,71783));
    now_:=clock_timestamp();
    -- Release expired snapshot storage when the creator next uses the service.
    -- Keep the ID as a tombstone to prevent a delayed request recreating it.
    UPDATE tarvoka_online.invitations SET status='expired',snapshot=NULL
      WHERE creator=p_creator AND status='pending' AND expires_at<=now_;
    SELECT * INTO entry FROM tarvoka_online.invitations WHERE id=p_id AND creator=p_creator FOR UPDATE;
    IF NOT FOUND THEN
        IF (SELECT count(*) FROM tarvoka_online.invitations
            WHERE creator=p_creator AND created_at>now_-interval '1 day')>=64
           OR (SELECT count(*) FROM tarvoka_online.invitations
            WHERE creator=p_creator AND status='pending' AND expires_at>now_)>=16 THEN
            RETURN jsonb_build_object('ok',false,'code','invitation_limit');
        END IF;
        INSERT INTO tarvoka_online.invitations
            (id,creator,invitee,template,ruleset,snapshot,snapshot_digest,created_at,expires_at)
        VALUES (p_id,p_creator,p_invitee,p_template,p_ruleset,p_snapshot,digest_,now_,now_+interval '1 day')
        ON CONFLICT (id) DO NOTHING;
        SELECT * INTO entry FROM tarvoka_online.invitations WHERE id=p_id AND creator=p_creator FOR UPDATE;
    END IF;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF entry.invitee<>p_invitee OR entry.template<>p_template OR entry.ruleset<>p_ruleset
       OR entry.snapshot_digest<>digest_ THEN
        RETURN jsonb_build_object('ok',false,'code','invitation_conflict');
    END IF;
    IF entry.status='joined' THEN
        RETURN jsonb_build_object('ok',true,'code','joined','invitation_id',p_id,'match_id',p_id);
    END IF;
    IF entry.status<>'pending' OR entry.expires_at<=clock_timestamp() THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    RETURN jsonb_build_object('ok',true,'code','pending','invitation_id',p_id);
END;
$$;

CREATE FUNCTION tarvoka_online.act_invitation(p_id uuid,p_actor uuid,p_action text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE entry tarvoka_online.invitations%ROWTYPE;
BEGIN
    IF p_id IS NULL OR p_actor IS NULL OR p_action IS NULL OR p_action NOT IN ('join','cancel') THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    SELECT * INTO entry FROM tarvoka_online.invitations WHERE id=p_id FOR UPDATE;
    IF NOT FOUND OR (p_action='join' AND entry.invitee<>p_actor)
        OR (p_action='cancel' AND entry.creator<>p_actor) THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF p_action='join' AND entry.status='joined' THEN
        RETURN jsonb_build_object('ok',true,'code','joined','invitation_id',p_id,'match_id',p_id);
    END IF;
    IF p_action='cancel' AND entry.status='cancelled' THEN
        RETURN jsonb_build_object('ok',true,'code','cancelled','invitation_id',p_id);
    END IF;
    IF entry.status='pending' AND entry.expires_at<=clock_timestamp() THEN
        UPDATE tarvoka_online.invitations SET status='expired',snapshot=NULL WHERE id=p_id;
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF entry.status<>'pending' THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF p_action='cancel' THEN
        UPDATE tarvoka_online.invitations SET status='cancelled',snapshot=NULL WHERE id=p_id;
        RETURN jsonb_build_object('ok',true,'code','cancelled','invitation_id',p_id);
    END IF;
    -- Match creation and consumed invitation commit together. Never reuse
    -- an independently created match with the same ID.
    INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
      VALUES(p_id,entry.creator,entry.invitee,entry.ruleset,entry.snapshot)
      ON CONFLICT(id) DO NOTHING;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    UPDATE tarvoka_online.invitations SET status='joined',snapshot=NULL WHERE id=p_id;
    RETURN jsonb_build_object('ok',true,'code','joined','invitation_id',p_id,'match_id',p_id);
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.create_invitation(uuid,uuid,uuid,text,text,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.act_invitation(uuid,uuid,text) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.invitations FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.create_invitation(uuid,uuid,uuid,text,text,text) FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.act_invitation(uuid,uuid,text) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.create_invitation(uuid,uuid,uuid,text,text,text) TO service_role';
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.act_invitation(uuid,uuid,text) TO service_role';
    END IF;
END;
$$;
COMMIT;
