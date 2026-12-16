-- Disposable database only, migrations 001-015.
BEGIN;
DO $$
BEGIN
    IF has_function_privilege('service_role','tarvoka_online.enable_pilot_clock(uuid,integer)','EXECUTE')
       OR has_table_privilege('service_role','tarvoka_online.match_turn_clocks','UPDATE')
       OR has_function_privilege('authenticated','tarvoka_online.claim_timeout(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.claim_timeout(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
    THEN RAISE EXCEPTION 'clock privileges'; END IF;
END;
$$;
DO $$
DECLARE
    a uuid:='96000000-0000-0000-0000-000000000001';
    b uuid:='96000000-0000-0000-0000-000000000002';
    outsider uuid:='96000000-0000-0000-0000-000000000003';
    m uuid:='96000000-0000-0000-0000-000000000010';
    casual uuid:='96000000-0000-0000-0000-000000000011';
    req uuid:='96000000-0000-0000-0000-000000000020';
    snap text:='{"version":1,"faction":0,"winner":-1}';
    next_snap text:='{"version":1,"faction":1,"winner":-1}';
    v jsonb;
    before_ timestamptz;
BEGIN
    INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot) VALUES(casual,a,b,'timeout-qa',snap);
    IF tarvoka_online.claim_timeout(casual,b,req,repeat('a',64),0,'timeout-qa')->>'code'<>'not_available'
       OR tarvoka_online.enable_pilot_clock(casual,86400)->>'code'<>'unavailable'
    THEN RAISE EXCEPTION 'casual match acquired deadline'; END IF;
    INSERT INTO tarvoka_online.ranked_seasons(id,ruleset,opens_at,closes_at,enabled)
      VALUES('timeout_qa','timeout-qa',clock_timestamp()-interval '1 day',clock_timestamp()+interval '30 days',true);
    INSERT INTO tarvoka_online.ranked_templates(season,digest) VALUES('timeout_qa',sha256(convert_to(snap,'UTF8')));
    PERFORM tarvoka_online.register_profile(a,'timeout_qa_a',true);
    PERFORM tarvoka_online.register_profile(b,'timeout_qa_b',true);
    PERFORM tarvoka_online.ranked_consent(a,'timeout-qa','timeout_qa',true);
    PERFORM tarvoka_online.ranked_consent(b,'timeout-qa','timeout_qa',true);
    IF tarvoka_online.create_ranked_match(m,a,b,'timeout_qa',snap)->>'code'<>'admitted'
    THEN RAISE EXCEPTION 'pilot admission'; END IF;
    IF tarvoka_online.enable_pilot_clock(m,60)->>'code'<>'invalid_request' THEN RAISE EXCEPTION 'invalid duration'; END IF;
    IF tarvoka_online.enable_pilot_clock(m,86400)->>'code'<>'enabled' THEN RAISE EXCEPTION 'clock creation'; END IF;
    IF tarvoka_online.enable_pilot_clock(m,172800)->>'code'<>'clock_exists' THEN RAISE EXCEPTION 'clock overwritten'; END IF;
    v:=tarvoka_online.load_match_for_actor(m,b);
    IF NOT (v ? 'deadline_epoch') OR v->>'timeout_claimable'<>'false'
       OR tarvoka_online.claim_timeout(m,b,req,repeat('a',64),0,'timeout-qa')->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'premature claim'; END IF;
    UPDATE tarvoka_online.match_turn_clocks SET deadline_at=statement_timestamp()-interval '1 second' WHERE match_id=m;
    SELECT deadline_at INTO before_ FROM tarvoka_online.match_turn_clocks WHERE match_id=m;
    IF tarvoka_online.load_match_for_actor(m,b)->>'timeout_claimable'<>'true'
       OR tarvoka_online.load_match_for_actor(m,a)->>'timeout_claimable'<>'false'
       OR tarvoka_online.claim_timeout(m,outsider,req,repeat('a',64),0,'timeout-qa')->>'code'<>'unavailable'
       OR tarvoka_online.claim_timeout(m,a,req,repeat('a',64),0,'timeout-qa')->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'claim actor scope'; END IF;
    -- A same-turn order cannot extend the deadline. Storage CAS fixture.
    IF tarvoka_online.commit_accepted_order(m,a,'96000000-0000-0000-0000-000000000021',repeat('b',64),0,'timeout-qa',snap)->>'code'<>'accepted'
    THEN RAISE EXCEPTION 'same turn'; END IF;
    IF (SELECT deadline_at FROM tarvoka_online.match_turn_clocks WHERE match_id=m) IS DISTINCT FROM before_
    THEN RAISE EXCEPTION 'same turn renewed clock'; END IF;
    -- A turn change that commits first renews the clock; old claim is stale.
    IF tarvoka_online.commit_accepted_order(m,a,'96000000-0000-0000-0000-000000000022',repeat('c',64),1,'timeout-qa',next_snap)->>'code'<>'accepted'
    THEN RAISE EXCEPTION 'turn change'; END IF;
    IF (SELECT deadline_at FROM tarvoka_online.match_turn_clocks WHERE match_id=m)<=clock_timestamp()+interval '23 hours'
       OR tarvoka_online.claim_timeout(m,b,req,repeat('a',64),1,'timeout-qa')->>'code'<>'stale_revision'
       OR tarvoka_online.claim_timeout(m,a,req,repeat('a',64),2,'timeout-qa')->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'renewal and stale claim'; END IF;
    UPDATE tarvoka_online.match_turn_clocks SET deadline_at=statement_timestamp()-interval '1 second' WHERE match_id=m;
    IF tarvoka_online.claim_timeout(m,a,req,repeat('a',64),2,'timeout-qa')->>'code'<>'accepted'
    THEN RAISE EXCEPTION 'timeout claim'; END IF;
    IF tarvoka_online.claim_timeout(m,a,req,repeat('a',64),2,'timeout-qa') IS DISTINCT FROM '{"ok":true,"code":"accepted","revision":3}'::jsonb
       OR tarvoka_online.claim_timeout(m,a,req,repeat('d',64),2,'timeout-qa')->>'code'<>'request_id_conflict'
       OR tarvoka_online.commit_accepted_order(m,b,'96000000-0000-0000-0000-000000000023',repeat('e',64),3,'timeout-qa',snap)->>'code'<>'not_available'
    THEN RAISE EXCEPTION 'timeout terminal replay'; END IF;
    IF (SELECT count(*) FROM tarvoka_online.match_results WHERE match_id=m)<>1
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.match_results WHERE match_id=m AND reason='timeout' AND winner=0 AND revision=3)
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id=m AND snapshot=next_snap AND resigned_seat=1)
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_ledger WHERE match_id=m AND reason='too_short' AND NOT counted)
       OR (tarvoka_online.load_match_for_actor(m,a) ? 'deadline_epoch')
    THEN RAISE EXCEPTION 'timeout result, history or immutable combat snapshot'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS timeout pilot: opt-in deadlines, actor scope, turn renewal, CAS replay and distinct history';
