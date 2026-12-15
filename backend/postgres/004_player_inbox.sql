-- Private player summaries; no snapshot or tactical contact leaves PostgreSQL.
BEGIN;
CREATE INDEX matches_seat0_id ON tarvoka_online.matches(seat0,id);
CREATE INDEX matches_seat1_id ON tarvoka_online.matches(seat1,id);
CREATE INDEX invitations_creator_pending_id ON tarvoka_online.invitations(creator,id) WHERE status='pending';
CREATE INDEX invitations_invitee_pending_id ON tarvoka_online.invitations(invitee,id) WHERE status='pending';

CREATE FUNCTION tarvoka_online.list_inbox(p_actor uuid,p_kind text,p_after uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path=pg_catalog,tarvoka_online AS $$
DECLARE result_ jsonb;
BEGIN
    IF p_actor IS NULL OR p_kind IS NULL OR p_kind NOT IN ('matches','invitations') THEN
        RETURN jsonb_build_object('ok',false,'code','invalid_request');
    END IF;
    IF p_kind='matches' THEN
        WITH selected AS (
            (SELECT id,seat1 AS opponent,ruleset,revision,0 AS seat,snapshot
              FROM tarvoka_online.matches WHERE seat0=p_actor AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            UNION ALL
            (SELECT id,seat0 AS opponent,ruleset,revision,1 AS seat,snapshot
              FROM tarvoka_online.matches WHERE seat1=p_actor AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            ORDER BY id LIMIT 33
        ), numbered AS (
            SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected
        )
        SELECT jsonb_build_object(
            'ok',true,
            'items',coalesce(jsonb_agg(jsonb_build_object('id',id,'opponent',opponent,'ruleset',ruleset,
                'revision',revision,'seat',seat,'active_seat',CASE WHEN snapshot::jsonb->'faction'='0'::jsonb THEN 0 ELSE 1 END,
                'winner',CASE WHEN snapshot::jsonb->'winner'='-1'::jsonb THEN -1
                    WHEN snapshot::jsonb->'winner'='0'::jsonb THEN 0 ELSE 1 END) ORDER BY id) FILTER (WHERE n<=32),'[]'::jsonb),
            'next',CASE WHEN count(*)>32 THEN max(id::text COLLATE "C") FILTER (WHERE n<=32) ELSE NULL END)
          INTO result_ FROM numbered;
    ELSE
        WITH selected AS (
            (SELECT id,invitee AS opponent,ruleset,template,expires_at,'outgoing' AS direction
              FROM tarvoka_online.invitations WHERE creator=p_actor AND status='pending'
              AND expires_at>statement_timestamp() AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            UNION ALL
            (SELECT id,creator AS opponent,ruleset,template,expires_at,'incoming' AS direction
              FROM tarvoka_online.invitations WHERE invitee=p_actor AND status='pending'
              AND expires_at>statement_timestamp() AND (p_after IS NULL OR id>p_after)
              ORDER BY id LIMIT 33)
            ORDER BY id LIMIT 33
        ), numbered AS (
            SELECT *,row_number() OVER (ORDER BY id) AS n FROM selected
        )
        SELECT jsonb_build_object('ok',true,
            'items',coalesce(jsonb_agg(jsonb_build_object('id',id,'opponent',opponent,'ruleset',ruleset,
                'template',template,'direction',direction,'expires_epoch',floor(extract(epoch FROM expires_at))::bigint)
                ORDER BY id) FILTER (WHERE n<=32),'[]'::jsonb),
            'next',CASE WHEN count(*)>32 THEN max(id::text COLLATE "C") FILTER (WHERE n<=32) ELSE NULL END)
          INTO result_ FROM numbered;
    END IF;
    RETURN result_;
END;
$$;
REVOKE ALL ON FUNCTION tarvoka_online.list_inbox(uuid,text,uuid) FROM PUBLIC;
DO $$
DECLARE role_ text;
BEGIN
    FOREACH role_ IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_) THEN
            EXECUTE format('REVOKE ALL ON FUNCTION tarvoka_online.list_inbox(uuid,text,uuid) FROM %I',role_);
        END IF;
    END LOOP;
    IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
        EXECUTE 'GRANT EXECUTE ON FUNCTION tarvoka_online.list_inbox(uuid,text,uuid) TO service_role';
    END IF;
END;
$$;
COMMIT;
