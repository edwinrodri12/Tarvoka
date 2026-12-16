-- Fresh isolated database, migrations 001-008, reviewer role provisioned.
\set ON_ERROR_STOP on
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.workshop_ratings','SELECT')
       OR has_table_privilege('tarvoka_workshop_reviewer','tarvoka_online.workshop_reports','UPDATE')
       OR has_function_privilege('authenticated','tarvoka_online.rate_workshop_map(uuid,text,uuid,integer)','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.get_workshop_rating(uuid,text,uuid)','EXECUTE')
       OR has_function_privilege('service_role','tarvoka_online.inspect_workshop_reports(uuid)','EXECUTE')
       OR has_function_privilege('service_role','tarvoka_online.resolve_workshop_reports(uuid)','EXECUTE')
       OR has_function_privilege('tarvoka_workshop_reviewer','tarvoka_online.report_workshop_map(uuid,text,uuid,text)','EXECUTE')
       OR NOT has_function_privilege('tarvoka_workshop_reviewer','tarvoka_online.list_workshop_reports(uuid)','EXECUTE') THEN
        RAISE EXCEPTION 'unexpected feedback privilege';
    END IF;
END;
$$;
BEGIN;
\set owner '70000000-0000-0000-0000-000000000001'
\set a '70000000-0000-0000-0000-000000000002'
\set b '70000000-0000-0000-0000-000000000003'
\set id '70000000-0000-0000-0000-000000000010'
SELECT jsonb_build_object('schema_version',1,'title','Feedback QA','player_count',2,'fog',true,
  'terrain',(SELECT jsonb_agg(to_jsonb(array_fill('plain'::text,ARRAY[10]))) FROM generate_series(1,8)),
  'units','[{"seat":0,"role":"line","x":0,"y":0},{"seat":1,"role":"line","x":9,"y":7}]'::jsonb)::text AS doc \gset
SELECT encode(sha256(convert_to(:'doc','UTF8')),'hex') AS digest \gset
CREATE FUNCTION public.feedback_assert(actual jsonb,expected jsonb) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'feedback assertion: expected %, got %',expected,actual; END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.feedback_assert(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.feedback_assert(jsonb,jsonb) TO service_role,tarvoka_workshop_reviewer;

SET LOCAL ROLE service_role;
SELECT public.feedback_assert(tarvoka_online.submit_workshop_map(:'id',:'owner','feedback-qa',:'digest',:'doc')->'status','"pending"');
SELECT public.feedback_assert(tarvoka_online.get_workshop_rating(:'a','feedback-qa',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'a','feedback-qa',:'id',5),'{"ok":false,"code":"unavailable"}');
RESET ROLE;
SET LOCAL ROLE tarvoka_workshop_reviewer;
SELECT public.feedback_assert(tarvoka_online.review_workshop_map(:'id','approve')->'status','"approved"');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT public.feedback_assert(tarvoka_online.get_workshop_rating(:'owner','feedback-qa',:'id'),
    jsonb_build_object('ok',true,'id',:'id','count',0,'total',0,'own_rating',NULL,'can_rate',false));
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'owner','feedback-qa',:'id',5),'{"ok":false,"code":"unavailable"}');
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'a','wrong-ruleset',:'id',5),'{"ok":false,"code":"unavailable"}');
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'a','feedback-qa',:'id',0),'{"ok":false,"code":"unavailable"}');
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'a','feedback-qa',:'id',5),
    jsonb_build_object('ok',true,'id',:'id','count',1,'total',5,'own_rating',5,'can_rate',true));
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'a','feedback-qa',:'id',3),
    jsonb_build_object('ok',true,'id',:'id','count',1,'total',3,'own_rating',3,'can_rate',true));
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'b','feedback-qa',:'id',4),
    jsonb_build_object('ok',true,'id',:'id','count',2,'total',7,'own_rating',4,'can_rate',true));
SELECT public.feedback_assert(tarvoka_online.get_workshop_rating(:'a','feedback-qa',:'id'),
    jsonb_build_object('ok',true,'id',:'id','count',2,'total',7,'own_rating',3,'can_rate',true));
SELECT public.feedback_assert(tarvoka_online.report_workshop_map(:'a','feedback-qa',:'id','copied_content'),
    jsonb_build_object('ok',true,'id',:'id','code','reported'));
SELECT public.feedback_assert(tarvoka_online.report_workshop_map(:'a','feedback-qa',:'id','other'),
    jsonb_build_object('ok',true,'id',:'id','code','reported'));
SELECT public.feedback_assert(tarvoka_online.report_workshop_map(:'owner','feedback-qa',:'id','other'),'{"ok":false,"code":"unavailable"}');
RESET ROLE;
SET LOCAL ROLE tarvoka_workshop_reviewer;
SELECT public.feedback_assert(tarvoka_online.list_workshop_reports(NULL)->'items'->0->'id',to_jsonb(:'id'::text));
SELECT public.feedback_assert(tarvoka_online.inspect_workshop_reports(:'id')->'reasons','{"copied_content":1}');
SELECT public.feedback_assert(tarvoka_online.resolve_workshop_reports(:'id')->'code','"resolved"');
SELECT public.feedback_assert(tarvoka_online.list_workshop_reports(NULL),'{"ok":true,"items":[],"next":null}');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT public.feedback_assert(tarvoka_online.report_workshop_map(:'a','feedback-qa',:'id','unplayable')->'code','"reported"');
SELECT public.feedback_assert(tarvoka_online.report_workshop_map(:'b','feedback-qa',:'id','unplayable')->'code','"reported"');
RESET ROLE;
SET LOCAL ROLE tarvoka_workshop_reviewer;
SELECT public.feedback_assert(tarvoka_online.inspect_workshop_reports(:'id')->'reasons','{"unplayable":1}');
SELECT public.feedback_assert(tarvoka_online.review_workshop_map(:'id','revoke')->'status','"revoked"');
SELECT public.feedback_assert(tarvoka_online.list_workshop_reports(NULL),'{"ok":true,"items":[],"next":null}');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT public.feedback_assert(tarvoka_online.get_workshop_rating(:'a','feedback-qa',:'id'),'{"ok":false,"code":"unavailable"}');
SELECT public.feedback_assert(tarvoka_online.rate_workshop_map(:'b','feedback-qa',:'id',5),'{"ok":false,"code":"unavailable"}');
SELECT public.feedback_assert(tarvoka_online.report_workshop_map(:'b','feedback-qa',:'id','other'),'{"ok":false,"code":"unavailable"}');
RESET ROLE;

-- Populate trusted fixture maps to verify actual per-actor quota and replay.
DO $$
DECLARE i integer; map_ uuid; doc_ text; digest_ text;
    author_ uuid:='70000000-0000-0000-0000-000000000020';
BEGIN
    FOR i IN 1..33 LOOP
        map_:=('70000000-0000-0000-0001-'||lpad(i::text,12,'0'))::uuid;
        doc_:=jsonb_build_object('schema_version',1,'title','Feedback quota '||i,'player_count',2,'fog',true,
          'terrain',(SELECT jsonb_agg(to_jsonb(array_fill('plain'::text,ARRAY[10]))) FROM generate_series(1,8)),
          'units','[{"seat":0,"role":"line","x":0,"y":0},{"seat":1,"role":"line","x":9,"y":7}]'::jsonb)::text;
        digest_:=encode(sha256(convert_to(doc_,'UTF8')),'hex');
        INSERT INTO tarvoka_online.workshop_submissions(id,creator,ruleset,digest,title,width,height,document,status)
          VALUES(map_,author_,'feedback-quota',digest_,'Feedback quota '||i,10,8,doc_,'approved');
    END LOOP;
END;
$$;
SET LOCAL ROLE service_role;
DO $$
DECLARE i integer; map_ uuid; actor_ uuid:='70000000-0000-0000-0000-000000000021';
BEGIN
    FOR i IN 1..33 LOOP
        map_:=('70000000-0000-0000-0001-'||lpad(i::text,12,'0'))::uuid;
        IF i<=32 THEN
            PERFORM public.feedback_assert(tarvoka_online.rate_workshop_map(actor_,'feedback-quota',map_,4)->'own_rating','4');
        ELSE
            PERFORM public.feedback_assert(tarvoka_online.rate_workshop_map(actor_,'feedback-quota',map_,4),'{"ok":false,"code":"feedback_limit"}');
        END IF;
        IF i<=8 THEN
            PERFORM public.feedback_assert(tarvoka_online.report_workshop_map(actor_,'feedback-quota',map_,'other')->'code','"reported"');
        ELSE
            PERFORM public.feedback_assert(tarvoka_online.report_workshop_map(actor_,'feedback-quota',map_,'other'),'{"ok":false,"code":"feedback_limit"}');
        END IF;
    END LOOP;
    PERFORM public.feedback_assert(tarvoka_online.rate_workshop_map(actor_,'feedback-quota','70000000-0000-0000-0001-000000000001',2)->'total','2');
    PERFORM public.feedback_assert(tarvoka_online.report_workshop_map(actor_,'feedback-quota','70000000-0000-0000-0001-000000000001','other')->'code','"reported"');
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS Workshop feedback SQL: privacy, aggregates, moderation, quota and replay';
