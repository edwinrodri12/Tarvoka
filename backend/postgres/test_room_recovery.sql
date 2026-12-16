-- Isolated QA after migrations 001-010.
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.lobby_identifiers','SELECT')
       OR has_function_privilege('authenticated','tarvoka_online.recover_public_ticket(uuid,text)','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.reserve_lobby_id()','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.recover_public_ticket(uuid,text)','EXECUTE')
    THEN RAISE EXCEPTION 'recovery privileges'; END IF;
END;
$$;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    a uuid:='91000000-0000-0000-0000-000000000001';
    b uuid:='91000000-0000-0000-0000-000000000002';
    x uuid:='91000000-0000-0000-0000-000000000010';
    y uuid:='91000000-0000-0000-0000-000000000011';
    s text:='{"version":1,"faction":0,"winner":-1}';
BEGIN
    IF tarvoka_online.create_public_ticket(x,a,'plain','qa-v1','quick',s)->>'code'<>'waiting' THEN RAISE EXCEPTION 'create'; END IF;
    IF tarvoka_online.recover_public_ticket(a,'qa-v1') IS DISTINCT FROM jsonb_build_object('ok',true,'ticket',jsonb_build_object('id',x,'template','plain','mode','quick')) THEN RAISE EXCEPTION 'recover'; END IF;
    IF tarvoka_online.recover_public_ticket(b,'qa-v1')->'ticket'<>'null'::jsonb OR tarvoka_online.recover_public_ticket(a,'other')->'ticket'<>'null'::jsonb THEN RAISE EXCEPTION 'scope'; END IF;
    BEGIN
        PERFORM tarvoka_online.create_invitation(x,b,a,'plain','qa-v1',s);
        RAISE EXCEPTION 'cross namespace collision accepted';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    IF tarvoka_online.create_invitation(y,b,a,'plain','qa-v1',s)->>'code'<>'pending' THEN RAISE EXCEPTION 'invite'; END IF;
    BEGIN
        -- Use a different ruleset to avoid quick pairing.
        PERFORM tarvoka_online.create_public_ticket(y,b,'plain','other','room',s);
        RAISE EXCEPTION 'reverse namespace collision accepted';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    IF tarvoka_online.act_public_ticket(x,a,'qa-v1','cancel')->>'code'<>'cancelled'
       OR tarvoka_online.recover_public_ticket(a,'qa-v1')->'ticket'<>'null'::jsonb THEN RAISE EXCEPTION 'cancel recovery'; END IF;
    IF tarvoka_online.create_public_ticket(x,a,'plain','qa-v1','quick',s)->>'code'<>'cancelled' THEN RAISE EXCEPTION 'replay'; END IF;
END;
$$;
RESET ROLE;
SELECT tarvoka_online.create_public_ticket('91000000-0000-0000-0000-000000000012','91000000-0000-0000-0000-000000000001','plain','qa-v1','room','{"version":1,"faction":0,"winner":-1}');
UPDATE tarvoka_online.public_tickets SET created_at=clock_timestamp()-interval '1 hour',expires_at=clock_timestamp()-interval '1 minute' WHERE id='91000000-0000-0000-0000-000000000012';
SET LOCAL ROLE service_role;
DO $$
BEGIN
    IF tarvoka_online.recover_public_ticket('91000000-0000-0000-0000-000000000001','qa-v1')->'ticket'<>'null'::jsonb THEN RAISE EXCEPTION 'expired recovery'; END IF;
END;
$$;
RESET ROLE;
DO $$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM tarvoka_online.public_tickets WHERE id='91000000-0000-0000-0000-000000000012' AND status='expired' AND snapshot IS NULL) THEN RAISE EXCEPTION 'expiry cleanup'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS room recovery: owner scope, restart discovery, expiry and cross-lobby namespace isolation';
