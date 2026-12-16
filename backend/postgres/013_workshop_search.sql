-- Authenticated Workshop metadata search; no direct table access or moderation bypass.
BEGIN;
CREATE INDEX workshop_approved_ruleset_width_id ON tarvoka_online.workshop_submissions(ruleset,width,id)
    WHERE status='approved';

CREATE FUNCTION tarvoka_online.search_workshop_maps(p_ruleset text,p_query text,p_width integer,p_after uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE result_ jsonb;
BEGIN
    IF p_ruleset IS NULL OR p_ruleset !~ '^[a-z0-9._-]{1,80}$'
       OR p_query IS NULL OR char_length(p_query)>80 OR octet_length(p_query)>320
       OR p_query<>btrim(p_query) OR p_query ~ '[[:cntrl:]]'
       OR p_width IS NULL OR p_width NOT IN (0,10,24,40)
       OR (char_length(p_query)=1) THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    -- strpos treats '%' and '_' literally, not as wildcard operators.
    WITH selected AS (
        SELECT id,digest,title,width,height FROM tarvoka_online.workshop_submissions
          WHERE status='approved' AND ruleset=p_ruleset AND (p_after IS NULL OR id>p_after)
            AND (p_width=0 OR width=p_width)
            AND (p_query='' OR strpos(lower(title),lower(p_query))>0)
          ORDER BY id LIMIT 17
    ), numbered AS (SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected)
    SELECT jsonb_build_object('ok',true,'items',coalesce(jsonb_agg(jsonb_build_object(
        'id',id,'map_id',digest,'title',title,'width',width,'height',height) ORDER BY id)
        FILTER (WHERE n<=16),'[]'::jsonb),'next',CASE WHEN count(*)>16 THEN max(id::text COLLATE "C") FILTER (WHERE n<=16) ELSE NULL END)
    INTO result_ FROM numbered;
    RETURN result_;
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.search_workshop_maps(text,text,integer,uuid) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.search_workshop_maps(text,text,integer,uuid) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.search_workshop_maps(text,text,integer,uuid) TO service_role;
    END IF;
END;
$$;
COMMIT;
