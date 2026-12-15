-- Isolated transaction; no actual competitive season is created.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_function_privilege('service_role','tarvoka_online.create_ranked_match(uuid,uuid,uuid,text,text)','EXECUTE')
       OR has_function_privilege('service_role','tarvoka_online.admit_ranked_match(uuid,text)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.ranked_consent(uuid,text,text,boolean)','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.ranked_view(uuid,text)','EXECUTE')
       OR has_table_privilege('service_role','tarvoka_online.ranked_players','UPDATE')
       OR NOT has_function_privilege('service_role','tarvoka_online.ranked_view(uuid,text)','EXECUTE')
    THEN RAISE EXCEPTION 'ranked privileges'; END IF;
END;
$$;
INSERT INTO tarvoka_online.ranked_seasons(id,ruleset,opens_at,closes_at,enabled) VALUES
 ('qa_pilot','ranked-qa-v1',clock_timestamp()-interval '1 day',clock_timestamp()+interval '30 days',true);
INSERT INTO tarvoka_online.ranked_templates(season,digest) VALUES
 ('qa_pilot',sha256(convert_to('{"version":1,"faction":0,"winner":-1}','UTF8')));
SET LOCAL ROLE service_role;
DO $$
DECLARE a uuid:='95000000-0000-0000-0000-000000000001';
    b uuid:='95000000-0000-0000-0000-000000000002';
    c uuid:='95000000-0000-0000-0000-000000000003';
BEGIN
    PERFORM tarvoka_online.register_profile(a,'ranked_qa_a',true);
    PERFORM tarvoka_online.register_profile(b,'ranked_qa_b',false);
    PERFORM tarvoka_online.register_profile(c,'ranked_qa_c',true);
    IF tarvoka_online.ranked_view(a,'wrong-v1') IS DISTINCT FROM '{"ok":true,"season":null,"own":null,"leaders":[]}'::jsonb
       OR tarvoka_online.ranked_view(a,'ranked-qa-v1')->'own'<>'null'::jsonb
       OR tarvoka_online.ranked_consent(a,'ranked-qa-v1','wrong_season',true)->>'code'<>'unavailable'
       OR tarvoka_online.ranked_consent(a,'ranked-qa-v1','qa_pilot',true)->>'opted_in'<>'true'
       OR tarvoka_online.ranked_consent(b,'ranked-qa-v1','qa_pilot',true)->>'opted_in'<>'true'
    THEN RAISE EXCEPTION 'season and consent'; END IF;
END;
$$;
RESET ROLE;
DO $$
DECLARE a uuid:='95000000-0000-0000-0000-000000000001';
    b uuid:='95000000-0000-0000-0000-000000000002';
    c uuid:='95000000-0000-0000-0000-000000000003';
    m uuid:='95000000-0000-0000-0000-000000000010';
    bad uuid:='95000000-0000-0000-0000-000000000011';
    casual uuid:='95000000-0000-0000-0000-000000000012';
    snap text:='{"version":1,"faction":0,"winner":-1}';
BEGIN
    IF tarvoka_online.create_ranked_match(bad,a,c,'qa_pilot',snap)->>'code'<>'consent_required' THEN RAISE EXCEPTION 'missing consent'; END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id=bad) THEN RAISE EXCEPTION 'orphan after missing consent'; END IF;
    IF tarvoka_online.create_ranked_match(bad,a,b,'qa_pilot','{"version":1,"faction":1,"winner":-1}')->>'code'<>'unavailable' THEN RAISE EXCEPTION 'unapproved template'; END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id=bad) THEN RAISE EXCEPTION 'orphan after unapproved template'; END IF;
    IF tarvoka_online.create_ranked_match(m,a,b,'qa_pilot',snap)->>'code'<>'admitted' THEN RAISE EXCEPTION 'valid admission'; END IF;
    IF tarvoka_online.create_ranked_match(bad,b,a,'qa_pilot',snap)->>'code'<>'pair_limit' THEN RAISE EXCEPTION 'pair farming'; END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id=bad) THEN RAISE EXCEPTION 'orphan after pair limit'; END IF;
    INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
      VALUES(casual,a,b,'ranked-qa-v1',snap);
END;
$$;
SET LOCAL ROLE service_role;
DO $$
DECLARE a uuid:='95000000-0000-0000-0000-000000000001';
    b uuid:='95000000-0000-0000-0000-000000000002';
    m uuid:='95000000-0000-0000-0000-000000000010';
    casual uuid:='95000000-0000-0000-0000-000000000012';
    req uuid:='95000000-0000-0000-0000-000000000099';
    snap text:='{"version":1,"faction":0,"winner":-1}';
    v jsonb;
BEGIN
    -- Storage-level CAS fixture, deliberately not a test of tactical legality.
    FOR n IN 0..6 LOOP
        IF tarvoka_online.commit_accepted_order(m,a,('95000000-0000-0000-0000-'||lpad((30+n)::text,12,'0'))::uuid,repeat('a',64),n,'ranked-qa-v1',snap)->>'code'<>'accepted'
        THEN RAISE EXCEPTION 'ranked order %',n; END IF;
    END LOOP;
    IF tarvoka_online.surrender_match(m,b,req,repeat('b',64),7,'ranked-qa-v1')->>'code'<>'accepted'
       OR tarvoka_online.surrender_match(m,b,req,repeat('b',64),7,'ranked-qa-v1')->>'code'<>'accepted'
       OR tarvoka_online.surrender_match(casual,b,req,repeat('b',64),0,'ranked-qa-v1')->>'code'<>'accepted'
    THEN RAISE EXCEPTION 'ranked result replay'; END IF;
    v:=tarvoka_online.ranked_view(a,'ranked-qa-v1');
    IF v->'own' IS DISTINCT FROM '{"opted_in":true,"rating":1216,"games":1,"wins":1}'::jsonb
       OR v->'leaders'<>'[]'::jsonb
       OR tarvoka_online.ranked_view(b,'ranked-qa-v1')->'own' IS DISTINCT FROM '{"opted_in":true,"rating":1184,"games":1,"wins":0}'::jsonb
    THEN RAISE EXCEPTION 'Elo expected 1216/1184, got %',v; END IF;
END;
$$;
RESET ROLE;
DO $$
DECLARE a uuid:='95000000-0000-0000-0000-000000000001';
    b uuid:='95000000-0000-0000-0000-000000000002';
    c uuid:='95000000-0000-0000-0000-000000000003';
    m uuid:='95000000-0000-0000-0000-000000000010';
    short uuid:='95000000-0000-0000-0000-000000000013';
    snap text:='{"version":1,"faction":0,"winner":-1}';
BEGIN
    IF (SELECT count(*) FROM tarvoka_online.ranked_ledger)<>1
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_ledger WHERE match_id=m AND counted AND delta0=16)
    THEN RAISE EXCEPTION 'settlement not exactly once'; END IF;
    PERFORM tarvoka_online.ranked_consent(c,'ranked-qa-v1','qa_pilot',true);
    IF tarvoka_online.create_ranked_match(short,a,c,'qa_pilot',snap)->>'code'<>'admitted' THEN RAISE EXCEPTION 'short admission'; END IF;
    IF tarvoka_online.surrender_match(short,c,'95000000-0000-0000-0000-000000000098',repeat('c',64),0,'ranked-qa-v1')->>'code'<>'accepted' THEN RAISE EXCEPTION 'short surrender'; END IF;
    IF NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_ledger WHERE match_id=short AND NOT counted AND reason='too_short' AND delta0=0) THEN RAISE EXCEPTION 'short match policy'; END IF;
    -- Exercise public visibility independently of the settlement fixtures.
    UPDATE tarvoka_online.ranked_players SET games=5 WHERE season='qa_pilot' AND actor IN(a,b);
    IF jsonb_array_length(tarvoka_online.ranked_view(c,'ranked-qa-v1')->'leaders')<>1
       OR tarvoka_online.ranked_view(c,'ranked-qa-v1')->'leaders'->0->>'handle'<>'ranked_qa_a'
    THEN RAISE EXCEPTION 'hidden/provisional player leak'; END IF;
    PERFORM tarvoka_online.ranked_consent(a,'ranked-qa-v1','qa_pilot',false);
    IF tarvoka_online.ranked_view(c,'ranked-qa-v1')->'leaders'<>'[]'::jsonb
       OR tarvoka_online.ranked_view(a,'ranked-qa-v1')->'own'->>'rating'<>'1216'
    THEN RAISE EXCEPTION 'opt-out must hide, not erase'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS ranked pilot: explicit consent, dedicated matches, Elo replay, privacy and pair limits';
