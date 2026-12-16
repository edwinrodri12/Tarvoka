-- Recovery and cross-lobby ID isolation. Apply after 009 in isolated QA.
BEGIN;
CREATE TABLE tarvoka_online.lobby_identifiers (
    id uuid PRIMARY KEY,
    kind text NOT NULL CHECK (kind IN ('invitation','public'))
);
ALTER TABLE tarvoka_online.lobby_identifiers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.lobby_identifiers FROM PUBLIC;
-- Deliberately fail migration if existing namespaces already overlap.
LOCK TABLE tarvoka_online.invitations, tarvoka_online.public_tickets IN SHARE ROW EXCLUSIVE MODE;
INSERT INTO tarvoka_online.lobby_identifiers SELECT id,'invitation' FROM tarvoka_online.invitations;
INSERT INTO tarvoka_online.lobby_identifiers SELECT id,'public' FROM tarvoka_online.public_tickets;

CREATE FUNCTION tarvoka_online.reserve_lobby_id()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    wanted text;
    actual text;
BEGIN
    wanted:=CASE TG_TABLE_NAME WHEN 'invitations' THEN 'invitation' WHEN 'public_tickets' THEN 'public' END;
    IF wanted IS NULL THEN RAISE EXCEPTION 'unexpected lobby table'; END IF;
    INSERT INTO tarvoka_online.lobby_identifiers(id,kind) VALUES(NEW.id,wanted)
      ON CONFLICT(id) DO NOTHING;
    SELECT kind INTO actual FROM tarvoka_online.lobby_identifiers WHERE id=NEW.id;
    IF actual IS DISTINCT FROM wanted THEN
        RAISE EXCEPTION 'lobby identifier unavailable' USING ERRCODE='23505';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER invitation_id_namespace BEFORE INSERT ON tarvoka_online.invitations
    FOR EACH ROW EXECUTE FUNCTION tarvoka_online.reserve_lobby_id();
CREATE TRIGGER public_id_namespace BEFORE INSERT ON tarvoka_online.public_tickets
    FOR EACH ROW EXECUTE FUNCTION tarvoka_online.reserve_lobby_id();
REVOKE ALL ON FUNCTION tarvoka_online.reserve_lobby_id() FROM PUBLIC;

CREATE FUNCTION tarvoka_online.recover_public_ticket(p_actor uuid,p_ruleset text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE ticket jsonb;
BEGIN
    IF p_actor IS NULL OR p_ruleset IS NULL OR p_ruleset !~ '^[a-z0-9._-]{1,80}$' THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    -- Same lock as creation/pairing. This observes committed state without
    -- generating another ticket or trusting a device-provided identity.
    PERFORM pg_advisory_xact_lock(739462,109);
    UPDATE tarvoka_online.public_tickets SET status='expired',snapshot=NULL
      WHERE actor=p_actor AND status='waiting' AND expires_at<=clock_timestamp();
    SELECT jsonb_build_object('id',id,'template',template,'mode',mode) INTO ticket
      FROM tarvoka_online.public_tickets
      WHERE actor=p_actor AND ruleset=p_ruleset AND status='waiting';
    RETURN jsonb_build_object('ok',true,'ticket',ticket);
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.recover_public_ticket(uuid,text) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.lobby_identifiers FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.reserve_lobby_id() FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.recover_public_ticket(uuid,text) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.recover_public_ticket(uuid,text) TO service_role;
    END IF;
END;
$$;
COMMIT;
