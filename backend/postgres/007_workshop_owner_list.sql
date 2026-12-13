-- Owner-only submission metadata pages, including terminal moderation states.
BEGIN;
CREATE INDEX workshop_creator_ruleset_id ON tarvoka_online.workshop_submissions(creator,ruleset,id);
CREATE FUNCTION tarvoka_online.list_own_workshop_submissions(p_actor uuid,p_ruleset text,p_after uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    WITH selected AS (
        SELECT id,digest,title,width,height,status FROM tarvoka_online.workshop_submissions
        WHERE creator=p_actor AND ruleset=p_ruleset AND (p_after IS NULL OR id>p_after)
        ORDER BY id LIMIT 17
    ), numbered AS (SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected)
    SELECT jsonb_build_object('ok',true,'items',coalesce(jsonb_agg(jsonb_build_object(
        'id',id,'map_id',digest,'title',title,'width',width,'height',height,'status',status) ORDER BY id)
        FILTER (WHERE n<=16),'[]'::jsonb),'next',CASE WHEN count(*)>16 THEN max(id::text COLLATE "C") FILTER (WHERE n<=16) ELSE NULL END)
    FROM numbered;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.list_own_workshop_submissions(uuid,text,uuid) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.list_own_workshop_submissions(uuid,text,uuid) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.list_own_workshop_submissions(uuid,text,uuid) TO service_role';
    END IF;
END;
$$;
COMMIT;
