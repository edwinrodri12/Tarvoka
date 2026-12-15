-- Isolated disposable database, no production operations.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_function_privilege('service_role','tarvoka_online.expire_lobby_batch(integer)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.storage_summary()','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.storage_summary()','EXECUTE')
       OR has_table_privilege('tarvoka_online_maintenance','tarvoka_online.matches','SELECT')
       OR has_table_privilege('tarvoka_online_maintenance','tarvoka_online.invitations','UPDATE')
       OR NOT has_function_privilege('tarvoka_online_maintenance','tarvoka_online.expire_lobby_batch(integer)','EXECUTE')
    THEN RAISE EXCEPTION 'maintenance privilege isolation'; END IF;
END;
$$;
DO $$
DECLARE a uuid:='98000000-0000-0000-0000-000000000001';
    b uuid:='98000000-0000-0000-0000-000000000002';
    actor_ uuid; id_ uuid; start_ timestamptz; finish_ timestamptz;
    s text:='{"version":1,"faction":0,"winner":-1}';
BEGIN
    INSERT INTO tarvoka_online.ranked_seasons(id,ruleset,opens_at,closes_at,enabled)
      VALUES('maintenance_qa','maintenance-v1',clock_timestamp()-interval '1 day',clock_timestamp()+interval '1 day',true);
    FOR n IN 1..3 LOOP
        actor_:=('98000000-0000-0000-0000-'||lpad((20+n)::text,12,'0'))::uuid;
        PERFORM tarvoka_online.register_profile(actor_,'maint_qa_'||n,true);
        PERFORM tarvoka_online.ranked_consent(actor_,'maintenance-v1','maintenance_qa',true);
        start_:=CASE WHEN n=3 THEN clock_timestamp() ELSE to_timestamp(946684800+n*86400) END;
        finish_:=start_+interval '1 day';
        id_:=('98000000-0000-0000-0000-'||lpad((30+n)::text,12,'0'))::uuid;
        INSERT INTO tarvoka_online.invitations(id,creator,invitee,template,ruleset,snapshot,snapshot_digest,created_at,expires_at)
          VALUES(id_,a,b,'plain','maintenance-v1',s,sha256(convert_to(s,'UTF8')),start_,finish_);
        id_:=('98000000-0000-0000-0000-'||lpad((40+n)::text,12,'0'))::uuid;
        INSERT INTO tarvoka_online.public_tickets(id,actor,template,ruleset,mode,snapshot,digest,status,created_at,expires_at)
          VALUES(id_,actor_,'plain','maintenance-v1','room',s,sha256(convert_to(s,'UTF8')),'waiting',start_,finish_);
        id_:=('98000000-0000-0000-0000-'||lpad((50+n)::text,12,'0'))::uuid;
        INSERT INTO tarvoka_online.ranked_tickets(id,season,actor,template,digest,status,created_at,expires_at)
          VALUES(id_,'maintenance_qa',actor_,'plain',sha256(convert_to(s,'UTF8')),'waiting',start_,finish_);
    END LOOP;
END;
$$;
SET LOCAL ROLE tarvoka_online_maintenance;
DO $$
DECLARE v jsonb; bytes_ integer:=2*octet_length('{"version":1,"faction":0,"winner":-1}');
BEGIN
    IF tarvoka_online.expire_lobby_batch(0)->>'code'<>'invalid_request'
       OR tarvoka_online.expire_lobby_batch(257)->>'code'<>'invalid_request'
    THEN RAISE EXCEPTION 'batch limit'; END IF;
    v:=tarvoka_online.storage_summary();
    IF v->>'ok'<>'true' OR v->>'expired_count_cap'<>'1025' OR jsonb_array_length(v->'tables')<>18
       OR (v->'expired_pending_capped'->>'invitations')::integer<2
    THEN RAISE EXCEPTION 'storage summary %',v; END IF;
    v:=tarvoka_online.expire_lobby_batch(1);
    IF v IS DISTINCT FROM jsonb_build_object('ok',true,'invitations',1,'public_rooms',1,'ranked',1,'payload_bytes_removed',bytes_,'batch_limit_per_table',1)
    THEN RAISE EXCEPTION 'bounded sweep %',v; END IF;
    v:=tarvoka_online.expire_lobby_batch(1);
    IF v IS DISTINCT FROM jsonb_build_object('ok',true,'invitations',1,'public_rooms',1,'ranked',1,'payload_bytes_removed',bytes_,'batch_limit_per_table',1)
    THEN RAISE EXCEPTION 'second sweep %',v; END IF;
END;
$$;
RESET ROLE;
DO $$
BEGIN
    IF (SELECT count(*) FROM tarvoka_online.invitations WHERE ruleset='maintenance-v1' AND status='expired' AND snapshot IS NULL)<>2
       OR (SELECT count(*) FROM tarvoka_online.public_tickets WHERE ruleset='maintenance-v1' AND status='expired' AND snapshot IS NULL)<>2
       OR (SELECT count(*) FROM tarvoka_online.ranked_tickets WHERE season='maintenance_qa' AND status='expired')<>2
       OR (SELECT count(*) FROM tarvoka_online.invitations WHERE ruleset='maintenance-v1' AND status='pending' AND snapshot IS NOT NULL)<>1
       OR (SELECT count(*) FROM tarvoka_online.public_tickets WHERE ruleset='maintenance-v1' AND status='waiting' AND snapshot IS NOT NULL)<>1
       OR (SELECT count(*) FROM tarvoka_online.ranked_tickets WHERE season='maintenance_qa' AND status='waiting')<>1
       OR (SELECT count(*) FROM tarvoka_online.lobby_identifiers WHERE id::text LIKE '98000000-%')<>6
    THEN RAISE EXCEPTION 'live requests or replay identity damaged'; END IF;
END;
$$;
SET LOCAL ROLE service_role;
DO $$
DECLARE a uuid:='98000000-0000-0000-0000-000000000021';
    s text:='{"version":1,"faction":0,"winner":-1}';
BEGIN
    IF tarvoka_online.create_public_ticket('98000000-0000-0000-0000-000000000041',a,'plain','maintenance-v1','room',s)->>'code'<>'expired'
       OR tarvoka_online.enqueue_ranked('98000000-0000-0000-0000-000000000051',a,'maintenance-v1','maintenance_qa','plain',172800,s)->'ticket'->>'status'<>'expired'
    THEN RAISE EXCEPTION 'expired request recreated'; END IF;
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS storage maintenance: bounded cleanup, restricted role, live requests and replay tombstones';
