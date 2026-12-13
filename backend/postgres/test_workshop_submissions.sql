-- Isolated QA only, after migrations 001-007 and QA reviewer role creation.
\set ON_ERROR_STOP on
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.workshop_submissions','SELECT')
       OR has_table_privilege('tarvoka_workshop_reviewer','tarvoka_online.workshop_submissions','UPDATE')
       OR has_function_privilege('authenticated','tarvoka_online.download_workshop_map(text,uuid)','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.list_workshop_maps(text,uuid)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.list_own_workshop_submissions(uuid,text,uuid)','EXECUTE')
       OR has_function_privilege('tarvoka_workshop_reviewer','tarvoka_online.list_own_workshop_submissions(uuid,text,uuid)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.list_own_workshop_submissions(uuid,text,uuid)','EXECUTE')
       OR has_function_privilege('service_role','tarvoka_online.review_workshop_map(uuid,text)','EXECUTE')
       OR has_function_privilege('service_role','tarvoka_online.list_workshop_review(uuid)','EXECUTE')
       OR has_function_privilege('tarvoka_workshop_reviewer','tarvoka_online.submit_workshop_map(uuid,uuid,text,text,text)','EXECUTE')
       OR NOT has_function_privilege('tarvoka_workshop_reviewer','tarvoka_online.review_workshop_map(uuid,text)','EXECUTE') THEN
        RAISE EXCEPTION 'unexpected Workshop privileges';
    END IF;
END;
$$;
BEGIN;
-- Non-overlapping fixture IDs. All fixture mutations rolled back.
\set a '60000000-0000-0000-0000-000000000001'
\set b '60000000-0000-0000-0000-000000000002'
\set id '60000000-0000-0000-0000-000000000010'
\set duplicate '60000000-0000-0000-0000-000000000011'
\set id2 '60000000-0000-0000-0000-000000000012'
SELECT jsonb_build_object('schema_version',1,'title','Mapa QA','player_count',2,'fog',true,
  'terrain',(SELECT jsonb_agg(to_jsonb(array_fill('plain'::text,ARRAY[10]))) FROM generate_series(1,8)),
  'units','[{"seat":0,"role":"line","x":0,"y":0},{"seat":1,"role":"line","x":9,"y":7}]'::jsonb)::text AS doc \gset
SELECT encode(sha256(convert_to(:'doc','UTF8')),'hex') AS digest \gset
CREATE FUNCTION public.workshop_assert(actual jsonb,expected jsonb) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    IF actual IS DISTINCT FROM expected THEN
        RAISE EXCEPTION 'Workshop assertion failed: expected %, got %',expected,actual;
    END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.workshop_assert(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.workshop_assert(jsonb,jsonb) TO service_role,tarvoka_workshop_reviewer;
SET LOCAL ROLE service_role;
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'id',:'a','qa-v1',repeat('0',64),:'doc'),'{"ok":false,"code":"invalid_map"}');
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'id',:'a','qa-v1',:'digest',:'doc'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','status','pending'));
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'duplicate',:'a','qa-v1',:'digest',:'doc'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','status','pending'));
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'id',:'a','qa-v2',:'digest',:'doc'),'{"ok":false,"code":"submission_conflict"}');
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'id',:'b','qa-v1',:'digest',:'doc'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.get_workshop_submission(:'b',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.withdraw_workshop_map(:'b',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.download_workshop_map('qa-v1',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.list_workshop_maps('qa-v1',NULL),'{"ok":true,"items":[],"next":null}');
RESET ROLE;
SET LOCAL ROLE tarvoka_workshop_reviewer;
SELECT public.workshop_assert(tarvoka_online.inspect_workshop_map(:'id'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','ruleset','qa-v1','document',:'doc','status','pending'));
SELECT public.workshop_assert(tarvoka_online.list_workshop_review(NULL)->'items'->0->'id',to_jsonb(:'id'::text));
SELECT public.workshop_assert(tarvoka_online.review_workshop_map(:'id','approve'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','status','approved'));
SELECT public.workshop_assert(tarvoka_online.review_workshop_map(:'id','approve'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','status','approved'));
SELECT public.workshop_assert(tarvoka_online.review_workshop_map(:'id','reject'),'{"ok":false,"code":"unavailable"}');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT public.workshop_assert(tarvoka_online.list_workshop_maps('qa-v1',NULL),
    jsonb_build_object('ok',true,'items',jsonb_build_array(jsonb_build_object('id',:'id','map_id',:'digest','title','Mapa QA','width',10,'height',8)),'next',NULL));
SELECT public.workshop_assert(tarvoka_online.download_workshop_map('qa-v1',:'id'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','document',:'doc'));
SELECT public.workshop_assert(tarvoka_online.download_workshop_map('qa-v2',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.withdraw_workshop_map(:'a',:'id'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','status','withdrawn'));
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'duplicate',:'a','qa-v1',:'digest',:'doc'),
    jsonb_build_object('ok',true,'id',:'id','map_id',:'digest','status','withdrawn'));
SELECT public.workshop_assert(tarvoka_online.download_workshop_map('qa-v1',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.submit_workshop_map(:'id2',:'b','qa-v1',:'digest',:'doc'),
    jsonb_build_object('ok',true,'id',:'id2','map_id',:'digest','status','pending'));
RESET ROLE;
SET LOCAL ROLE tarvoka_workshop_reviewer;
SELECT public.workshop_assert(tarvoka_online.review_workshop_map(:'id','approve'),'{"ok":false,"code":"unavailable"}');
SELECT public.workshop_assert(tarvoka_online.review_workshop_map(:'id2','reject'),
    jsonb_build_object('ok',true,'id',:'id2','map_id',:'digest','status','rejected'));
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT public.workshop_assert(tarvoka_online.list_own_workshop_submissions(:'a','qa-v1',NULL),
    jsonb_build_object('ok',true,'items',jsonb_build_array(jsonb_build_object(
    'id',:'id','map_id',:'digest','title','Mapa QA','width',10,'height',8,'status','withdrawn')),'next',NULL));
SELECT public.workshop_assert(tarvoka_online.list_own_workshop_submissions(:'b','qa-v1',NULL)->'items'->0->'status','"rejected"');
SELECT public.workshop_assert(tarvoka_online.list_own_workshop_submissions(:'a','qa-v2',NULL),'{"ok":true,"items":[],"next":null}');
SELECT public.workshop_assert(tarvoka_online.list_own_workshop_submissions(:'a','qa-v1',:'id'),'{"ok":true,"items":[],"next":null}');
RESET ROLE;
SELECT public.workshop_assert((SELECT to_jsonb(count(*)) FROM tarvoka_online.workshop_submissions WHERE document IS NOT NULL),'0'::jsonb);
-- Distinct owner, eight pending slots; repeated submission must bypass quota.
DO $$
DECLARE actor_ uuid:='60000000-0000-0000-0000-000000000003'; id_ uuid; doc_ text; digest_ text;
BEGIN
    FOR n IN 1..9 LOOP
        id_:=('60000000-0000-0000-0001-'||lpad(n::text,12,'0'))::uuid;
        doc_:=jsonb_build_object('schema_version',1,'title','Quota '||n,'player_count',2,'fog',true,
            'terrain',(SELECT jsonb_agg(to_jsonb(array_fill('plain'::text,ARRAY[10]))) FROM generate_series(1,8)),
            'units','[{"seat":0,"role":"line","x":0,"y":0},{"seat":1,"role":"line","x":9,"y":7}]'::jsonb)::text;
        digest_:=encode(sha256(convert_to(doc_,'UTF8')),'hex');
        IF n<=8 THEN
            PERFORM public.workshop_assert(tarvoka_online.submit_workshop_map(id_,actor_,'qa-v1',digest_,doc_),
                jsonb_build_object('ok',true,'id',id_,'map_id',digest_,'status','pending'));
            PERFORM public.workshop_assert(tarvoka_online.submit_workshop_map(id_,actor_,'qa-v1',digest_,doc_),
                jsonb_build_object('ok',true,'id',id_,'map_id',digest_,'status','pending'));
        ELSE
            PERFORM public.workshop_assert(tarvoka_online.submit_workshop_map(id_,actor_,'qa-v1',digest_,doc_),'{"ok":false,"code":"submission_limit"}');
        END IF;
    END LOOP;
END;
$$;
ROLLBACK;
SELECT 'PASS Workshop SQL: role separation, moderation, immutable downloads, deduplication and quotas';
