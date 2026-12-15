-- Private Workshop moderation. Trusted service writes validated maps; separate
-- reviewer authority decides visibility. No production roles are provisioned here.
BEGIN;
CREATE TABLE tarvoka_online.workshop_submissions (
    id uuid PRIMARY KEY,
    creator uuid NOT NULL,
    ruleset text NOT NULL CHECK (ruleset ~ '^[a-z0-9._-]{1,80}$'),
    digest text COLLATE "C" NOT NULL CHECK (digest ~ '^[0-9a-f]{64}$'),
    title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 80),
    width integer NOT NULL,
    height integer NOT NULL,
    document text,
    status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','withdrawn','revoked')),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    reviewed_at timestamptz,
    UNIQUE (creator,ruleset,digest),
    CHECK ((width,height) IN ((10,8),(24,18),(40,30))),
    CHECK ((status IN ('pending','approved'))=(document IS NOT NULL)),
    CHECK (document IS NULL OR (octet_length(document) BETWEEN 2 AND 65536
        AND encode(sha256(convert_to(document,'UTF8')),'hex')=digest))
);
CREATE INDEX workshop_creator_created ON tarvoka_online.workshop_submissions(creator,created_at);
CREATE INDEX workshop_pending_id ON tarvoka_online.workshop_submissions(id) WHERE status='pending';
CREATE INDEX workshop_approved_ruleset_id ON tarvoka_online.workshop_submissions(ruleset,id) WHERE status='approved';
ALTER TABLE tarvoka_online.workshop_submissions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.workshop_submissions FROM PUBLIC;

CREATE FUNCTION tarvoka_online.submit_workshop_map(p_id uuid,p_creator uuid,p_ruleset text,p_digest text,p_document text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE row_ tarvoka_online.workshop_submissions%ROWTYPE;
    parsed jsonb; w integer; h integer;
BEGIN
    IF p_id IS NULL OR p_creator IS NULL OR p_ruleset IS NULL OR p_ruleset !~ '^[a-z0-9._-]{1,80}$'
       OR p_digest IS NULL OR p_digest COLLATE "C" !~ '^[0-9a-f]{64}$'
       OR p_document IS NULL OR octet_length(p_document) NOT BETWEEN 2 AND 65536
       OR encode(sha256(convert_to(p_document,'UTF8')),'hex')<>p_digest THEN
        RETURN '{"ok":false,"code":"invalid_map"}'::jsonb;
    END IF;
    -- Database checks integrity and metadata; the trusted service must have
    -- validated the complete document against the pinned Godot ruleset.
    BEGIN
        parsed:=p_document::jsonb;
        IF (jsonb_typeof(parsed)='object' AND parsed->'schema_version'='1'::jsonb
            AND parsed->'player_count'='2'::jsonb AND jsonb_typeof(parsed->'title')='string'
            AND char_length(parsed->>'title') BETWEEN 1 AND 80 AND btrim(parsed->>'title')<>''
            AND jsonb_typeof(parsed->'fog')='boolean' AND jsonb_typeof(parsed->'units')='array'
            AND jsonb_typeof(parsed->'terrain')='array') IS NOT TRUE THEN
            RETURN '{"ok":false,"code":"invalid_map"}'::jsonb;
        END IF;
        h:=jsonb_array_length(parsed->'terrain');
        w:=jsonb_array_length(parsed->'terrain'->0);
        IF ((w,h) IN ((10,8),(24,18),(40,30))) IS NOT TRUE THEN
            RETURN '{"ok":false,"code":"invalid_map"}'::jsonb;
        END IF;
    EXCEPTION WHEN data_exception THEN
        RETURN '{"ok":false,"code":"invalid_map"}'::jsonb;
    END;
    PERFORM pg_advisory_xact_lock(hashtextextended(p_creator::text,77306));
    SELECT * INTO row_ FROM tarvoka_online.workshop_submissions WHERE id=p_id AND creator=p_creator;
    IF FOUND THEN
        IF row_.ruleset<>p_ruleset OR row_.digest<>p_digest THEN
            RETURN '{"ok":false,"code":"submission_conflict"}'::jsonb;
        END IF;
    ELSE
        SELECT * INTO row_ FROM tarvoka_online.workshop_submissions
          WHERE creator=p_creator AND ruleset=p_ruleset AND digest=p_digest;
        IF NOT FOUND THEN
            IF (SELECT count(*) FROM tarvoka_online.workshop_submissions WHERE creator=p_creator AND status='pending')>=8
              OR (SELECT count(*) FROM tarvoka_online.workshop_submissions WHERE creator=p_creator AND status IN ('pending','approved'))>=128
              OR (SELECT count(*) FROM tarvoka_online.workshop_submissions WHERE creator=p_creator AND created_at>clock_timestamp()-interval '1 day')>=16 THEN
                RETURN '{"ok":false,"code":"submission_limit"}'::jsonb;
            END IF;
            INSERT INTO tarvoka_online.workshop_submissions(id,creator,ruleset,digest,title,width,height,document)
                VALUES(p_id,p_creator,p_ruleset,p_digest,parsed->>'title',w,h,p_document)
                ON CONFLICT DO NOTHING;
            SELECT * INTO row_ FROM tarvoka_online.workshop_submissions
              WHERE creator=p_creator AND ruleset=p_ruleset AND digest=p_digest;
        END IF;
    END IF;
    IF NOT FOUND THEN RETURN '{"ok":false,"code":"unavailable"}'::jsonb; END IF;
    RETURN jsonb_build_object('ok',true,'id',row_.id,'status',row_.status,'map_id',row_.digest);
END;
$$;

CREATE FUNCTION tarvoka_online.get_workshop_submission(p_actor uuid,p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'id',id,'status',status,'map_id',digest)
      FROM tarvoka_online.workshop_submissions WHERE id=p_id AND creator=p_actor),
      '{"ok":false,"code":"unavailable"}'::jsonb);
$$;

CREATE FUNCTION tarvoka_online.withdraw_workshop_map(p_actor uuid,p_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE row_ tarvoka_online.workshop_submissions%ROWTYPE;
BEGIN
    SELECT * INTO row_ FROM tarvoka_online.workshop_submissions WHERE id=p_id AND creator=p_actor FOR UPDATE;
    IF NOT FOUND OR row_.status NOT IN ('pending','approved','withdrawn') THEN
        RETURN '{"ok":false,"code":"unavailable"}'::jsonb;
    END IF;
    UPDATE tarvoka_online.workshop_submissions SET status='withdrawn',document=NULL WHERE id=p_id;
    RETURN jsonb_build_object('ok',true,'id',p_id,'status','withdrawn','map_id',row_.digest);
END;
$$;

CREATE FUNCTION tarvoka_online.review_workshop_map(p_id uuid,p_action text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE row_ tarvoka_online.workshop_submissions%ROWTYPE; target_ text;
BEGIN
    SELECT * INTO row_ FROM tarvoka_online.workshop_submissions WHERE id=p_id FOR UPDATE;
    IF NOT FOUND OR p_action IS NULL OR p_action NOT IN ('approve','reject','revoke') THEN
        RETURN '{"ok":false,"code":"unavailable"}'::jsonb;
    END IF;
    target_:=CASE p_action WHEN 'approve' THEN 'approved' WHEN 'reject' THEN 'rejected' ELSE 'revoked' END;
    IF row_.status<>target_ THEN
        IF NOT ((row_.status='pending' AND p_action IN ('approve','reject')) OR (row_.status='approved' AND p_action='revoke')) THEN
            RETURN '{"ok":false,"code":"unavailable"}'::jsonb;
        END IF;
        UPDATE tarvoka_online.workshop_submissions SET status=target_,reviewed_at=clock_timestamp(),
            document=CASE WHEN target_='approved' THEN document ELSE NULL END WHERE id=p_id;
    END IF;
    RETURN jsonb_build_object('ok',true,'id',p_id,'status',target_,'map_id',row_.digest);
END;
$$;

-- Only approved metadata and immutable document; no private author UUID.
CREATE FUNCTION tarvoka_online.list_workshop_maps(p_ruleset text,p_after uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    WITH selected AS (
        SELECT id,digest,title,width,height FROM tarvoka_online.workshop_submissions
        WHERE status='approved' AND ruleset=p_ruleset AND (p_after IS NULL OR id>p_after)
        ORDER BY id LIMIT 17
    ), numbered AS (SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected)
    SELECT jsonb_build_object('ok',true,'items',coalesce(jsonb_agg(jsonb_build_object(
        'id',id,'map_id',digest,'title',title,'width',width,'height',height) ORDER BY id)
        FILTER (WHERE n<=16),'[]'::jsonb),'next',CASE WHEN count(*)>16 THEN max(id::text COLLATE "C") FILTER (WHERE n<=16) ELSE NULL END)
    FROM numbered;
$$;

CREATE FUNCTION tarvoka_online.download_workshop_map(p_ruleset text,p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'id',id,'map_id',digest,'document',document)
      FROM tarvoka_online.workshop_submissions WHERE status='approved' AND ruleset=p_ruleset AND id=p_id),
      '{"ok":false,"code":"unavailable"}'::jsonb);
$$;

-- Reviewer-only queue; metadata does not expose account identifiers.
CREATE FUNCTION tarvoka_online.list_workshop_review(p_after uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    WITH selected AS (
        SELECT id,digest,title,width,height,ruleset FROM tarvoka_online.workshop_submissions
        WHERE status='pending' AND (p_after IS NULL OR id>p_after) ORDER BY id LIMIT 17
    ), numbered AS (SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected)
    SELECT jsonb_build_object('ok',true,'items',coalesce(jsonb_agg(jsonb_build_object(
        'id',id,'map_id',digest,'title',title,'width',width,'height',height,'ruleset',ruleset) ORDER BY id)
        FILTER (WHERE n<=16),'[]'::jsonb),'next',CASE WHEN count(*)>16 THEN max(id::text COLLATE "C") FILTER (WHERE n<=16) ELSE NULL END)
    FROM numbered;
$$;

-- Review queue is intentionally private and only accessible to reviewer role.
CREATE FUNCTION tarvoka_online.inspect_workshop_map(p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'id',id,'map_id',digest,'ruleset',ruleset,'document',document,'status',status)
      FROM tarvoka_online.workshop_submissions WHERE id=p_id AND status IN ('pending','approved')),
      '{"ok":false,"code":"unavailable"}'::jsonb);
$$;

DO $$
DECLARE role_ text; signature_ text;
    ordinary text[]:=ARRAY['submit_workshop_map(uuid,uuid,text,text,text)','get_workshop_submission(uuid,uuid)',
      'withdraw_workshop_map(uuid,uuid)','list_workshop_maps(text,uuid)','download_workshop_map(text,uuid)'];
    review_ text[]:=ARRAY['review_workshop_map(uuid,text)','inspect_workshop_map(uuid)','list_workshop_review(uuid)'];
BEGIN
    FOREACH signature_ IN ARRAY ordinary||review_ LOOP
        EXECUTE 'REVOKE ALL ON FUNCTION tarvoka_online.'||signature_||' FROM PUBLIC';
        FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
            IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
                EXECUTE format('REVOKE ALL ON tarvoka_online.workshop_submissions FROM %I',role_);
                EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.%s FROM %I',signature_,role_);
            END IF;
        END LOOP;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        FOREACH signature_ IN ARRAY ordinary LOOP
            EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.'||signature_||' TO service_role';
        END LOOP;
    END IF;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='tarvoka_workshop_reviewer') THEN
        EXECUTE 'GRANT USAGE ON SCHEMA tarvoka_online TO tarvoka_workshop_reviewer';
        FOREACH signature_ IN ARRAY review_ LOOP
            EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.'||signature_||' TO tarvoka_workshop_reviewer';
        END LOOP;
    END IF;
END;
$$;
COMMIT;
