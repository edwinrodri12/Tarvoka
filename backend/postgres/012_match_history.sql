-- Immutable, private terminal results, derived only from authoritative matches.
-- No rating policy is implied; casual matches remain casual.
BEGIN;
LOCK TABLE tarvoka_online.matches IN SHARE ROW EXCLUSIVE MODE;
CREATE TABLE tarvoka_online.match_results (
    match_id uuid PRIMARY KEY REFERENCES tarvoka_online.matches(id) ON DELETE CASCADE,
    seat0 uuid NOT NULL,
    seat1 uuid NOT NULL,
    ruleset text NOT NULL CHECK (ruleset ~ '^[a-z0-9._-]{1,80}$'),
    revision bigint NOT NULL CHECK (revision BETWEEN 0 AND 2147483647),
    winner smallint NOT NULL CHECK (winner IN (0,1)),
    reason text NOT NULL CHECK (reason IN ('battle','surrender')),
    ended_epoch bigint NOT NULL CHECK (ended_epoch BETWEEN 1 AND 253402300799),
    CHECK (seat0<>seat1)
);
CREATE INDEX match_results_seat0_history ON tarvoka_online.match_results(seat0,ended_epoch DESC,match_id DESC);
CREATE INDEX match_results_seat1_history ON tarvoka_online.match_results(seat1,ended_epoch DESC,match_id DESC);
ALTER TABLE tarvoka_online.match_results ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.match_results FROM PUBLIC;

-- Backfill terminal games once. Existing matches/snapshots are not rewritten.
INSERT INTO tarvoka_online.match_results(match_id,seat0,seat1,ruleset,revision,winner,reason,ended_epoch)
SELECT id,seat0,seat1,ruleset,revision,
    CASE WHEN resigned_seat IS NOT NULL THEN 1-resigned_seat ELSE (snapshot::jsonb->>'winner')::smallint END,
    CASE WHEN resigned_seat IS NOT NULL THEN 'surrender' ELSE 'battle' END,
    floor(extract(epoch FROM updated_at))::bigint
FROM tarvoka_online.matches
WHERE resigned_seat IS NOT NULL OR snapshot::jsonb->'winner' IN ('0'::jsonb,'1'::jsonb);

CREATE FUNCTION tarvoka_online.capture_match_result()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    winner_ smallint;
    reason_ text;
BEGIN
    -- Never duplicate or overwrite a terminal receipt.
    IF NEW.resigned_seat IS NOT NULL THEN
        winner_:=1-NEW.resigned_seat;
        reason_:='surrender';
    ELSIF NEW.snapshot::jsonb->'winner' IN ('0'::jsonb,'1'::jsonb) THEN
        winner_:=(NEW.snapshot::jsonb->>'winner')::smallint;
        reason_:='battle';
    ELSE
        RETURN NEW;
    END IF;
    INSERT INTO tarvoka_online.match_results(match_id,seat0,seat1,ruleset,revision,winner,reason,ended_epoch)
      VALUES(NEW.id,NEW.seat0,NEW.seat1,NEW.ruleset,NEW.revision,winner_,reason_,
             floor(extract(epoch FROM NEW.updated_at))::bigint)
      ON CONFLICT(match_id) DO NOTHING;
    RETURN NEW;
END;
$$;
CREATE TRIGGER capture_match_result AFTER INSERT OR UPDATE OF snapshot,resigned_seat ON tarvoka_online.matches
    FOR EACH ROW EXECUTE FUNCTION tarvoka_online.capture_match_result();
REVOKE ALL ON FUNCTION tarvoka_online.capture_match_result() FROM PUBLIC;

CREATE FUNCTION tarvoka_online.list_match_history(p_actor uuid,p_after uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE
    cursor_epoch bigint;
    result_ jsonb;
BEGIN
    IF p_actor IS NULL THEN RETURN jsonb_build_object('ok',false,'code','invalid_request'); END IF;
    IF p_after IS NOT NULL THEN
        SELECT ended_epoch INTO cursor_epoch FROM tarvoka_online.match_results
          WHERE match_id=p_after AND p_actor IN (seat0,seat1);
        IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'code','unavailable'); END IF;
    END IF;
    WITH selected AS (
        (SELECT match_id AS id,seat1 AS opponent,ruleset,revision,0 AS seat,winner,reason,ended_epoch
           FROM tarvoka_online.match_results
           WHERE seat0=p_actor AND (p_after IS NULL OR (ended_epoch,match_id)<(cursor_epoch,p_after))
           ORDER BY ended_epoch DESC,match_id DESC LIMIT 33)
        UNION ALL
        (SELECT match_id AS id,seat0 AS opponent,ruleset,revision,1 AS seat,winner,reason,ended_epoch
           FROM tarvoka_online.match_results
           WHERE seat1=p_actor AND (p_after IS NULL OR (ended_epoch,match_id)<(cursor_epoch,p_after))
           ORDER BY ended_epoch DESC,match_id DESC LIMIT 33)
        ORDER BY ended_epoch DESC,id DESC LIMIT 33
    ), numbered AS (
        SELECT *,row_number() OVER (ORDER BY ended_epoch DESC,id DESC) AS n FROM selected
    )
    SELECT jsonb_build_object('ok',true,
       'items',coalesce(jsonb_agg(jsonb_build_object('id',id,'opponent',opponent,'ruleset',ruleset,
           'revision',revision,'seat',seat,'winner',winner,'reason',reason,'ended_epoch',ended_epoch)
           ORDER BY n) FILTER (WHERE n<=32),'[]'::jsonb),
       'next',CASE WHEN count(*)>32 THEN max(id::text) FILTER (WHERE n=32) ELSE NULL END)
    INTO result_ FROM numbered;
    RETURN result_;
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.list_match_history(uuid,uuid) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.match_results FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.capture_match_result() FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.list_match_history(uuid,uuid) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.list_match_history(uuid,uuid) TO service_role;
    END IF;
END;
$$;
COMMIT;
