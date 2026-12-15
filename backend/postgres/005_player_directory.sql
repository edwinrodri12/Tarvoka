-- Opt-in player directory. Trusted verified actor only; no provider emails.
BEGIN;
CREATE TABLE tarvoka_online.player_profiles (
    actor uuid PRIMARY KEY,
    handle text COLLATE "C" NOT NULL UNIQUE CHECK (handle ~ '^[a-z][a-z0-9_]{2,23}$'),
    discoverable boolean NOT NULL DEFAULT false
);
ALTER TABLE tarvoka_online.player_profiles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.player_profiles FROM PUBLIC;

CREATE FUNCTION tarvoka_online.get_profile(p_actor uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'handle',handle,'discoverable',discoverable)
        FROM tarvoka_online.player_profiles WHERE actor=p_actor),
        '{"ok":false,"code":"unavailable"}'::jsonb);
$$;

CREATE FUNCTION tarvoka_online.register_profile(p_actor uuid,p_handle text,p_discoverable boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE row_ tarvoka_online.player_profiles%ROWTYPE;
BEGIN
    IF p_actor IS NULL OR p_handle IS NULL OR p_handle COLLATE "C" !~ '^[a-z][a-z0-9_]{2,23}$'
       OR p_discoverable IS NULL THEN
        RETURN '{"ok":false,"code":"invalid_request"}'::jsonb;
    END IF;
    -- Only one actor can own a handle. Actor-specific updates preserve the
    -- original handle; repeating the same request is harmless.
    INSERT INTO tarvoka_online.player_profiles(actor,handle,discoverable)
      VALUES(p_actor,p_handle,p_discoverable) ON CONFLICT DO NOTHING;
    SELECT * INTO row_ FROM tarvoka_online.player_profiles WHERE actor=p_actor FOR UPDATE;
    IF NOT FOUND THEN
        RETURN '{"ok":false,"code":"handle_taken"}'::jsonb;
    END IF;
    IF row_.handle<>p_handle THEN
        RETURN '{"ok":false,"code":"handle_immutable"}'::jsonb;
    END IF;
    IF row_.discoverable IS DISTINCT FROM p_discoverable THEN
        UPDATE tarvoka_online.player_profiles SET discoverable=p_discoverable WHERE actor=p_actor;
    END IF;
    RETURN jsonb_build_object('ok',true,'handle',row_.handle,'discoverable',p_discoverable);
END;
$$;

CREATE FUNCTION tarvoka_online.lookup_profile(p_actor uuid,p_handle text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'player_id',actor,'handle',handle)
        FROM tarvoka_online.player_profiles
        WHERE p_actor IS NOT NULL AND actor<>p_actor AND discoverable
          AND handle=p_handle COLLATE "C"
          AND EXISTS(SELECT 1 FROM tarvoka_online.player_profiles WHERE actor=p_actor)),
        '{"ok":false,"code":"unavailable"}'::jsonb);
$$;
REVOKE ALL ON FUNCTION tarvoka_online.get_profile(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.register_profile(uuid,text,boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.lookup_profile(uuid,text) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.player_profiles FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.get_profile(uuid) FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.register_profile(uuid,text,boolean) FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.lookup_profile(uuid,text) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.get_profile(uuid) TO service_role';
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.register_profile(uuid,text,boolean) TO service_role';
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.lookup_profile(uuid,text) TO service_role';
    END IF;
END;
$$;
COMMIT;
