-- Isolated database QA, after 001 and 009. Never use production credentials.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.public_tickets','SELECT')
        OR has_table_privilege('authenticated','tarvoka_online.public_tickets','INSERT')
        OR has_function_privilege('anon','tarvoka_online.list_public_rooms(uuid,text,uuid)','EXECUTE')
        OR has_function_privilege('authenticated','tarvoka_online.create_public_ticket(uuid,uuid,text,text,text,text)','EXECUTE')
        OR NOT has_function_privilege('service_role','tarvoka_online.act_public_ticket(uuid,uuid,text,text)','EXECUTE') THEN
        RAISE EXCEPTION 'public room privileges';
    END IF;
END;
$$;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    a uuid:='90000000-0000-0000-0000-000000000001';
    b uuid:='90000000-0000-0000-0000-000000000002';
    c uuid:='90000000-0000-0000-0000-000000000003';
    x uuid:='90000000-0000-0000-0000-000000000010';
    y uuid:='90000000-0000-0000-0000-000000000011';
    z uuid:='90000000-0000-0000-0000-000000000012';
    v uuid:='90000000-0000-0000-0000-000000000013';
    s text:='{"version":1,"faction":0,"winner":-1}';
    receipt jsonb;
    listed jsonb;
BEGIN
    receipt:=tarvoka_online.create_public_ticket(x,a,'plain','qa-v1','room',s);
    IF receipt IS DISTINCT FROM jsonb_build_object('ok',true,'code','waiting','id',x) THEN RAISE EXCEPTION 'create: %',receipt; END IF;
    IF tarvoka_online.create_public_ticket(x,a,'plain','qa-v1','room',s) IS DISTINCT FROM receipt THEN RAISE EXCEPTION 'create replay'; END IF;
    IF tarvoka_online.create_public_ticket(x,b,'plain','qa-v1','room',s)->>'code'<>'unavailable' THEN RAISE EXCEPTION 'foreign ticket'; END IF;
    IF tarvoka_online.create_public_ticket(x,a,'plain','qa-v1','quick',s)->>'code'<>'room_conflict' THEN RAISE EXCEPTION 'mode conflict'; END IF;
    IF tarvoka_online.create_public_ticket(y,a,'plain','qa-v1','room',s)->>'code'<>'room_conflict' THEN RAISE EXCEPTION 'duplicate live ticket'; END IF;
    listed:=tarvoka_online.list_public_rooms(b,'qa-v1',NULL);
    IF jsonb_array_length(listed->'items')<>1 OR listed->'items'->0->>'id'<>x::text
       OR (listed->'items'->0)-'expires' IS DISTINCT FROM jsonb_build_object('id',x,'template','plain')
       OR listed->'next'<>'null'::jsonb THEN RAISE EXCEPTION 'room list privacy: %',listed; END IF;
    IF tarvoka_online.list_public_rooms(a,'qa-v1',NULL)->'items'<>'[]'::jsonb
       OR tarvoka_online.list_public_rooms(b,'other-rules',NULL)->'items'<>'[]'::jsonb THEN RAISE EXCEPTION 'list scope'; END IF;
    IF tarvoka_online.act_public_ticket(x,a,'qa-v1','join')->>'code'<>'unavailable'
       OR tarvoka_online.act_public_ticket(x,b,'qa-v1','cancel')->>'code'<>'unavailable' THEN RAISE EXCEPTION 'actor scope'; END IF;
    receipt:=tarvoka_online.act_public_ticket(x,b,'qa-v1','join');
    IF receipt IS DISTINCT FROM jsonb_build_object('ok',true,'code','matched','id',x,'match_id',x) THEN RAISE EXCEPTION 'join: %',receipt; END IF;
    IF tarvoka_online.act_public_ticket(x,b,'qa-v1','join') IS DISTINCT FROM receipt
       OR tarvoka_online.act_public_ticket(x,a,'qa-v1','cancel') IS DISTINCT FROM receipt
       OR tarvoka_online.act_public_ticket(x,c,'qa-v1','join')->>'code'<>'unavailable' THEN RAISE EXCEPTION 'join replay'; END IF;
    IF tarvoka_online.create_public_ticket(y,a,'plain','qa-v1','quick',s)->>'code'<>'waiting' THEN RAISE EXCEPTION 'quick wait'; END IF;
    IF tarvoka_online.list_public_rooms(b,'qa-v1',NULL)->'items'<>'[]'::jsonb THEN RAISE EXCEPTION 'quick privacy'; END IF;
    IF tarvoka_online.act_public_ticket(y,b,'qa-v1','join')->>'code'<>'unavailable' THEN RAISE EXCEPTION 'quick direct join'; END IF;
    IF tarvoka_online.create_public_ticket(z,b,'plain','qa-v1','quick',s||' ')->>'code'<>'waiting' THEN RAISE EXCEPTION 'snapshot version mismatch'; END IF;
    IF tarvoka_online.act_public_ticket(z,b,'qa-v1','cancel')->>'code'<>'cancelled' THEN RAISE EXCEPTION 'cancel'; END IF;
    IF tarvoka_online.create_public_ticket(z,b,'plain','qa-v1','quick',s||' ')->>'code'<>'cancelled' THEN RAISE EXCEPTION 'cancel tombstone'; END IF;
    receipt:=tarvoka_online.create_public_ticket(v,b,'plain','qa-v1','quick',s);
    IF receipt IS DISTINCT FROM jsonb_build_object('ok',true,'code','matched','id',v,'match_id',y) THEN RAISE EXCEPTION 'quick pairing: %',receipt; END IF;
    IF tarvoka_online.create_public_ticket(v,b,'plain','qa-v1','quick',s) IS DISTINCT FROM receipt
       OR tarvoka_online.act_public_ticket(y,a,'qa-v1','status')->>'match_id'<>y::text
       OR tarvoka_online.act_public_ticket(y,c,'qa-v1','status')->>'code'<>'unavailable' THEN RAISE EXCEPTION 'quick recovery'; END IF;
END;
$$;
RESET ROLE;
DO $$
BEGIN
    IF (SELECT count(*) FROM tarvoka_online.matches WHERE id IN ('90000000-0000-0000-0000-000000000010','90000000-0000-0000-0000-000000000011'))<>2
       OR EXISTS(SELECT 1 FROM tarvoka_online.public_tickets WHERE actor IN ('90000000-0000-0000-0000-000000000001','90000000-0000-0000-0000-000000000002') AND snapshot IS NOT NULL)
       OR EXISTS(SELECT 1 FROM tarvoka_online.matches WHERE id IN ('90000000-0000-0000-0000-000000000010','90000000-0000-0000-0000-000000000011') AND revision<>0) THEN RAISE EXCEPTION 'atomic pair persistence'; END IF;
END;
$$;
-- Expiry with no wall clock sleeps; owner changes a QA fixture only.
SELECT tarvoka_online.create_public_ticket('90000000-0000-0000-0000-000000000014','90000000-0000-0000-0000-000000000003','plain','qa-v1','room','{"version":1,"faction":0,"winner":-1}');
UPDATE tarvoka_online.public_tickets SET created_at=clock_timestamp()-interval '1 hour',expires_at=clock_timestamp()-interval '1 minute'
 WHERE id='90000000-0000-0000-0000-000000000014';
SET LOCAL ROLE service_role;
DO $$
BEGIN
    IF tarvoka_online.list_public_rooms('90000000-0000-0000-0000-000000000001','qa-v1',NULL)->'items'<>'[]'::jsonb
       OR tarvoka_online.act_public_ticket('90000000-0000-0000-0000-000000000014','90000000-0000-0000-0000-000000000003','qa-v1','status')->>'code'<>'expired' THEN RAISE EXCEPTION 'expiry'; END IF;
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS public rooms: permissions, public list, private scope, exact replay, pairing, cancellation and expiry';
