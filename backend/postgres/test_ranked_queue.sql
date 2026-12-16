-- Disposable PostgreSQL QA only. Everything rolled back.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.ranked_tickets','SELECT')
       OR has_function_privilege('authenticated','tarvoka_online.enqueue_ranked(uuid,uuid,text,text,text,integer,text)','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.ranked_queue_context(uuid,text)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.enqueue_ranked(uuid,uuid,text,text,text,integer,text)','EXECUTE')
    THEN RAISE EXCEPTION 'queue privileges'; END IF;
END;
$$;
DO $$
DECLARE a uuid:='97000000-0000-0000-0000-000000000001';
    b uuid:='97000000-0000-0000-0000-000000000002';
    c uuid:='97000000-0000-0000-0000-000000000003';
    x uuid:='97000000-0000-0000-0000-000000000010';
    y uuid:='97000000-0000-0000-0000-000000000011';
    z uuid:='97000000-0000-0000-0000-000000000012';
    later_ uuid:='97000000-0000-0000-0000-000000000013';
    req uuid:='97000000-0000-0000-0000-000000000014';
    snap text:='{"version":1,"faction":0,"winner":-1}';
    ticket jsonb; other_ jsonb; m uuid;
BEGIN
    INSERT INTO tarvoka_online.ranked_seasons(id,ruleset,opens_at,closes_at,enabled)
      VALUES('queue_qa','queue-v1',clock_timestamp()-interval '1 day',clock_timestamp()+interval '30 days',true);
    INSERT INTO tarvoka_online.ranked_templates(season,digest) VALUES('queue_qa',sha256(convert_to(snap,'UTF8')));
    PERFORM tarvoka_online.register_profile(a,'queue_qa_a',true);
    PERFORM tarvoka_online.register_profile(b,'queue_qa_b',true);
    PERFORM tarvoka_online.register_profile(c,'queue_qa_c',true);
    PERFORM tarvoka_online.ranked_consent(a,'queue-v1','queue_qa',true);
    PERFORM tarvoka_online.ranked_consent(b,'queue-v1','queue_qa',true);
    IF tarvoka_online.enqueue_ranked(x,a,'queue-v1','queue_qa','plain',172800,snap)->>'code'<>'template_unavailable'
    THEN RAISE EXCEPTION 'default enabled'; END IF;
    UPDATE tarvoka_online.ranked_seasons SET queue_enabled=true WHERE id='queue_qa';
    IF tarvoka_online.enqueue_ranked(z,c,'queue-v1','queue_qa','plain',172800,snap)->>'code'<>'consent_required'
       OR tarvoka_online.enqueue_ranked(x,a,'queue-v1','queue_qa','plain',86400,snap)->>'code'<>'invalid_request'
       OR tarvoka_online.enqueue_ranked(x,a,'queue-v1','queue_qa','plain',172800,'{}')->>'code'<>'template_unavailable'
    THEN RAISE EXCEPTION 'consent or map eligibility'; END IF;
    ticket:=tarvoka_online.enqueue_ranked(x,a,'queue-v1','queue_qa','plain',172800,snap);
    IF ticket->'ticket'->>'status'<>'waiting' THEN RAISE EXCEPTION 'first ticket %',ticket; END IF;
    IF tarvoka_online.enqueue_ranked(x,a,'queue-v1','queue_qa','plain',172800,snap) IS DISTINCT FROM ticket
       OR tarvoka_online.enqueue_ranked(x,a,'queue-v1','queue_qa','other',172800,snap)->>'code'<>'room_conflict'
       OR tarvoka_online.enqueue_ranked(later_,a,'queue-v1','queue_qa','plain',172800,snap)->>'code'<>'room_conflict'
       OR tarvoka_online.cancel_ranked_ticket(x,b,'queue-v1')->>'code'<>'unavailable'
       OR tarvoka_online.ranked_queue_context(b,'queue-v1')->'ticket'<>'null'::jsonb
    THEN RAISE EXCEPTION 'scope or exact retry'; END IF;
    PERFORM tarvoka_online.ranked_consent(c,'queue-v1','queue_qa',true);
    UPDATE tarvoka_online.ranked_players SET rating=1600 WHERE season='queue_qa' AND actor=c;
    IF tarvoka_online.enqueue_ranked(z,c,'queue-v1','queue_qa','plain',172800,snap)->'ticket'->>'status'<>'waiting'
    THEN RAISE EXCEPTION 'rating mismatch paired'; END IF;
    other_:=tarvoka_online.enqueue_ranked(y,b,'queue-v1','queue_qa','plain',172800,snap);
    IF other_->'ticket'->>'status'<>'matched' THEN RAISE EXCEPTION 'pair not created %',other_; END IF;
    m:=(other_->'ticket'->>'match_id')::uuid;
    IF m IN(x,y,z) OR NOT EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id=m AND
        least(seat0,seat1)=least(a,b) AND greatest(seat0,seat1)=greatest(a,b) AND revision=0)
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.match_turn_clocks WHERE match_id=m AND turn_seconds=172800)
       OR (SELECT count(*) FROM tarvoka_online.ranked_tickets WHERE match_id=m)<>2
       OR tarvoka_online.ranked_queue_context(a,'queue-v1')->'ticket'->>'match_id'<>m::text
       OR tarvoka_online.ranked_queue_context(a,'queue-v1')->>'can_enqueue'<>'false'
       OR tarvoka_online.enqueue_ranked(y,b,'queue-v1','queue_qa','plain',172800,snap) IS DISTINCT FROM other_
       OR tarvoka_online.cancel_ranked_ticket(y,b,'queue-v1') IS DISTINCT FROM other_
    THEN RAISE EXCEPTION 'atomic pair, clock or receipt'; END IF;
    IF tarvoka_online.enqueue_ranked(later_,a,'queue-v1','queue_qa','plain',172800,snap)->>'code'<>'room_conflict'
    THEN RAISE EXCEPTION 'parallel ranked match'; END IF;
    PERFORM tarvoka_online.ranked_consent(c,'queue-v1','queue_qa',false);
    IF tarvoka_online.ranked_queue_context(c,'queue-v1')->'ticket'->>'status'<>'cancelled'
    THEN RAISE EXCEPTION 'opt-out did not cancel waiting ticket'; END IF;
    PERFORM tarvoka_online.ranked_consent(c,'queue-v1','queue_qa',true);
    IF tarvoka_online.enqueue_ranked(later_,c,'queue-v1','queue_qa','plain',172800,snap)->'ticket'->>'status'<>'waiting'
    THEN RAISE EXCEPTION 'fresh request'; END IF;
    UPDATE tarvoka_online.ranked_tickets SET created_at=statement_timestamp()-interval '40 minutes',
      expires_at=statement_timestamp()-interval '25 minutes' WHERE id=z;
    UPDATE tarvoka_online.ranked_tickets SET created_at=statement_timestamp()-interval '20 minutes',
      expires_at=statement_timestamp()-interval '5 minutes' WHERE id=later_;
    IF tarvoka_online.ranked_queue_context(c,'queue-v1')->'ticket'->>'status'<>'expired'
       OR tarvoka_online.cancel_ranked_ticket(later_,c,'queue-v1')->'ticket'->>'status'<>'expired'
    THEN RAISE EXCEPTION 'expiration'; END IF;
    IF tarvoka_online.surrender_match(m,a,req,repeat('a',64),0,'queue-v1')->>'code'<>'accepted'
    THEN RAISE EXCEPTION 'terminal result'; END IF;
    -- Repeat same opponents cannot be matched again within the policy window.
    IF tarvoka_online.enqueue_ranked('97000000-0000-0000-0000-000000000015',a,'queue-v1','queue_qa','plain',172800,snap)->'ticket'->>'status'<>'waiting'
       OR tarvoka_online.enqueue_ranked('97000000-0000-0000-0000-000000000016',b,'queue-v1','queue_qa','plain',172800,snap)->'ticket'->>'status'<>'waiting'
    THEN RAISE EXCEPTION 'repeat pair'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS ranked queue: consent, map and Elo eligibility, atomic clocks, recovery, privacy and opt-out';
