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
    IF tarvoka_online.get_profile(a)<>unavailable
       OR tarvoka_online.lookup_profile(a,'qa_rival')<>unavailable
       OR tarvoka_online.register_profile(a,'QA_invalid',false)<>'{"ok":false,"code":"invalid_request"}'::jsonb
       OR tarvoka_online.register_profile(a,'qa_creator',false)<>'{"ok":true,"handle":"qa_creator","discoverable":false}'::jsonb
       OR tarvoka_online.register_profile(b,'qa_creator',true)<>'{"ok":false,"code":"handle_taken"}'::jsonb
       OR tarvoka_online.register_profile(a,'qa_changed',true)<>'{"ok":false,"code":"handle_immutable"}'::jsonb
       OR tarvoka_online.get_profile(a)<>'{"ok":true,"handle":"qa_creator","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'profile registration or immutability failure';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',false)<>'{"ok":true,"handle":"qa_rival","discoverable":false}'::jsonb
       OR tarvoka_online.lookup_profile(a,'qa_rival')<>unavailable THEN
        RAISE EXCEPTION 'private profile leaked';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',true)<>'{"ok":true,"handle":"qa_rival","discoverable":true}'::jsonb
       OR tarvoka_online.lookup_profile(a,'qa_rival')<>jsonb_build_object('ok',true,'handle','qa_rival','player_id',b)
       OR tarvoka_online.lookup_profile(stranger,'qa_rival')<>unavailable
       OR tarvoka_online.lookup_profile(b,'qa_rival')<>unavailable
       OR tarvoka_online.lookup_profile(a,'QA_RIVAL')<>unavailable
       OR tarvoka_online.lookup_profile(a,'qa_%')<>unavailable THEN
        RAISE EXCEPTION 'exact lookup or actor scope failure';
    END IF;
    IF tarvoka_online.register_profile(b,'qa_rival',false)<>'{"ok":true,"handle":"qa_rival","discoverable":false}'::jsonb
       OR tarvoka_online.lookup_profile(a,'qa_rival')<>unavailable
       OR tarvoka_online.register_profile(b,'qa_rival',false)<>'{"ok":true,"handle":"qa_rival","discoverable":false}'::jsonb THEN
        RAISE EXCEPTION 'opt-out or replay failure';
    END IF;
END;
$$;
RESET ROLE;
ROLLBACK;
SELECT 'PASS player directory: private profiles, unique handles, exact opt-in lookup and permissions';
