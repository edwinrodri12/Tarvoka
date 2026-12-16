-- Community feedback; rating aggregates are not competitive ranking approval.
BEGIN;
CREATE TABLE tarvoka_online.workshop_ratings (
    submission_id uuid NOT NULL REFERENCES tarvoka_online.workshop_submissions(id),
    actor uuid NOT NULL,
    rating integer NOT NULL CHECK (rating BETWEEN 1 AND 5),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY(submission_id,actor)
);
CREATE INDEX workshop_rating_actor_created ON tarvoka_online.workshop_ratings(actor,created_at);
CREATE TABLE tarvoka_online.workshop_rating_totals (
    submission_id uuid PRIMARY KEY REFERENCES tarvoka_online.workshop_submissions(id),
    count_ integer NOT NULL CHECK (count_ BETWEEN 1 AND 1000000),
    total_ integer NOT NULL CHECK (total_ BETWEEN count_ AND count_*5)
);
CREATE TABLE tarvoka_online.workshop_reports (
    submission_id uuid NOT NULL REFERENCES tarvoka_online.workshop_submissions(id),
    actor uuid NOT NULL,
    reason text NOT NULL CHECK (reason IN ('inappropriate_title','copied_content','unplayable','other')),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    resolved_at timestamptz,
    PRIMARY KEY(submission_id,actor)
);
CREATE INDEX workshop_report_actor_created ON tarvoka_online.workshop_reports(actor,created_at);
CREATE INDEX workshop_open_reports ON tarvoka_online.workshop_reports(submission_id) WHERE resolved_at IS NULL;
ALTER TABLE tarvoka_online.workshop_ratings ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.workshop_rating_totals ENABLE ROW LEVEL SECURITY;
ALTER TABLE tarvoka_online.workshop_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON tarvoka_online.workshop_ratings,tarvoka_online.workshop_rating_totals,tarvoka_online.workshop_reports FROM PUBLIC;

CREATE FUNCTION tarvoka_online.get_workshop_rating(p_actor uuid,p_ruleset text,p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'id',s.id,'count',coalesce(t.count_,0),
      'total',coalesce(t.total_,0),'own_rating',r.rating,'can_rate',s.creator<>p_actor)
      FROM tarvoka_online.workshop_submissions s
      LEFT JOIN tarvoka_online.workshop_rating_totals t ON t.submission_id=s.id
      LEFT JOIN tarvoka_online.workshop_ratings r ON r.submission_id=s.id AND r.actor=p_actor
      WHERE s.id=p_id AND s.ruleset=p_ruleset AND s.status='approved' AND p_actor IS NOT NULL),
      '{"ok":false,"code":"unavailable"}'::jsonb);
$$;

CREATE FUNCTION tarvoka_online.rate_workshop_map(p_actor uuid,p_ruleset text,p_id uuid,p_rating integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE author_ uuid; previous_ integer; n integer; sum_ integer;
BEGIN
    IF p_actor IS NULL OR p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RETURN '{"ok":false,"code":"unavailable"}'::jsonb;
    END IF;
    -- Same lock ordering for all feedback: actor quota, then submission.
    -- Submission row lock serializes ratings with withdrawal/revocation.
    PERFORM pg_advisory_xact_lock(hashtextextended(p_actor::text,77308));
    SELECT creator INTO author_ FROM tarvoka_online.workshop_submissions
      WHERE id=p_id AND ruleset=p_ruleset AND status='approved' FOR UPDATE;
    IF NOT FOUND OR author_=p_actor THEN RETURN '{"ok":false,"code":"unavailable"}'::jsonb; END IF;
    SELECT rating INTO previous_ FROM tarvoka_online.workshop_ratings WHERE submission_id=p_id AND actor=p_actor;
    SELECT count_,total_ INTO n,sum_ FROM tarvoka_online.workshop_rating_totals WHERE submission_id=p_id;
    n:=coalesce(n,0); sum_:=coalesce(sum_,0);
    IF previous_ IS NULL THEN
        IF n>=1000000 OR (SELECT count(*) FROM tarvoka_online.workshop_ratings
            WHERE actor=p_actor AND created_at>clock_timestamp()-interval '1 day')>=32 THEN
            RETURN '{"ok":false,"code":"feedback_limit"}'::jsonb;
        END IF;
        INSERT INTO tarvoka_online.workshop_ratings(submission_id,actor,rating) VALUES(p_id,p_actor,p_rating);
        n:=n+1; sum_:=sum_+p_rating;
    ELSE
        IF n<1 THEN RETURN '{"ok":false,"code":"unavailable"}'::jsonb; END IF;
        UPDATE tarvoka_online.workshop_ratings SET rating=p_rating WHERE submission_id=p_id AND actor=p_actor;
        sum_:=sum_-previous_+p_rating;
    END IF;
    INSERT INTO tarvoka_online.workshop_rating_totals(submission_id,count_,total_) VALUES(p_id,n,sum_)
      ON CONFLICT(submission_id) DO UPDATE SET count_=excluded.count_,total_=excluded.total_;
    RETURN jsonb_build_object('ok',true,'id',p_id,'count',n,'total',sum_,'own_rating',p_rating,'can_rate',true);
END;
$$;

CREATE FUNCTION tarvoka_online.report_workshop_map(p_actor uuid,p_ruleset text,p_id uuid,p_reason text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE author_ uuid;
BEGIN
    IF p_actor IS NULL OR p_reason IS NULL OR p_reason NOT IN ('inappropriate_title','copied_content','unplayable','other') THEN
        RETURN '{"ok":false,"code":"unavailable"}'::jsonb;
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended(p_actor::text,77308));
    SELECT creator INTO author_ FROM tarvoka_online.workshop_submissions
      WHERE id=p_id AND ruleset=p_ruleset AND status='approved' FOR UPDATE;
    IF NOT FOUND OR author_=p_actor THEN RETURN '{"ok":false,"code":"unavailable"}'::jsonb; END IF;
    -- First report wins; duplicate requests cannot change reason or reopen a review.
    IF NOT EXISTS(SELECT 1 FROM tarvoka_online.workshop_reports WHERE submission_id=p_id AND actor=p_actor) THEN
        IF (SELECT count(*) FROM tarvoka_online.workshop_reports WHERE actor=p_actor
            AND created_at>clock_timestamp()-interval '1 day')>=8 THEN
            RETURN '{"ok":false,"code":"feedback_limit"}'::jsonb;
        END IF;
        INSERT INTO tarvoka_online.workshop_reports(submission_id,actor,reason) VALUES(p_id,p_actor,p_reason);
    END IF;
    RETURN jsonb_build_object('ok',true,'id',p_id,'code','reported');
END;
$$;

-- Reviewer-only queue. Counts and reasons are never exposed to ordinary users.
CREATE FUNCTION tarvoka_online.list_workshop_reports(p_after uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    WITH selected AS (
        SELECT s.id,s.title,s.ruleset FROM tarvoka_online.workshop_submissions s
        WHERE s.status='approved' AND (p_after IS NULL OR s.id>p_after)
          AND EXISTS(SELECT 1 FROM tarvoka_online.workshop_reports r WHERE r.submission_id=s.id AND r.resolved_at IS NULL)
        ORDER BY s.id LIMIT 17
    ), numbered AS (SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected)
    SELECT jsonb_build_object('ok',true,'items',coalesce(jsonb_agg(jsonb_build_object(
      'id',id,'title',title,'ruleset',ruleset) ORDER BY id) FILTER(WHERE n<=16),'[]'::jsonb),
      'next',CASE WHEN count(*)>16 THEN max(id::text COLLATE "C") FILTER(WHERE n<=16) ELSE NULL END)
    FROM numbered;
$$;

CREATE FUNCTION tarvoka_online.inspect_workshop_reports(p_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
    SELECT coalesce((SELECT jsonb_build_object('ok',true,'id',s.id,'reasons',coalesce((
      SELECT jsonb_object_agg(reason,n) FROM (SELECT reason,count(*) AS n FROM tarvoka_online.workshop_reports
        WHERE submission_id=s.id AND resolved_at IS NULL GROUP BY reason) grouped),'{}'::jsonb))
      FROM tarvoka_online.workshop_submissions s WHERE s.id=p_id),'{"ok":false,"code":"unavailable"}'::jsonb);
$$;

CREATE FUNCTION tarvoka_online.resolve_workshop_reports(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tarvoka_online AS $$
BEGIN
    PERFORM 1 FROM tarvoka_online.workshop_submissions WHERE id=p_id FOR UPDATE;
    IF NOT FOUND THEN RETURN '{"ok":false,"code":"unavailable"}'::jsonb; END IF;
    UPDATE tarvoka_online.workshop_reports SET resolved_at=clock_timestamp() WHERE submission_id=p_id AND resolved_at IS NULL;
    RETURN jsonb_build_object('ok',true,'id',p_id,'code','resolved');
END;
$$;

DO $$
DECLARE role_ text; signature_ text;
    ordinary text[]:=ARRAY['get_workshop_rating(uuid,text,uuid)','rate_workshop_map(uuid,text,uuid,integer)','report_workshop_map(uuid,text,uuid,text)'];
    review_ text[]:=ARRAY['list_workshop_reports(uuid)','inspect_workshop_reports(uuid)','resolve_workshop_reports(uuid)'];
BEGIN
    FOREACH signature_ IN ARRAY ordinary||review_ LOOP
        EXECUTE 'REVOKE ALL ON FUNCTION tarvoka_online.'||signature_||' FROM PUBLIC';
        FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role','tarvoka_workshop_reviewer'] LOOP
            IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
                EXECUTE format('REVOKE ALL ON tarvoka_online.workshop_ratings,tarvoka_online.workshop_rating_totals,tarvoka_online.workshop_reports FROM %I',role_);
                EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.%s FROM %I',signature_,role_);
            END IF;
        END LOOP;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        FOREACH signature_ IN ARRAY ordinary LOOP
            EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.'||signature_||' TO service_role';
        END LOOP;
    END IF;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='tarvoka_workshop_reviewer') THEN
        FOREACH signature_ IN ARRAY review_ LOOP
            EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.'||signature_||' TO tarvoka_workshop_reviewer';
        END LOOP;
    END IF;
END;
$$;
COMMIT;
