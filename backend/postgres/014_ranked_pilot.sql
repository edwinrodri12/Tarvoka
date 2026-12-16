-- Opt-in competitive pilot. No existing casual game becomes ranked.
-- Only the database owner can configure a season, approve a template digest
-- or admit an explicitly consented match before its first order. No public
-- matchmaking integration is enabled here; balance must be approved first.
BEGIN;
CREATE TABLE tarvoka_online.ranked_seasons (
    id text PRIMARY KEY CHECK (id ~ '^[a-z0-9_-]{1,32}$'),
    ruleset text NOT NULL CHECK (ruleset ~ '^[a-z0-9._-]{1,80}$'),
    opens_at timestamptz NOT NULL,
    closes_at timestamptz NOT NULL,
    enabled boolean NOT NULL DEFAULT false,
    CHECK (opens_at<closes_at)
);
CREATE UNIQUE INDEX ranked_one_enabled_ruleset ON tarvoka_online.ranked_seasons(ruleset) WHERE enabled;
CREATE TABLE tarvoka_online.ranked_templates (
    season text NOT NULL REFERENCES tarvoka_online.ranked_seasons(id),
    digest bytea NOT NULL CHECK(octet_length(digest)=32),
    PRIMARY KEY(season,digest)
);
CREATE TABLE tarvoka_online.ranked_players (
    season text NOT NULL REFERENCES tarvoka_online.ranked_seasons(id),
    actor uuid NOT NULL REFERENCES tarvoka_online.player_profiles(actor),
    opted_in boolean NOT NULL DEFAULT true,
    rating integer NOT NULL DEFAULT 1200 CHECK(rating BETWEEN 100 AND 3000),
    games integer NOT NULL DEFAULT 0 CHECK(games>=0),
    wins integer NOT NULL DEFAULT 0 CHECK(wins BETWEEN 0 AND games),
    PRIMARY KEY(season,actor)
);
CREATE INDEX ranked_leaderboard ON tarvoka_online.ranked_players(season,rating DESC,games DESC,actor) WHERE opted_in AND games>=5;
CREATE TABLE tarvoka_online.ranked_entries (
    match_id uuid PRIMARY KEY REFERENCES tarvoka_online.matches(id),
    season text NOT NULL REFERENCES tarvoka_online.ranked_seasons(id),
    pair_lo uuid NOT NULL,
    pair_hi uuid NOT NULL,
    admitted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CHECK(pair_lo<pair_hi)
);
CREATE INDEX ranked_active_lo ON tarvoka_online.ranked_entries(season,pair_lo);
CREATE INDEX ranked_active_hi ON tarvoka_online.ranked_entries(season,pair_hi);
CREATE INDEX ranked_pair_window ON tarvoka_online.ranked_entries(season,pair_lo,pair_hi,admitted_at);
CREATE TABLE tarvoka_online.ranked_ledger (
    match_id uuid PRIMARY KEY REFERENCES tarvoka_online.ranked_entries(match_id),
    season text NOT NULL REFERENCES tarvoka_online.ranked_seasons(id),
    before0 integer NOT NULL,
    before1 integer NOT NULL,
    delta0 integer NOT NULL CHECK(delta0 BETWEEN -32 AND 32),
    counted boolean NOT NULL,
    reason text NOT NULL CHECK(reason IN ('rated','too_short','season_closed')),
    CHECK(counted=(reason='rated')),
    CHECK(counted OR delta0=0)
);
ALTER TABLE tarvoka_online.ranked_seasons ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.ranked_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.ranked_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.ranked_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.ranked_ledger ENABLE ROW LEVEL SECURITY;

-- Owner-only enrollment; neither service nor client can mark games as ranked.
CREATE FUNCTION tarvoka_online.admit_ranked_match(p_match uuid,p_season text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE m tarvoka_online.matches%ROWTYPE;
    s tarvoka_online.ranked_seasons%ROWTYPE;
    lo uuid; hi uuid;
BEGIN
    SELECT * INTO m FROM tarvoka_online.matches WHERE id=p_match FOR UPDATE;
    IF NOT FOUND OR m.revision<>0 OR m.resigned_seat IS NOT NULL
       OR m.snapshot::jsonb->'winner'<>'-1'::jsonb THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    SELECT * INTO s FROM tarvoka_online.ranked_seasons WHERE id=p_season FOR UPDATE;
    IF NOT FOUND OR NOT s.enabled OR m.ruleset<>s.ruleset
       OR clock_timestamp()<s.opens_at OR clock_timestamp()>=s.closes_at
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.ranked_templates WHERE season=s.id AND digest=sha256(convert_to(m.snapshot,'UTF8'))) THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.public_tickets WHERE match_id=p_match OR id=p_match)
       OR EXISTS(SELECT 1 FROM tarvoka_online.invitations WHERE id=p_match)
       OR EXISTS(SELECT 1 FROM tarvoka_online.lobby_identifiers WHERE id=p_match) THEN
        RETURN jsonb_build_object('ok',false,'code','casual_match');
    END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries WHERE match_id=p_match) THEN
        RETURN jsonb_build_object('ok',false,'code','already_admitted');
    END IF;
    lo:=least(m.seat0,m.seat1); hi:=greatest(m.seat0,m.seat1);
    IF (SELECT count(*) FROM tarvoka_online.ranked_players WHERE season=s.id AND actor IN(lo,hi) AND opted_in)<>2 THEN
        RETURN jsonb_build_object('ok',false,'code','consent_required');
    END IF;
    -- Count admissions, not just completed games; prevents parallel pair farming.
    IF EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries WHERE season=s.id AND pair_lo=lo AND pair_hi=hi
              AND admitted_at>clock_timestamp()-interval '24 hours') THEN
        RETURN jsonb_build_object('ok',false,'code','pair_limit');
    END IF;
    IF EXISTS(SELECT 1 FROM tarvoka_online.ranked_entries e LEFT JOIN tarvoka_online.ranked_ledger l USING(match_id)
              WHERE e.season=s.id AND l.match_id IS NULL AND (e.pair_lo IN(lo,hi) OR e.pair_hi IN(lo,hi))) THEN
        RETURN jsonb_build_object('ok',false,'code','active_ranked_match');
    END IF;
    INSERT INTO tarvoka_online.ranked_entries(match_id,season,pair_lo,pair_hi) VALUES(p_match,s.id,lo,hi);
    RETURN jsonb_build_object('ok',true,'code','admitted');
END;
$$;

-- Dedicated owner-only pilot creation; no existing casual room is promoted.
-- Rejects by rolling back the candidate row, not leaving an orphaned game.
CREATE FUNCTION tarvoka_online.create_ranked_match(p_match uuid,p_a uuid,p_b uuid,p_season text,p_snapshot text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE ruleset_ text; result_ jsonb;
BEGIN
    SELECT ruleset INTO ruleset_ FROM tarvoka_online.ranked_seasons WHERE id=p_season;
    IF NOT FOUND OR p_match IS NULL OR p_a IS NULL OR p_b IS NULL OR p_a=p_b
       OR p_snapshot IS NULL OR octet_length(p_snapshot) NOT BETWEEN 2 AND 1048576 THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    BEGIN
        INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
          VALUES(p_match,p_a,p_b,ruleset_,p_snapshot);
        result_:=tarvoka_online.admit_ranked_match(p_match,p_season);
        IF result_->>'ok'<>'true' THEN RAISE EXCEPTION 'ranked enrollment rejected' USING ERRCODE='P0002'; END IF;
    EXCEPTION WHEN no_data_found THEN
        RETURN result_;
    WHEN unique_violation OR check_violation OR data_exception THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END;
    RETURN jsonb_build_object('ok',true,'code','admitted','id',p_match);
END;
$$;

-- Settlement is exactly once in the same transaction as authoritative result.
-- Serialize season changes only for enrolled games; casual result path is cheap.
CREATE FUNCTION tarvoka_online.settle_ranked_result()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE e tarvoka_online.ranked_entries%ROWTYPE;
    s tarvoka_online.ranked_seasons%ROWTYPE;
    r0 integer; r1 integer; d integer:=0; why text:='rated';
BEGIN
    SELECT * INTO e FROM tarvoka_online.ranked_entries WHERE match_id=NEW.match_id;
    IF NOT FOUND THEN RETURN NEW; END IF;
    SELECT * INTO STRICT s FROM tarvoka_online.ranked_seasons WHERE id=e.season FOR UPDATE;
    IF EXISTS(SELECT 1 FROM tarvoka_online.ranked_ledger WHERE match_id=NEW.match_id) THEN RETURN NEW; END IF;
    SELECT rating INTO STRICT r0 FROM tarvoka_online.ranked_players WHERE season=e.season AND actor=NEW.seat0 FOR UPDATE;
    SELECT rating INTO STRICT r1 FROM tarvoka_online.ranked_players WHERE season=e.season AND actor=NEW.seat1 FOR UPDATE;
    -- Pilot only: very short matches don't move ratings. Opt-out hides profile
    -- but cannot erase settlement of an already admitted match.
    IF NEW.ended_epoch>=extract(epoch FROM s.closes_at+interval '7 days') THEN
        why:='season_closed';
    ELSIF NEW.revision<8 THEN
        why:='too_short';
    ELSE
        d:=round(32*((CASE WHEN NEW.winner=0 THEN 1 ELSE 0 END)-1/(1+power(10::numeric,(r1-r0)/400::numeric))))::integer;
        d:=greatest(100-r0,r1-3000,least(3000-r0,r1-100,d));
        UPDATE tarvoka_online.ranked_players SET rating=rating+d,games=games+1,wins=wins+(CASE WHEN NEW.winner=0 THEN 1 ELSE 0 END)
          WHERE season=e.season AND actor=NEW.seat0;
        UPDATE tarvoka_online.ranked_players SET rating=rating-d,games=games+1,wins=wins+(CASE WHEN NEW.winner=1 THEN 1 ELSE 0 END)
          WHERE season=e.season AND actor=NEW.seat1;
    END IF;
    INSERT INTO tarvoka_online.ranked_ledger(match_id,season,before0,before1,delta0,counted,reason)
      VALUES(NEW.match_id,e.season,r0,r1,d,why='rated',why);
    RETURN NEW;
END;
$$;
CREATE TRIGGER settle_ranked_result AFTER INSERT ON tarvoka_online.match_results
    FOR EACH ROW EXECUTE FUNCTION tarvoka_online.settle_ranked_result();

-- Explicit consent for the active season only. Opting out never deletes results.
CREATE FUNCTION tarvoka_online.ranked_consent(p_actor uuid,p_ruleset text,p_season text,p_opt_in boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE s tarvoka_online.ranked_seasons%ROWTYPE;
BEGIN
    IF p_actor IS NULL OR p_opt_in IS NULL THEN RETURN jsonb_build_object('ok',false,'code','invalid_request'); END IF;
    SELECT * INTO s FROM tarvoka_online.ranked_seasons WHERE id=p_season AND ruleset=p_ruleset FOR UPDATE;
    IF NOT FOUND OR NOT s.enabled OR clock_timestamp()<s.opens_at OR clock_timestamp()>=s.closes_at
       OR NOT EXISTS(SELECT 1 FROM tarvoka_online.player_profiles WHERE actor=p_actor) THEN
        RETURN jsonb_build_object('ok',false,'code','unavailable');
    END IF;
    INSERT INTO tarvoka_online.ranked_players(season,actor,opted_in) VALUES(s.id,p_actor,p_opt_in)
      ON CONFLICT(season,actor) DO UPDATE SET opted_in=excluded.opted_in;
    RETURN jsonb_build_object('ok',true,'season',s.id,'opted_in',p_opt_in);
END;
$$;

-- Authenticated view: private own score, top 32 opted-in discoverable handles.
-- No actor UUID, email, hidden profile, or provisional score in public list.
CREATE FUNCTION tarvoka_online.ranked_view(p_actor uuid,p_ruleset text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE s tarvoka_online.ranked_seasons%ROWTYPE;
    own_ jsonb; leaders jsonb;
BEGIN
    IF p_actor IS NULL THEN RETURN jsonb_build_object('ok',false,'code','invalid_request'); END IF;
    SELECT * INTO s FROM tarvoka_online.ranked_seasons WHERE ruleset=p_ruleset AND enabled
      AND statement_timestamp()>=opens_at AND statement_timestamp()<closes_at;
    IF NOT FOUND THEN RETURN jsonb_build_object('ok',true,'season',NULL,'own',NULL,'leaders','[]'::jsonb); END IF;
    SELECT jsonb_build_object('opted_in',opted_in,'rating',rating,'games',games,'wins',wins)
      INTO own_ FROM tarvoka_online.ranked_players WHERE season=s.id AND actor=p_actor;
    SELECT coalesce(jsonb_agg(jsonb_build_object('handle',handle,'rating',rating,'games',games,'wins',wins)
      ORDER BY rating DESC,games DESC,handle),'[]'::jsonb) INTO leaders
      FROM (SELECT p.handle,r.rating,r.games,r.wins FROM tarvoka_online.ranked_players r
              JOIN tarvoka_online.player_profiles p ON p.actor=r.actor
              WHERE r.season=s.id AND r.opted_in AND r.games>=5 AND p.discoverable
              ORDER BY r.rating DESC,r.games DESC,p.handle LIMIT 32) q;
    RETURN jsonb_build_object('ok',true,'season',s.id,'own',own_,'leaders',leaders);
END;
$$;

REVOKE ALL ON tarvoka_online.ranked_seasons,tarvoka_online.ranked_templates,tarvoka_online.ranked_players,tarvoka_online.ranked_entries,tarvoka_online.ranked_ledger FROM PUBLIC;
REVOKE ALL ON FUNCTION tarvoka_online.create_ranked_match(uuid,uuid,uuid,text,text),tarvoka_online.admit_ranked_match(uuid,text),tarvoka_online.settle_ranked_result(),tarvoka_online.ranked_consent(uuid,text,text,boolean),tarvoka_online.ranked_view(uuid,text) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON tarvoka_online.ranked_seasons,tarvoka_online.ranked_templates,tarvoka_online.ranked_players,tarvoka_online.ranked_entries,tarvoka_online.ranked_ledger FROM %I',role_);
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.create_ranked_match(uuid,uuid,uuid,text,text),tarvoka_online.admit_ranked_match(uuid,text),tarvoka_online.settle_ranked_result(),tarvoka_online.ranked_consent(uuid,text,text,boolean),tarvoka_online.ranked_view(uuid,text) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        GRANT EXECUTE ON FUNCTION tarvoka_online.ranked_consent(uuid,text,text,boolean),tarvoka_online.ranked_view(uuid,text) TO service_role;
    END IF;
END;
$$;
COMMIT;
