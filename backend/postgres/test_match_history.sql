-- Isolated history acceptance after 012; all fixture rows rolled back.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.match_results','SELECT')
       OR has_table_privilege('authenticated','tarvoka_online.match_results','INSERT')
       OR has_function_privilege('anon','tarvoka_online.list_match_history(uuid,uuid)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.list_match_history(uuid,uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'history privileges'; END IF;
END;
$$;
-- Seed 35 old terminal games with explicit equal timestamps to test keyset ties.
INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot,updated_at)
SELECT ('93000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid,
       '93000000-0000-0000-0000-000000000100','93000000-0000-0000-0000-000000000101',
       'qa-v1','{"version":1,"faction":0,"winner":1}',to_timestamp(1700000000)
FROM generate_series(1,35) n;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    a uuid:='93000000-0000-0000-0000-000000000100';
    b uuid:='93000000-0000-0000-0000-000000000101';
    c uuid:='93000000-0000-0000-0000-000000000102';
    m uuid:='93000000-0000-0000-0000-000000000040';
    req uuid:='93000000-0000-0000-0000-000000000050';
    s text:='{"version":1,"faction":0,"winner":-1}';
    first_ jsonb;
    second_ jsonb;
    row_ jsonb;
BEGIN
    INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot) VALUES(m,a,b,'qa-v1',s);
    IF jsonb_array_length(tarvoka_online.list_match_history(a,NULL)->'items')<>32 THEN RAISE EXCEPTION 'first page'; END IF;
    IF tarvoka_online.surrender_match(m,b,req,repeat('a',64),0,'qa-v1')->>'code'<>'accepted'
       OR tarvoka_online.surrender_match(m,b,req,repeat('a',64),0,'qa-v1')->>'code'<>'accepted'
    THEN RAISE EXCEPTION 'terminal replay'; END IF;
    first_:=tarvoka_online.list_match_history(a,NULL);
    row_:=first_->'items'->0;
    IF row_->>'id'<>m::text OR row_->>'reason'<>'surrender' OR row_->>'winner'<>'0'
       OR row_->>'seat'<>'0' OR row_->>'revision'<>'1'
       OR (row_ - 'ended_epoch') IS DISTINCT FROM jsonb_build_object('id',m,'opponent',b,'ruleset','qa-v1','revision',1,'seat',0,'winner',0,'reason','surrender')
    THEN RAISE EXCEPTION 'history result %',row_; END IF;
    IF first_->'items'->1->>'id'<>'93000000-0000-0000-0000-000000000035'
       OR first_->>'next' <> '93000000-0000-0000-0000-000000000005'
    THEN RAISE EXCEPTION 'history order/cursor'; END IF;
    second_:=tarvoka_online.list_match_history(a,(first_->>'next')::uuid);
    IF jsonb_array_length(second_->'items')<>4 OR second_->'next'<>'null'::jsonb
       OR second_->'items'->0->>'id'<>'93000000-0000-0000-0000-000000000004'
    THEN RAISE EXCEPTION 'history second page'; END IF;
    IF tarvoka_online.list_match_history(b,NULL)->'items'->0->>'seat'<>'1'
       OR tarvoka_online.list_match_history(c,NULL)->'items'<>'[]'::jsonb
       OR tarvoka_online.list_match_history(c,m)->>'code'<>'unavailable'
    THEN RAISE EXCEPTION 'history scope'; END IF;
END;
$$;
RESET ROLE;
DO $$
BEGIN
    IF (SELECT count(*) FROM tarvoka_online.match_results WHERE seat0='93000000-0000-0000-0000-000000000100')<>36
       OR (SELECT count(*) FROM tarvoka_online.match_results WHERE match_id='93000000-0000-0000-0000-000000000040')<>1
    THEN RAISE EXCEPTION 'history exactly once'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS match history: immutable terminal records, exact replay, privacy and stable pagination';
