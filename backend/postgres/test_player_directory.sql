-- Isolated PostgreSQL acceptance after migrations 001-005.
\set ON_ERROR_STOP on
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.player_profiles','SELECT')
       OR has_table_privilege('service_role','tarvoka_online.player_profiles','INSERT')
       OR has_function_privilege('anon','tarvoka_online.lookup_profile(uuid,text)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.register_profile(uuid,text,boolean)','EXECUTE')
       OR NOT has_function_privilege('service_role','tarvoka_online.get_profile(uuid)','EXECUTE') THEN
        RAISE EXCEPTION 'unexpected directory privileges';
    END IF;
END;
$$;
BEGIN;
SET LOCAL ROLE service_role;
DO $$
DECLARE
    a uuid:='40000000-0000-0000-0000-000000000001';
    b uuid:='40000000-0000-0000-0000-000000000002';
    stranger uuid:='40000000-0000-0000-0000-000000000003';
    unavailable jsonb:='{"ok":false,"code":"unavailable"}';
BEGIN
    IF tarvoka_online.get_profile(a) IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 1 failed';
    END IF;
    IF tarvoka_online.lookup_profile(a,'qa_rival') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 2 failed';
    END IF;
    IF tarvoka_online.register_profile(a,'QA_invalid',false) IS DISTINCT FROM '{"ok":false,"code":"invalid_request"}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 3 failed';
    END IF;
    IF tarvoka_online.register_profile(a,'qa_creator',false) IS DISTINCT FROM '{"ok":true,"handle":"qa_creator","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 4 failed';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_creator',true) IS DISTINCT FROM '{"ok":false,"code":"handle_taken"}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 5 failed';
    END IF;
    IF tarvoka_online.register_profile(a,'qa_changed',true) IS DISTINCT FROM '{"ok":false,"code":"handle_immutable"}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 6 failed';
    END IF;
    IF tarvoka_online.get_profile(a) IS DISTINCT FROM '{"ok":true,"handle":"qa_creator","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 7 failed';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',false) IS DISTINCT FROM '{"ok":true,"handle":"qa_rival","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 8 failed';
    END IF;
    IF tarvoka_online.lookup_profile(a,'qa_rival') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 9 failed';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',true) IS DISTINCT FROM '{"ok":true,"handle":"qa_rival","discoverable":true}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 10 failed';
    END IF;
    IF tarvoka_online.lookup_profile(a,'qa_rival') IS DISTINCT FROM jsonb_build_object('ok',true,'handle','qa_rival','player_id',b) THEN
        RAISE EXCEPTION 'directory fixture assertion 11 failed';
    END IF;
    IF tarvoka_online.lookup_profile(stranger,'qa_rival') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 12 failed';
    END IF;
    IF tarvoka_online.lookup_profile(b,'qa_rival') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 13 failed';
    END IF;
    IF tarvoka_online.lookup_profile(a,'QA_RIVAL') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 14 failed';
    END IF;
    IF tarvoka_online.lookup_profile(a,'qa_%') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 15 failed';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',false) IS DISTINCT FROM '{"ok":true,"handle":"qa_rival","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 16 failed';
    END IF;
    IF tarvoka_online.lookup_profile(a,'qa_rival') IS DISTINCT FROM unavailable THEN
        RAISE EXCEPTION 'directory fixture assertion 17 failed';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',false) IS DISTINCT FROM '{"ok":true,"handle":"qa_rival","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'directory fixture assertion 18 failed';
    END IF;
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS player directory: private profiles, unique handles, exact opt-in lookup and permissions';
