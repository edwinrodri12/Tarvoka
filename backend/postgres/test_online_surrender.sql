-- Isolated PostgreSQL QA after 011, rolled back.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_function_privilege('anon','tarvoka_online.surrender_match(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.surrender_match(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.surrender_match(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
       OR has_column_privilege('service_role','tarvoka_online.matches','resigned_seat','UPDATE')
       OR has_column_privilege('service_role','tarvoka_online.matches','resigned_seat','INSERT')
    THEN RAISE EXCEPTION 'surrender privileges'; END IF;
END;
$$;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    a uuid:='92000000-0000-0000-0000-000000000001';
    b uuid:='92000000-0000-0000-0000-000000000002';
    c uuid:='92000000-0000-0000-0000-000000000003';
    m uuid:='92000000-0000-0000-0000-000000000010';
    terminal uuid:='92000000-0000-0000-0000-000000000011';
    req uuid:='92000000-0000-0000-0000-000000000020';
    req2 uuid:='92000000-0000-0000-0000-000000000021';
    s text:='{"version":1,"faction":0,"winner":-1}';
    win text:='{"version":1,"faction":0,"winner":0}';
    accepted jsonb:='{"ok":true,"code":"accepted","revision":1}';
BEGIN
    INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
      VALUES(m,a,b,'qa-v1',s),(terminal,a,b,'qa-v1',win);
    IF tarvoka_online.surrender_match(m,c,req,repeat('a',64),0,'qa-v1')->>'code'<>'unavailable'
       OR tarvoka_online.surrender_match(m,b,req,repeat('a',64),0,'other')->>'code'<>'ruleset_mismatch'
       OR tarvoka_online.surrender_match(m,b,req,repeat('a',64),1,'qa-v1')->>'code'<>'stale_revision'
       OR tarvoka_online.surrender_match(terminal,b,req,repeat('a',64),0,'qa-v1')->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'surrender preconditions'; END IF;
    IF tarvoka_online.prepare_order(m,a,req2,repeat('b',64),0,'qa-v1')->>'code'<>'ready' THEN RAISE EXCEPTION 'preflight'; END IF;
    IF tarvoka_online.surrender_match(m,b,req,repeat('a',64),0,'qa-v1') IS DISTINCT FROM accepted
       OR tarvoka_online.surrender_match(m,b,req,repeat('a',64),0,'qa-v1') IS DISTINCT FROM accepted
       OR tarvoka_online.surrender_match(m,b,req,repeat('b',64),0,'qa-v1')->>'code'<>'request_id_conflict'
       OR tarvoka_online.surrender_match(m,a,req2,repeat('b',64),1,'qa-v1')->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'off-turn resignation/replay'; END IF;
    IF tarvoka_online.commit_accepted_order(m,a,req2,repeat('b',64),0,'qa-v1',win)->>'code'<>'stale_revision'
       OR tarvoka_online.commit_accepted_order(m,a,req2,repeat('b',64),1,'qa-v1',win)->>'code'<>'not_available'
       OR tarvoka_online.prepare_order(m,a,req2,repeat('b',64),1,'qa-v1')->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'post-surrender authority'; END IF;
    IF tarvoka_online.load_match_for_actor(m,a)->>'resigned_seat'<>'1'
       OR tarvoka_online.load_match_for_actor(m,b)->>'snapshot'<>s
       OR tarvoka_online.load_match_for_actor(m,c)->>'code'<>'unavailable'
       OR tarvoka_online.list_inbox(a,'matches',NULL)->'items'->0->>'winner'<>'0'
       OR tarvoka_online.list_inbox(b,'matches',NULL)->'items'->0->>'winner'<>'0'
    THEN RAISE EXCEPTION 'result projection'; END IF;
END;
$$;
RESET ROLE;
DO $$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id='92000000-0000-0000-0000-000000000010' AND revision=1 AND resigned_seat=1 AND snapshot='{"version":1,"faction":0,"winner":-1}')
       OR (SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id='92000000-0000-0000-0000-000000000010')<>1
    THEN RAISE EXCEPTION 'persistent result/receipt'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS online surrender: off-turn, terminal lock, exact replay, privacy and immutable combat snapshot';
