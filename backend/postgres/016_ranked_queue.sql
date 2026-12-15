-- Dedicated competitive queue pilot, disabled even when ranked viewing is on.
-- No snapshots in queue storage. The trusted service supplies its pinned
-- snapshot at admission, matched only to identical approved digests.
BEGIN;
ALTER TABLE tarvoka_online.ranked_seasons ADD COLUMN queue_enabled boolean NOT NULL DEFAULT false;
CREATE TABLE tarvoka_online.ranked_tickets (
    id uuid PRIMARY KEY,
    season text NOT NULL REFERENCES tarvoka_online.ranked_seasons(id),
    actor uuid NOT NULL,
    template text NOT NULL CHECK(template ~ '^[a-z0-9._-]{1,64}$'),
    digest bytea NOT NULL CHECK(octet_length(digest)=32),
    status text NOT NULL CHECK(status IN ('waiting','matched','cancelled','expired')),
    match_id uuid REFERENCES tarvoka_online.ranked_entries(match_id),
    created_at timestamptz NOT NULL,
    expires_at timestamptz NOT NULL,
    CHECK(expires_at>created_at),
    CHECK((status='matched')=(match_id IS NOT NULL)),
    FOREIGN KEY(season,actor) REFERENCES tarvoka_online.ranked_players(season,actor)
);
CREATE UNIQUE INDEX ranked_ticket_waiting_actor ON tarvoka_online.ranked_tickets(season,actor) WHERE status='waiting';
CREATE INDEX ranked_ticket_pool ON tarvoka_online.ranked_tickets(season,template,digest,created_at,id) WHERE status='waiting';
CREATE INDEX ranked_ticket_actor ON tarvoka_online.ranked_tickets(actor,created_at DESC,id DESC);
CREATE INDEX ranked_ticket_expiry ON tarvoka_online.ranked_tickets(season,expires_at) WHERE status='waiting';
ALTER TABLE tarvoka_online.ranked_tickets ENABLE ROW LEVEL SECURITY;

CREATE FUNCTION tarvoka_online.ranked_ticket_json(t tarvoka_online.ranked_tickets)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT jsonb_build_object('id',t.id,'season',t.season,'template',t.template,
        'status',CASE WHEN t.status='waiting' AND t.expires_at<=statement_timestamp() THEN 'expired' ELSE t.status END,
        'match_id',t.match_id);
$$;

CREATE FUNCTION tarvoka_online.ranked_queue_context(p_actor uuid,p_ruleset text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE s tarvoka_online.ranked_seasons%ROWTYPE;
    t jsonb; digests jsonb; eligible boolean;
BEGIN
    IF p_actor IS NULL OR p_ruleset IS NULL THEN RETURN jsonb_build_object('ok',false,'code','invalid_request'); END IF;
    SELECT tarvoka_online.ranked_ticket_json(q) INTO t
      FROM tarvoka_online.ranked_tickets q JOIN tarvoka_online.ranked_seasons x ON x.id=q.season
      WHERE q.actor=p_actor AND x.ruleset=p_ruleset ORDER BY q.created_at DESC,q.id DESC LIMIT 1;
    SELECT * INTO s FROM tarvoka_online.ranked_seasons
      WHERE ruleset=p_ruleset AND enabled AND queue_enabled
        AND statement_timestamp()>=opens_at AND statement_timestamp()<closes_at;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',true,'season',NULL,'digests','[]'::jsonb,'ticket',t,'can_enqueue',false); END IF;
    SELECT coalesce(jsonb_agg(encode(digest,'hex') ORDER BY digest),'[]'::jsonb) INTO digests
      FROM (SELECT digest FROM tarvoka_online.ranked_templates WHERE season=s.id ORDER BY digest LIMIT 128) q;
    eligible:=EXISTS(SELECT 1 FROM tarvoka_online.ranked_players WHERE season=s.id AND actor=p_actor AND opted_in)
      AND NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_tickets WHERE season=s.id AND actor=p_actor AND status='waiting' AND expires_at>statement_timestamp())
      AND NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries e LEFT JOIN tarvoka_online.ranked_ledger l USING(match_id)
          WHERE e.season=s.id AND l.match_id IS NULL AND p_actor IN(e.pair_lo,e.pair_hi))
      AND (SELECT count(*) FROM tarvoka_online.ranked_tickets WHERE actor=p_actor AND created_at>statement_timestamp()-interval '1 day')<16;
    RETURN jsonb_build_object('ok',true,'season',s.id,'digests',digests,'ticket',t,'can_enqueue',eligible);
END;
$$;

CREATE FUNCTION tarvoka_online.enqueue_ranked(p_id uuid,p_actor uuid,p_ruleset text,p_season text,p_template text,p_seconds integer,p_snapshot text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE s tarvoka_online.ranked_seasons%ROWTYPE;
    t tarvoka_online.ranked_tickets%ROWTYPE;
    rival tarvoka_online.ranked_tickets%ROWTYPE;
    d bytea; now_ timestamptz; rating_ integer; m uuid; a uuid; b uuid;
    receipt jsonb;
BEGIN
    IF p_id IS NULL OR p_actor IS NULL OR p_ruleset IS NULL OR p_season IS NULL
       OR p_template IS NULL OR p_template !~ '^[a-z0-9._-]{1,64}$'
       OR p_seconds IS DISTINCT FROM 172800
       OR p_snapshot IS NULL OR octet_length(p_snapshot) NOT BETWEEN 2 AND 1048576 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    d:=sha256(convert_to(p_snapshot,'UTF8'));
    -- All queue mutation and consent/settlement in a season serialize here.
    SELECT * INTO s FROM tarvoka_online.ranked_seasons WHERE id=p_season AND ruleset=p_ruleset FOR UPDATE;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'code','unavailable'); END IF;
    now_:=clock_timestamp();
    UPDATE tarvoka_online.ranked_tickets SET status='expired'
      WHERE season=s.id AND status='waiting' AND expires_at<=now_;
    SELECT * INTO t FROM tarvoka_online.ranked_tickets WHERE id=p_id;
    IF FOUND THEN
        IF t.actor<>p_actor OR t.season<>p_season THEN RETURN jsonb_build_object('ok',false,'code','unavailable'); END IF;
        IF t.template<>p_template OR t.digest<>d THEN RETURN jsonb_build_object('ok',false,'code','room_conflict'); END IF;
        RETURN jsonb_build_object('ok',true,'ticket',tarvoka_online.ranked_ticket_json(t));
    END IF;
    IF NOT s.enabled OR NOT s.queue_enabled OR now_<s.opens_at OR now_>=s.closes_at
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_templates WHERE season=s.id AND digest=d) THEN
        RETURN jsonb_build_object('ok',false,'code','template_unavailable');
    END IF;
    SELECT rating INTO rating_ FROM tarvoka_online.ranked_players WHERE season=s.id AND actor=p_actor AND opted_in;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'code','consent_required'); END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.ranked_tickets WHERE season=s.id AND actor=p_actor AND status='waiting')
       OR EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries e LEFT JOIN tarvoka_online.ranked_ledger l USING(match_id)
                 WHERE e.season=s.id AND l.match_id IS NULL AND p_actor IN(e.pair_lo,e.pair_hi)) THEN
        RETURN jsonb_build_object('ok',false,'code','room_conflict');
    END IF;
    IF (SELECT count(*) FROM tarvoka_online.ranked_tickets WHERE actor=p_actor AND created_at>now_-interval '1 day')>=16 THEN
        RETURN jsonb_build_object('ok',false,'code','room_limit');
    END IF;
    SELECT q.* INTO rival FROM tarvoka_online.ranked_tickets q
        JOIN tarvoka_online.ranked_players p ON p.season=q.season AND p.actor=q.actor
      WHERE q.season=s.id AND q.status='waiting' AND q.actor<>p_actor
        AND q.template=p_template AND q.digest=d AND q.expires_at>now_ AND p.opted_in
        AND abs(p.rating-rating_)<=200
        AND NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries e LEFT JOIN tarvoka_online.ranked_ledger l USING(match_id)
             WHERE e.season=s.id AND l.match_id IS NULL AND q.actor IN(e.pair_lo,e.pair_hi))
        AND NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries e WHERE e.season=s.id
             AND e.pair_lo=least(q.actor,p_actor) AND e.pair_hi=greatest(q.actor,p_actor)
             AND e.admitted_at>now_-interval '24 hours')
      ORDER BY q.created_at,q.id LIMIT 1;
    IF FOUND THEN
        -- Server-generated match identity; ticket IDs have no authority to
        -- select a match. Seat draw is independent of arrival order.
        m:=gen_random_uuid();
        IF get_byte(sha256(uuid_send(m)),0)%2=0 THEN a:=rival.actor; b:=p_actor;
        ELSE a:=p_actor; b:=rival.actor; END IF;
        BEGIN
            receipt:=tarvoka_online.create_ranked_match(m,a,b,s.id,p_snapshot);
            IF receipt->>'ok'<>'true' THEN RAISE EXCEPTION 'ranked admission failed' USING ERRCODE='P0002'; END IF;
            receipt:=tarvoka_online.enable_pilot_clock(m,p_seconds);
            IF receipt->>'ok'<>'true' THEN RAISE EXCEPTION 'ranked clock failed' USING ERRCODE='P0002'; END IF;
            UPDATE tarvoka_online.ranked_tickets SET status='matched',match_id=m WHERE id=rival.id;
            INSERT INTO tarvoka_online.ranked_tickets(id,season,actor,template,digest,status,match_id,created_at,expires_at)
              VALUES(p_id,s.id,p_actor,p_template,d,'matched',m,now_,now_+interval '15 minutes') RETURNING * INTO t;
        EXCEPTION WHEN no_data_found OR unique_violation THEN
            RETURN jsonb_build_object('ok',false,'code','unavailable');
        END;
    ELSE
        IF (SELECT count(*) FROM tarvoka_online.ranked_tickets WHERE season=s.id AND status='waiting')>=1024 THEN
            RETURN jsonb_build_object('ok',false,'code','room_limit');
        END IF;
        INSERT INTO tarvoka_online.ranked_tickets(id,season,actor,template,digest,status,created_at,expires_at)
          VALUES(p_id,s.id,p_actor,p_template,d,'waiting',now_,now_+interval '15 minutes') RETURNING * INTO t;
    END IF;
    RETURN jsonb_build_object('ok',true,'ticket',tarvoka_online.ranked_ticket_json(t));
END;
$$;

CREATE FUNCTION tarvoka_online.cancel_ranked_ticket(p_id uuid,p_actor uuid,p_ruleset text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE t tarvoka_online.ranked_tickets%ROWTYPE;
BEGIN
    SELECT q.* INTO t FROM tarvoka_online.ranked_tickets q JOIN tarvoka_online.ranked_seasons s ON s.id=q.season
      WHERE q.id=p_id AND q.actor=p_actor AND s.ruleset=p_ruleset;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'code','unavailable'); END IF;
    PERFORM 1 FROM tarvoka_online.ranked_seasons WHERE id=t.season FOR UPDATE;
    SELECT * INTO STRICT t FROM tarvoka_online.ranked_tickets WHERE id=p_id;
    IF t.status='waiting' THEN
        UPDATE tarvoka_online.ranked_tickets SET status=CASE WHEN expires_at<=clock_timestamp() THEN 'expired' ELSE 'cancelled' END
          WHERE id=p_id RETURNING * INTO t;
    END IF;
    RETURN jsonb_build_object('ok',true,'ticket',tarvoka_online.ranked_ticket_json(t));
END;
$$;

CREATE FUNCTION tarvoka_online.cancel_ranked_on_optout()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
BEGIN
    IF NOT NEW.opted_in THEN
        UPDATE tarvoka_online.ranked_tickets SET status='cancelled'
          WHERE season=NEW.season AND actor=NEW.actor AND status='waiting';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER cancel_ranked_on_optout AFTER UPDATE OF opted_in ON tarvoka_online.ranked_players
    FOR EACH ROW EXECUTE FUNCTION tarvoka_online.cancel_ranked_on_optout();

REVOKE ALL ON tarvoka_online.ranked_tickets FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.ranked_ticket_json(tarvoka_online.ranked_tickets),tarvoka_online.ranked_queue_context(uuid,text),tarvoka_online.enqueue_ranked(uuid,uuid,text,text,text,integer,text),tarvoka_online.cancel_ranked_ticket(uuid,uuid,text),tarvoka_online.cancel_ranked_on_optout() FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.ranked_tickets FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.ranked_ticket_json(tarvoka_online.ranked_tickets),tarvoka_online.ranked_queue_context(uuid,text),tarvoka_online.enqueue_ranked(uuid,uuid,text,text,text,integer,text),tarvoka_online.cancel_ranked_ticket(uuid,uuid,text),tarvoka_online.cancel_ranked_on_optout() FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.ranked_queue_context(uuid,text),tarvoka_online.enqueue_ranked(uuid,uuid,text,text,text,integer,text),tarvoka_online.cancel_ranked_ticket(uuid,uuid,text) TO service_role;
    END IF;
END;
$$;
COMMIT;
