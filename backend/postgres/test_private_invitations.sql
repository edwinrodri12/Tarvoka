-- Execute only on fresh isolated QA database after migrations 001-003.
\set ON_ERROR_STOP on
DO $$
BEGIN
    IF has_table_privilege('service_role','tarvoka_online.invitations','SELECT')
       OR has_table_privilege('service_role','tarvoka_online.invitations','INSERT')
       OR has_function_privilege('anon','tarvoka_online.create_invitation(uuid,uuid,uuid,text,text,text)','EXECUTE')
       OR has_function_privilege('authenticated','tarvoka_online.act_invitation(uuid,uuid,text)','EXECUTE') THEN
        RAISE EXCEPTION 'unexpected invitation privileges';
    END IF;
END;
$$;
CREATE FUNCTION public.tarvoka_invite_qa(actual jsonb, expected jsonb) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    IF actual IS DISTINCT FROM expected THEN
        RAISE EXCEPTION 'expected %, received %',expected,actual;
    END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.tarvoka_invite_qa(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.tarvoka_invite_qa(jsonb,jsonb) TO service_role;

-- Distinct fixture UUID namespace from existing CAS tests.
\set a '10000000-0000-0000-0000-000000000001'
\set b '10000000-0000-0000-0000-000000000002'
\set stranger '10000000-0000-0000-0000-000000000003'
\set i '10000000-0000-0000-0000-000000000010'
\set c '10000000-0000-0000-0000-000000000011'
\set expired '10000000-0000-0000-0000-000000000012'
\set snapshot '{"version":1,"faction":0,"winner":-1}'
SET ROLE service_role;
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'i',:'a',:'b','map-v1','rules-v1',:'snapshot'),
    jsonb_build_object('ok',true,'code','pending','invitation_id',:'i'));
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'i',:'a',:'b','map-v1','rules-v1',:'snapshot'),
    jsonb_build_object('ok',true,'code','pending','invitation_id',:'i'));
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'i',:'a',:'stranger','map-v1','rules-v1',:'snapshot'),
    '{"ok":false,"code":"invitation_conflict"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'i',:'stranger',:'b','map-v1','rules-v1',:'snapshot'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.load_match_for_actor(:'i',:'a'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'stranger','join'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'a','join'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'b','cancel'),
    '{"ok":false,"code":"unavailable"}');
BEGIN;
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'b','join'),
    jsonb_build_object('ok',true,'code','joined','invitation_id',:'i','match_id',:'i'));
ROLLBACK;
SELECT public.tarvoka_invite_qa(tarvoka_online.load_match_for_actor(:'i',:'a'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'b','join'),
    jsonb_build_object('ok',true,'code','joined','invitation_id',:'i','match_id',:'i'));
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'b','join'),
    jsonb_build_object('ok',true,'code','joined','invitation_id',:'i','match_id',:'i'));
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'i',:'a',:'b','map-v1','rules-v1',:'snapshot'),
    jsonb_build_object('ok',true,'code','joined','invitation_id',:'i','match_id',:'i'));
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'i',:'a','cancel'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.load_match_for_actor(:'i',:'b'),
    jsonb_build_object('ok',true,'code','ready','revision',0,'ruleset','rules-v1','seat',1,'snapshot',:'snapshot'));
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'c',:'a',:'b','map-v1','rules-v1',:'snapshot'),
    jsonb_build_object('ok',true,'code','pending','invitation_id',:'c'));
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'c',:'a','cancel'),
    jsonb_build_object('ok',true,'code','cancelled','invitation_id',:'c'));
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'c',:'a','cancel'),
    jsonb_build_object('ok',true,'code','cancelled','invitation_id',:'c'));
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'c',:'b','join'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'expired',:'a',:'b','map-v1','rules-v1',:'snapshot'),
    jsonb_build_object('ok',true,'code','pending','invitation_id',:'expired'));
RESET ROLE;
UPDATE tarvoka_online.invitations SET created_at=clock_timestamp()-interval '2 days',
 expires_at=clock_timestamp()-interval '1 day' WHERE id=:'expired';
SET ROLE service_role;
SELECT public.tarvoka_invite_qa(tarvoka_online.act_invitation(:'expired',:'b','join'),
    '{"ok":false,"code":"unavailable"}');
SELECT public.tarvoka_invite_qa(tarvoka_online.create_invitation(:'expired',:'a',:'b','map-v1','rules-v1',:'snapshot'),
    '{"ok":false,"code":"unavailable"}');
RESET ROLE;
SELECT public.tarvoka_invite_qa(
    (SELECT jsonb_build_object('status',status,'released',snapshot IS NULL) FROM tarvoka_online.invitations WHERE id=:'expired'),
    '{"status":"expired","released":true}');
DO $$
BEGIN
    IF (SELECT count(*) FROM tarvoka_online.matches WHERE id::text LIKE '10000000-%')<>1
       OR (SELECT count(*) FROM tarvoka_online.invitations WHERE status IN ('joined','cancelled','expired') AND snapshot IS NOT NULL)<>0 THEN
        RAISE EXCEPTION 'inconsistent invitation state';
    END IF;
END;
$$;
-- Quota checks: 16 outstanding, 64 creations per rolling day, and
-- replay of an existing ID must remain possible even at the limit.
DO $$
DECLARE
    creator_ uuid:='20000000-0000-0000-0000-000000000001';
    invitee_ uuid:='20000000-0000-0000-0000-000000000002';
    id_ uuid;
    result_ jsonb;
    state_ text:='{"version":1,"faction":0,"winner":-1}';
BEGIN
    FOR i IN 1..64 LOOP
        id_:=('20000000-0000-0000-0001-'||lpad(i::text,12,'0'))::uuid;
        result_:=tarvoka_online.create_invitation(id_,creator_,invitee_,'map-v1','rules-v1',state_);
        IF result_->>'code'<>'pending' THEN
            RAISE EXCEPTION 'creation unexpectedly rejected at %',i;
        END IF;
        IF i=16 THEN
            PERFORM public.tarvoka_invite_qa(
                tarvoka_online.create_invitation('20000000-0000-0000-0002-000000000001',creator_,invitee_,'map-v1','rules-v1',state_),
                '{"ok":false,"code":"invitation_limit"}');
            PERFORM public.tarvoka_invite_qa(
                tarvoka_online.create_invitation(id_,creator_,invitee_,'map-v1','rules-v1',state_),
                jsonb_build_object('ok',true,'code','pending','invitation_id',id_));
            UPDATE tarvoka_online.invitations SET status='cancelled',snapshot=NULL WHERE creator=creator_;
        ELSIF i>16 THEN
            PERFORM tarvoka_online.act_invitation(id_,creator_,'cancel');
        END IF;
    END LOOP;
    PERFORM public.tarvoka_invite_qa(
        tarvoka_online.create_invitation('20000000-0000-0000-0002-000000000002',creator_,invitee_,'map-v1','rules-v1',state_),
        '{"ok":false,"code":"invitation_limit"}');
END;
$$;
DROP FUNCTION public.tarvoka_invite_qa(jsonb,jsonb);
SELECT 'PASS private invitations: permissions, identity, replay, rollback, cancellation and expiry';
