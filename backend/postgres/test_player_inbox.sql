-- Isolated PostgreSQL acceptance, after migrations 001-004.
\set ON_ERROR_STOP on
DO $$
BEGIN
    IF has_function_privilege('anon','tarvoka_online.list_inbox(uuid,text,uuid)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.list_inbox(uuid,text,uuid)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.list_inbox(uuid,text,uuid)','EXECUTE') THEN
        RAISE EXCEPTION 'unexpected inbox privileges';
    END IF;
END;
$$;
BEGIN;
-- Use deterministic private QA identities; rollback all fixture data.
INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,revision,snapshot)
SELECT ('30000000-0000-0000-0001-'||lpad(n::text,12,'0'))::uuid,
       CASE WHEN n%2=0 THEN '30000000-0000-0000-0000-000000000001'::uuid ELSE '30000000-0000-0000-0000-000000000002'::uuid END,
       CASE WHEN n%2=0 THEN '30000000-0000-0000-0000-000000000002'::uuid ELSE '30000000-0000-0000-0000-000000000001'::uuid END,
       'qa-v1',n,'{"version":1,"faction":1.0,"winner":-1,"secret":"private"}'
FROM generate_series(1,34) n;
INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
VALUES ('30000000-0000-0000-0002-000000000001','30000000-0000-0000-0000-000000000002',
        '30000000-0000-0000-0000-000000000003','qa-v1','{"version":1,"faction":0,"winner":1}');
INSERT INTO tarvoka_online.invitations(id,creator,invitee,template,ruleset,snapshot,snapshot_digest,status,created_at,expires_at)
SELECT ('30000000-0000-0000-0003-'||lpad(n::text,12,'0'))::uuid,
       CASE WHEN n=2 THEN '30000000-0000-0000-0000-000000000002'::uuid ELSE '30000000-0000-0000-0000-000000000001'::uuid END,
       CASE WHEN n=2 THEN '30000000-0000-0000-0000-000000000001'::uuid ELSE '30000000-0000-0000-0000-000000000002'::uuid END,
       'map-v1','qa-v1',CASE WHEN n=4 THEN NULL ELSE '{}' END,sha256(convert_to('{}','UTF8')),
       CASE WHEN n=4 THEN 'cancelled' ELSE 'pending' END,
       statement_timestamp()-interval '2 days',
       CASE WHEN n=3 THEN statement_timestamp()-interval '1 day' ELSE statement_timestamp()+interval '1 day' END
FROM generate_series(1,4) n;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    a uuid:='30000000-0000-0000-0000-000000000001';
    b uuid:='30000000-0000-0000-0000-000000000002';
    stranger uuid:='30000000-0000-0000-0000-000000000004';
    first_ jsonb;
    second_ jsonb;
    invites_ jsonb;
    item_ jsonb;
BEGIN
    first_:=tarvoka_online.list_inbox(a,'matches',NULL);
    second_:=tarvoka_online.list_inbox(a,'matches',(first_->>'next')::uuid);
    IF jsonb_array_length(first_->'items')<>32
       OR first_->>'next'<>'30000000-0000-0000-0001-000000000032'
       OR jsonb_array_length(second_->'items')<>2
       OR second_->'next'<>'null'::jsonb
       OR second_->'items'->0->>'id'<>'30000000-0000-0000-0001-000000000033' THEN
        RAISE EXCEPTION 'incorrect inbox pagination';
    END IF;
    FOR item_ IN SELECT value FROM jsonb_array_elements((first_->'items')||(second_->'items')) LOOP
        IF (SELECT count(*) FROM jsonb_object_keys(item_))<>7
           OR NOT (item_ ?& ARRAY['id','opponent','ruleset','revision','seat','active_seat','winner'])
           OR item_->>'opponent'<>b::text OR item_->>'active_seat'<>'1'
           OR item_->>'winner'<>'-1'
           OR (item_->>'seat')::int<>(item_->>'revision')::int%2 THEN
            RAISE EXCEPTION 'bad or private match summary';
        END IF;
    END LOOP;
    invites_:=tarvoka_online.list_inbox(a,'invitations',NULL);
    IF jsonb_array_length(invites_->'items')<>2 OR invites_->'next'<>'null'::jsonb
       OR invites_->'items'->0->>'direction'<>'outgoing'
       OR invites_->'items'->1->>'direction'<>'incoming' THEN
        RAISE EXCEPTION 'incorrect pending invitations';
    END IF;
    FOR item_ IN SELECT value FROM jsonb_array_elements(invites_->'items') LOOP
        IF (SELECT count(*) FROM jsonb_object_keys(item_))<>6
           OR NOT (item_ ?& ARRAY['id','opponent','ruleset','template','direction','expires_epoch'])
           OR item_->>'opponent'<>b::text THEN
            RAISE EXCEPTION 'bad or private invitation summary';
        END IF;
    END LOOP;
    IF tarvoka_online.list_inbox(stranger,'matches',NULL)<>'{"ok":true,"items":[],"next":null}'::jsonb
       OR tarvoka_online.list_inbox(stranger,'invitations',NULL)<>'{"ok":true,"items":[],"next":null}'::jsonb
       OR tarvoka_online.list_inbox(a,'public',NULL)<>'{"ok":false,"code":"invalid_request"}'::jsonb THEN
        RAISE EXCEPTION 'scope violation';
    END IF;
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS player inbox: private scopes, metadata, expiry and keyset pagination';
