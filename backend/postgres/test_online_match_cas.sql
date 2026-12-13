\set ON_ERROR_STOP on

CREATE FUNCTION public.tarvoka_test_expect(actual jsonb, expected jsonb) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    IF actual IS DISTINCT FROM expected THEN
        RAISE EXCEPTION 'expected %, received %', expected, actual;
    END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.tarvoka_test_expect(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.tarvoka_test_expect(jsonb,jsonb) TO service_role;

DO $$
BEGIN
    IF has_schema_privilege('anon','tarvoka_online','USAGE')
       OR has_schema_privilege('authenticated','tarvoka_online','USAGE')
       OR has_function_privilege('anon','tarvoka_online.commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text)','EXECUTE')
       OR has_function_privilege('anon','tarvoka_online.prepare_order(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.load_match_for_actor(uuid,uuid)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.prepare_order(uuid,uuid,uuid,text,bigint,text)','EXECUTE')
       OR has_table_privilege('service_role','tarvoka_online.matches','SELECT')
       OR has_table_privilege('service_role','tarvoka_online.matches','UPDATE')
       OR has_table_privilege('service_role','tarvoka_online.accepted_orders','INSERT')
       OR has_column_privilege('service_role','tarvoka_online.matches','revision','INSERT')
       OR NOT has_column_privilege('service_role','tarvoka_online.matches','snapshot','INSERT') THEN
        RAISE EXCEPTION 'unexpected database privileges';
    END IF;
END;
$$;

-- Only fixture snapshots: the SQL layer verifies envelope authority,
-- while Godot's SaveCodec and BattleSession verify tactical content.
SET ROLE service_role;
INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot) VALUES
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000011','godot-test-v1','{"version":1,"faction":0,"winner":-1}');

-- Scoped read and preflight: raw snapshots are worker-only.
SELECT public.tarvoka_test_expect(tarvoka_online.load_match_for_actor(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000099'),
 '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_test_expect(tarvoka_online.load_match_for_actor(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011'),
 '{"ok":true,"code":"ready","revision":0,"ruleset":"godot-test-v1","seat":1,"snapshot":"{\"version\":1,\"faction\":0,\"winner\":-1}"}');
SELECT public.tarvoka_test_expect(tarvoka_online.prepare_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1'),
 '{"ok":true,"code":"ready","revision":0,"seat":0,"snapshot":"{\"version\":1,\"faction\":0,\"winner\":-1}"}');
SELECT public.tarvoka_test_expect(tarvoka_online.prepare_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1'),
 '{"ok":false,"code":"not_available","revision":0}');

-- Unknown match and nonmember return same generic result.
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{}'),
 '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000099',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{}'),
 '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{}'),
 '{"ok":false,"code":"not_available","revision":0}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'wrong-ruleset','{}'),
 '{"ok":false,"code":"ruleset_mismatch"}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{bad'),
 '{"ok":false,"code":"invalid_transition"}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{"version":1,"faction":2,"winner":-1}'),
 '{"ok":false,"code":"invalid_transition"}');

-- PostgreSQL JSONB rejects escaped NUL even in otherwise valid JSON.
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{"version":1,"faction":0,"winner":-1,"bad":"\u0000"}'),
 '{"ok":false,"code":"invalid_transition"}');

-- Commit a valid envelope and retry after the turn changed.
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1','{"version":1,"faction":1.0,"winner":-1}'),
 '{"ok":true,"code":"accepted","revision":1}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1',NULL),
 '{"ok":true,"code":"accepted","revision":1}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('b',64),0,'godot-test-v1',NULL),
 '{"ok":false,"code":"request_id_conflict"}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000101',repeat('a',64),0,'godot-test-v1',NULL),
 '{"ok":false,"code":"stale_revision","revision":1}');

-- Preflight replay wins even though the actor's turn has ended.
SELECT public.tarvoka_test_expect(tarvoka_online.prepare_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('a',64),0,'godot-test-v1'),
 '{"ok":true,"code":"accepted","revision":1}');
SELECT public.tarvoka_test_expect(tarvoka_online.prepare_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000100',repeat('b',64),0,'godot-test-v1'),
 '{"ok":false,"code":"request_id_conflict"}');
SELECT public.tarvoka_test_expect(tarvoka_online.prepare_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000010',
 '00000000-0000-0000-0000-000000000101',repeat('a',64),0,'godot-test-v1'),
 '{"ok":false,"code":"stale_revision","revision":1}');

-- Transaction rollback must remove BOTH state and receipt.
BEGIN;
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',
 '00000000-0000-0000-0000-000000000102',repeat('c',64),1,'godot-test-v1','{"version":1,"faction":1,"winner":1}'),
 '{"ok":true,"code":"accepted","revision":2}');
ROLLBACK;
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',
 '00000000-0000-0000-0000-000000000102',repeat('d',64),1,'godot-test-v1','{"version":1,"faction":1,"winner":1}'),
 '{"ok":true,"code":"accepted","revision":2}');
SELECT public.tarvoka_test_expect(tarvoka_online.commit_accepted_order(
 '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011',
 '00000000-0000-0000-0000-000000000103',repeat('e',64),2,'godot-test-v1','{"version":1,"faction":0,"winner":-1}'),
 '{"ok":false,"code":"not_available","revision":2}');
RESET ROLE;

DO $$
BEGIN
    IF (SELECT revision FROM tarvoka_online.matches WHERE id='00000000-0000-0000-0000-000000000001') <> 2
       OR (SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id='00000000-0000-0000-0000-000000000001') <> 2 THEN
        RAISE EXCEPTION 'inconsistent state and receipts';
    END IF;
END;
$$;

DROP FUNCTION public.tarvoka_test_expect(jsonb,jsonb);
SELECT 'PASS online postgres: permissions, CAS, replay, rollback and terminal authority';
