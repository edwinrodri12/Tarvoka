-- Experimental, opt-in turn deadline. Existing matches never acquire a
-- deadline automatically. A brief disconnect cannot end a match.
-- The opponent must explicitly claim; a valid turn change that commits
-- before the claim still wins the race. No unattended production job.
BEGIN;
CREATE TABLE tarvoka_online.match_turn_clocks (
    match_id uuid PRIMARY KEY REFERENCES tarvoka_online.ranked_entries(match_id),
    turn_seconds integer NOT NULL CHECK(turn_seconds BETWEEN 86400 AND 604800),
    deadline_at timestamptz NOT NULL,
    timed_out boolean NOT NULL DEFAULT false
);
ALTER TABLE tarvoka_online.match_turn_clocks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.match_turn_clocks FROM PUBLIC;
ALTER TABLE tarvoka_online.match_results DROP CONSTRAINT match_results_reason_check;
ALTER TABLE tarvoka_online.match_results ADD CONSTRAINT match_results_reason_check CHECK(reason IN ('battle','surrender','timeout'));

-- Owner-only QA configuration; production opt-in must explicitly disclose
-- the chosen duration to both players before creating their match.
CREATE FUNCTION tarvoka_online.enable_pilot_clock(p_match uuid,p_seconds integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE m tarvoka_online.matches%ROWTYPE;
BEGIN
    IF p_seconds IS NULL OR p_seconds NOT BETWEEN 86400 AND 604800 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    SELECT * INTO m FROM tarvoka_online.matches WHERE id=p_match FOR UPDATE;
    IF NOT FOUND OR m.revision<>0 OR m.resigned_seat IS NOT NULL
       OR m.snapshot::jsonb->'winner'<>'-1'::jsonb
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries WHERE match_id=p_match) THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    INSERT INTO tarvoka_online.match_turn_clocks(match_id,turn_seconds,deadline_at)
      VALUES(p_match,p_seconds,clock_timestamp()+make_interval(secs=>p_seconds))
      ON CONFLICT(match_id) DO NOTHING;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'code','clock_exists'); END IF;
    RETURN jsonb_build_object('ok',true,'code','enabled');
END;
$$;

CREATE FUNCTION tarvoka_online.reset_pilot_clock()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
BEGIN
    IF NEW.resigned_seat IS NULL AND NEW.snapshot::jsonb->'winner'='-1'::jsonb
       AND NEW.snapshot::jsonb->'faction' IS DISTINCT FROM OLD.snapshot::jsonb->'faction' THEN
        UPDATE tarvoka_online.match_turn_clocks
          SET deadline_at=clock_timestamp()+make_interval(secs=>turn_seconds)
          WHERE match_id=NEW.id AND NOT timed_out;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER reset_pilot_clock AFTER UPDATE OF snapshot ON tarvoka_online.matches
    FOR EACH ROW EXECUTE FUNCTION tarvoka_online.reset_pilot_clock();

CREATE OR REPLACE FUNCTION tarvoka_online.capture_match_result()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE winner_ smallint; reason_ text;
BEGIN
    IF NEW.resigned_seat IS NOT NULL THEN
        winner_:=1-NEW.resigned_seat;
        reason_:=CASE WHEN EXISTS(SELECT 1 FROM tarvoka_online.match_turn_clocks WHERE match_id=NEW.id AND timed_out)
          THEN 'timeout' ELSE 'surrender' END;
    ELSIF NEW.snapshot::jsonb->'winner' IN ('0'::jsonb,'1'::jsonb) THEN
        winner_:=(NEW.snapshot::jsonb->>'winner')::smallint;
        reason_:='battle';
    ELSE RETURN NEW;
    END IF;
    INSERT INTO tarvoka_online.match_results(match_id,seat0,seat1,ruleset,revision,winner,reason,ended_epoch)
      VALUES(NEW.id,NEW.seat0,NEW.seat1,NEW.ruleset,NEW.revision,winner_,reason_,
             floor(extract(epoch FROM NEW.updated_at))::bigint)
      ON CONFLICT(match_id) DO NOTHING;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tarvoka_online.load_match_for_actor(p_match uuid,p_actor uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((
        SELECT jsonb_build_object('ok',true,'code','ready','revision',m.revision,
            'ruleset',m.ruleset,'seat',CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END,
            'snapshot',m.snapshot)
          || CASE WHEN m.resigned_seat IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('resigned_seat',m.resigned_seat) END
          || CASE WHEN c.match_id IS NOT NULL AND m.resigned_seat IS NULL AND m.snapshot::jsonb->'winner'='-1'::jsonb
               THEN jsonb_build_object('deadline_epoch',ceil(extract(epoch FROM c.deadline_at))::bigint,
                 'timeout_claimable',c.deadline_at<=statement_timestamp() AND
                   m.snapshot::jsonb->'faction'<>to_jsonb(CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END))
               ELSE '{}'::jsonb END
        FROM tarvoka_online.matches m LEFT JOIN tarvoka_online.match_turn_clocks c ON c.match_id=m.id
        WHERE m.id=p_match AND p_actor IN (m.seat0,m.seat1)
    ),jsonb_build_object('ok',false,'code','unavailable'));
$$;

CREATE FUNCTION tarvoka_online.claim_timeout(p_match uuid,p_actor uuid,p_request uuid,p_digest text,p_expected bigint,p_ruleset text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE m tarvoka_online.matches%ROWTYPE;
    c tarvoka_online.match_turn_clocks%ROWTYPE;
    receipt tarvoka_online.accepted_orders%ROWTYPE;
    seat_ smallint;
BEGIN
    IF p_match IS NULL OR p_actor IS NULL OR p_request IS NULL OR p_digest IS NULL
       OR p_digest !~ '^[0-9a-f]{64}$' OR p_expected IS NULL OR p_expected NOT BETWEEN 0 AND 2147483647
       OR p_ruleset IS NULL THEN RETURN jsonb_build_object('ok',false,'code','invalid_request'); END IF;
    SELECT * INTO m FROM tarvoka_online.matches WHERE id=p_match FOR UPDATE;
    IF NOT FOUND OR p_actor NOT IN (m.seat0,m.seat1) THEN RETURN jsonb_build_object('ok',false,'code','unavailable'); END IF;
    IF m.ruleset<>p_ruleset THEN RETURN jsonb_build_object('ok',false,'code','ruleset_mismatch'); END IF;
    SELECT * INTO receipt FROM tarvoka_online.accepted_orders WHERE match_id=p_match AND actor_id=p_actor AND request_id=p_request;
    IF FOUND THEN
        IF receipt.body_sha256<>p_digest OR receipt.base_revision<>p_expected THEN RETURN jsonb_build_object('ok',false,'code','request_id_conflict'); END IF;
        RETURN jsonb_build_object('ok',true,'code','accepted','revision',receipt.result_revision);
    END IF;
    IF m.revision<>p_expected THEN RETURN jsonb_build_object('ok',false,'code','stale_revision','revision',m.revision); END IF;
    seat_:=CASE WHEN m.seat0=p_actor THEN 0 ELSE 1 END;
    IF m.resigned_seat IS NOT NULL OR m.snapshot::jsonb->'winner'<>'-1'::jsonb OR m.revision=2147483647
       OR m.snapshot::jsonb->'faction'=to_jsonb(seat_) THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',m.revision);
    END IF;
    SELECT * INTO c FROM tarvoka_online.match_turn_clocks WHERE match_id=p_match FOR UPDATE;
    IF NOT FOUND OR c.timed_out OR c.deadline_at>clock_timestamp() THEN
        RETURN jsonb_build_object('ok',false,'code','not_available','revision',m.revision);
    END IF;
    -- Legacy terminal-seat marker gates tactical CAS. Separate clock marker
    -- preserves the distinct timeout reason without fabricating combat damage.
    UPDATE tarvoka_online.match_turn_clocks SET timed_out=true WHERE match_id=p_match;
    UPDATE tarvoka_online.matches SET resigned_seat=1-seat_,revision=p_expected+1,updated_at=clock_timestamp() WHERE id=p_match;
    INSERT INTO tarvoka_online.accepted_orders(match_id,actor_id,request_id,body_sha256,base_revision,result_revision)
      VALUES(p_match,p_actor,p_request,p_digest,p_expected,p_expected+1);
    RETURN jsonb_build_object('ok',true,'code','accepted','revision',p_expected+1);
END;
$$;

REVOKE ALL ON FUNCTION tarvoka_online.enable_pilot_clock(uuid,integer),tarvoka_online.reset_pilot_clock(),tarvoka_online.claim_timeout(uuid,uuid,uuid,text,bigint,text) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.match_turn_clocks FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.enable_pilot_clock(uuid,integer),tarvoka_online.reset_pilot_clock(),tarvoka_online.claim_timeout(uuid,uuid,uuid,text,bigint,text) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.claim_timeout(uuid,uuid,uuid,text,bigint,text) TO service_role;
    END IF;
END;
$$;
COMMIT;
