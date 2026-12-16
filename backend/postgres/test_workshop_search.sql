-- Metadata-only fixtures in isolated QA; native approval is tested separately.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_function_privilege('anon','tarvoka_online.search_workshop_maps(text,text,integer,uuid)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.search_workshop_maps(text,text,integer,uuid)','EXECUTE')
       OR has_function_privilege('tarvoka_workshop_reviewer','tarvoka_online.search_workshop_maps(text,text,integer,uuid)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.search_workshop_maps(text,text,integer,uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'search privileges'; END IF;
END;
$$;
WITH fixture AS (
    SELECT n,CASE WHEN n=1 THEN 'Campo %_ especial' ELSE 'Campo '||n END AS title,
           CASE WHEN n=19 THEN 'pending' WHEN n=20 THEN 'revoked' ELSE 'approved' END AS status,
           CASE WHEN n=21 THEN 'other-v1' ELSE 'search-v1' END AS ruleset,
           CASE WHEN n=18 THEN 24 ELSE 10 END AS width,
           CASE WHEN n=18 THEN 18 ELSE 8 END AS height
    FROM generate_series(1,21) n
), docs AS (SELECT *,jsonb_build_object('title',title)::text AS document FROM fixture)
INSERT INTO tarvoka_online.workshop_submissions(id,creator,ruleset,digest,title,width,height,document,status)
SELECT ('94000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid,
       '94000000-0000-0000-0000-000000000100',ruleset,
       encode(sha256(convert_to(document,'UTF8')),'hex'),title,width,height,
       CASE WHEN status='revoked' THEN NULL ELSE document END,status FROM docs;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    first_ jsonb;
    second_ jsonb;
    found_ jsonb;
BEGIN
    first_:=tarvoka_online.search_workshop_maps('search-v1','CAMPO',0,NULL);
    IF jsonb_array_length(first_->'items')<>16 OR first_->>'next'<>'94000000-0000-0000-0000-000000000016' THEN RAISE EXCEPTION 'search pagination'; END IF;
    second_:=tarvoka_online.search_workshop_maps('search-v1','CAMPO',0,(first_->>'next')::uuid);
    IF jsonb_array_length(second_->'items')<>2 OR second_->'next'<>'null'::jsonb THEN RAISE EXCEPTION 'search continuation'; END IF;
    found_:=tarvoka_online.search_workshop_maps('search-v1','%_',0,NULL);
    IF jsonb_array_length(found_->'items')<>1 OR found_->'items'->0->>'title'<>'Campo %_ especial'
       OR (found_->'items'->0) ? 'document' OR (found_->'items'->0) ? 'creator'
    THEN RAISE EXCEPTION 'literal search/privacy'; END IF;
    IF jsonb_array_length(tarvoka_online.search_workshop_maps('search-v1','',24,NULL)->'items')<>1
       OR tarvoka_online.search_workshop_maps('search-v1','x',0,NULL)->>'code'<>'invalid_request'
       OR tarvoka_online.search_workshop_maps('search-v1','campo',11,NULL)->>'code'<>'invalid_request'
       OR tarvoka_online.search_workshop_maps('search-v1',E'bad\nquery',0,NULL)->>'code'<>'invalid_request'
    THEN RAISE EXCEPTION 'search filters'; END IF;
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS workshop search: approved scope, literal text, size filters, privacy and pagination';
