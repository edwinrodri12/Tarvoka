"""Explicit server composition; no listener, provisioning, credentials or migration writes."""
from contextlib import contextmanager
import json
from pathlib import Path
import re
import subprocess
from types import MappingProxyType
from urllib.parse import urlsplit

from authority_worker import PostgresStore
from http_adapter import MatchWSGI
from invitation_service import Invitations, TEMPLATE
from map_admission import NativeMapValidator, unique_object, reject_constant
from match_service import Admission, MatchService
from player_directory import PlayerDirectory
from player_inbox import PlayerInbox
from public_rooms import PublicRooms
from ranked_service import RankedService
from projection_worker import validate_view
from token_verifier import TokenVerifier
from workshop_feedback import FeedbackStore, WorkshopFeedback
from workshop_http import WorkshopHTTP
from workshop_service import RULESET, WorkshopService, WorkshopStore

MAX_MANIFEST = 10 * 1024 * 1024
MAX_TEMPLATES = 8
ROLE_QUERY = ("SELECT current_user::text, rolsuper, rolcreaterole, rolcreatedb, rolreplication "
              "FROM pg_catalog.pg_roles WHERE rolname=current_user")
CORE_FUNCTIONS = (
    'commit_accepted_order(uuid,uuid,uuid,text,bigint,text,text)',
    'surrender_match(uuid,uuid,uuid,text,bigint,text)',
    'claim_timeout(uuid,uuid,uuid,text,bigint,text)',
    'prepare_order(uuid,uuid,uuid,text,bigint,text)', 'load_match_for_actor(uuid,uuid)',
    'create_invitation(uuid,uuid,uuid,text,text,text)', 'act_invitation(uuid,uuid,text)',
    'list_inbox(uuid,text,uuid)', 'list_match_history(uuid,uuid)', 'get_profile(uuid)',
    'register_profile(uuid,text,boolean)', 'lookup_profile(uuid,text)',
)
RANKED_FUNCTIONS = ('ranked_view(uuid,text)','ranked_consent(uuid,text,text,boolean)',
    'ranked_queue_context(uuid,text)','enqueue_ranked(uuid,uuid,text,text,text,integer,text)','cancel_ranked_ticket(uuid,uuid,text)')
ROOM_FUNCTIONS = (
    "create_public_ticket(uuid,uuid,text,text,text,text)", "act_public_ticket(uuid,uuid,text,text)",
    "list_public_rooms(uuid,text,uuid)", "recover_public_ticket(uuid,text)",
)
WORKSHOP_FUNCTIONS = (
    'submit_workshop_map(uuid,uuid,text,text,text)', 'get_workshop_submission(uuid,uuid)',
    'withdraw_workshop_map(uuid,uuid)', 'list_workshop_maps(text,uuid)',
    'search_workshop_maps(text,text,integer,uuid)',
    'download_workshop_map(text,uuid)', 'list_own_workshop_submissions(uuid,text,uuid)',
    'get_workshop_rating(uuid,text,uuid)', 'rate_workshop_map(uuid,text,uuid,integer)',
    'report_workshop_map(uuid,text,uuid,text)',
)
REVIEW_FUNCTIONS = (
    'review_workshop_map(uuid,text)', 'inspect_workshop_map(uuid)', 'list_workshop_review(uuid)',
    'inspect_workshop_reports(uuid)', 'list_workshop_reports(uuid)', 'resolve_workshop_reports(uuid)',
)
WORKSHOP_TABLES = ('workshop_submissions','workshop_reports','workshop_ratings','workshop_rating_totals')
WORKSHOP_ROLE_QUERY = """SELECT
    pg_has_role(current_user,'tarvoka_workshop_reviewer','MEMBER'),
    EXISTS (SELECT 1 FROM unnest(%s::text[]) AS f(signature)
            WHERE coalesce(has_function_privilege(current_user,to_regprocedure(signature),'EXECUTE'),false)),
    EXISTS (SELECT 1 FROM unnest(%s::text[]) AS t(name)
            WHERE coalesce(has_table_privilege(current_user,to_regclass(name),'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),false))"""
SCHEMA_QUERY = """SELECT has_schema_privilege(current_user,'tarvoka_online','USAGE'),
    (SELECT bool_and(coalesce(has_function_privilege(current_user,to_regprocedure(signature),'EXECUTE'),false))
     FROM unnest(%s::text[]) AS f(signature))"""


def qualified(names):
    return ['tarvoka_online.'+name for name in names]


def _json(raw):
    return json.loads(raw, object_pairs_hook=unique_object, parse_constant=reject_constant)


def manifest(raw):
    """Parse an operator-owned local manifest, never a request payload."""
    if type(raw) is not bytes or not 2 <= len(raw) <= MAX_MANIFEST:
        raise ValueError('manifest size')
    try:
        data = _json(raw.decode('utf-8'))
        fields = {'version','ruleset','issuer','audience','keys','templates','workshop_enabled'}
        if type(data) is not dict or not fields.issubset(data) or not set(data).issubset(fields | {'public_rooms_enabled','ranked_enabled'}):
            raise ValueError('manifest fields')
        if type(data.get('public_rooms_enabled', False)) is not bool or type(data.get('ranked_enabled',False)) is not bool:
            raise ValueError('public rooms flag')
        if type(data['version']) is not int or data['version'] != 1 or type(data['workshop_enabled']) is not bool:
            raise ValueError('manifest version or feature flag')
        if type(data['ruleset']) is not str or not RULESET.fullmatch(data['ruleset']):
            raise ValueError('ruleset')
        issuer, audience = data['issuer'], data['audience']
        if type(issuer) is not str or not 1 <= len(issuer) <= 512 or any(ch.isspace() for ch in issuer):
            raise ValueError('issuer')
        parsed = urlsplit(issuer)
        if parsed.scheme != 'https' or not parsed.hostname or parsed.username is not None or parsed.password is not None or parsed.query or parsed.fragment or parsed.port not in (None,443):
            raise ValueError('issuer')
        if type(audience) is not str or not 1 <= len(audience) <= 128:
            raise ValueError('audience')
        keys = data['keys']
        if type(keys) is not dict or not 1 <= len(keys) <= 16:
            raise ValueError('keys')
        for kid, item in keys.items():
            if type(item) is not dict or set(item) != {'alg','pem'} or item['alg'] not in ('RS256','ES256') or type(item['pem']) is not str or not 1 <= len(item['pem']) <= 16384:
                raise ValueError('key')
            keys[kid] = (item['alg'], item['pem'].encode('ascii'))
        templates = data['templates']
        if type(templates) is not dict or not 1 <= len(templates) <= MAX_TEMPLATES:
            raise ValueError('templates')
        for name, snapshot in templates.items():
            if not TEMPLATE.fullmatch(name) or type(snapshot) is not str or not 2 <= len(snapshot.encode('utf-8')) <= 1048576:
                raise ValueError('template')
            state = _json(snapshot)
            if type(state) is not dict or any(type(state.get(k)) is not int or state[k] != v for k,v in (('version',1),('faction',0),('winner',-1))):
                raise ValueError('template must be initial state')
        return data
    except (ValueError, TypeError, ArithmeticError, RecursionError):
        raise ValueError('invalid server manifest') from None


def read_manifest(path):
    path = Path(path)
    if not path.is_file():
        raise ValueError('manifest file required')
    with path.open('rb') as source:
        return source.read(MAX_MANIFEST + 1)


def checked_connection(connect, workshop_enabled):
    """Require the trusted factory to assume service_role, never elevate it."""
    conn = connect()
    try:
        with conn.cursor() as cursor:
            cursor.execute(ROLE_QUERY, ())
            role = cursor.fetchone()
            if role is None or tuple(role) != ('service_role',False,False,False,False):
                raise RuntimeError('unexpected database role')
            if workshop_enabled:
                cursor.execute(WORKSHOP_ROLE_QUERY, (qualified(REVIEW_FUNCTIONS),qualified(WORKSHOP_TABLES)))
                permissions = cursor.fetchone()
                if permissions is None or tuple(permissions) != (False,False,False):
                    raise RuntimeError('unexpected Workshop privileges')
        return conn
    except BaseException:
        conn.close()
        raise


def validate_templates(engine, templates):
    # Operator-supplied initial snapshots only; never use player uploads here.
    for snapshot in templates.values():
        for seat in (0,1):
            receipt = engine.view(snapshot, seat, 0)
            if (type(receipt) is not dict or set(receipt) != {'ok','view'} or receipt['ok'] is not True
                    or not validate_view(receipt['view'],0,seat)):
                raise ValueError('invalid scenario template')
            view = receipt['view']
            if view['active_seat'] != 0 or view['winner'] != -1 or not any(u['faction']==seat and u['hp']>0 for u in view['units']):
                raise ValueError('invalid initial scenario')


def compose_application(raw, connect, engine, map_validator=None):
    """Caller owns the engine and supplies a timeout-bounded DB factory.

    Returns a WSGI app, not a server. No implicit DSN or public routes to review.
    """
    data = manifest(raw)
    verifier = TokenVerifier(issuer=data['issuer'],audience=data['audience'],public_keys=data['keys'])
    enabled = data['workshop_enabled']
    rooms_enabled = data.get('public_rooms_enabled', False)
    ranked_enabled = data.get('ranked_enabled',False)
    if not callable(connect) or (enabled and not callable(map_validator)):
        raise ValueError('missing runtime dependency')
    def service_connection():
        return checked_connection(connect, enabled)
    # Fail startup on an unexpected role rather than accepting the first request.
    probe = service_connection()
    try:
        required = CORE_FUNCTIONS + (WORKSHOP_FUNCTIONS if enabled else ()) + (ROOM_FUNCTIONS if rooms_enabled else ()) + (RANKED_FUNCTIONS if ranked_enabled else ())
        with probe.cursor() as cursor:
            cursor.execute(SCHEMA_QUERY, (qualified(required),))
            row = cursor.fetchone()
            if row is None or tuple(row) != (True,True):
                raise RuntimeError('required schema privileges unavailable')
    finally:
        try:
            probe.rollback()
        finally:
            probe.close()
    catalogue = MappingProxyType(data['templates'].copy())
    validate_templates(engine, catalogue)
    store = PostgresStore(service_connection)
    ruleset = data['ruleset']
    shared = Admission(concurrent=4)
    match = MatchService(store,engine,verifier,ruleset,admission=shared,
                         invitations=Invitations(store,catalogue,ruleset),
                         inbox=PlayerInbox(store),directory=PlayerDirectory(store),
                         rooms=PublicRooms(store,catalogue,ruleset) if rooms_enabled else None,
                         ranked=RankedService(store,ruleset,catalogue) if ranked_enabled else None)
    workshop = None
    if enabled:
        workshop = WorkshopHTTP(WorkshopService(WorkshopStore(store._call),map_validator,ruleset),
                                verifier,admission=shared,
                                feedback=WorkshopFeedback(FeedbackStore(store._call),ruleset))
    return MatchWSGI(match,workshop)


@contextmanager
def native_application(raw, connect, binary, root, workers=2):
    """Own a bounded Godot pool for the enclosing process lifecycle."""
    from persistent_engine import PersistentEngine
    binary, root = Path(binary).resolve(), Path(root).resolve()
    scripts = ('PersistentOrderWorkerV1.gd','TrustedMapAdmissionV1.gd')
    if not binary.is_file() or not (root/'project.godot').is_file() or any(not (root/'scripts/online'/s).is_file() for s in scripts):
        raise ValueError('native runtime files required')
    version = subprocess.run([str(binary),'--version'],capture_output=True,text=True,timeout=5,check=True)
    if not re.match(r'^4\.3\.stable(?:\.|\s|$)',version.stdout):
        raise ValueError('Godot 4.3 stable required')
    command = [str(binary),'--headless','--max-fps','60','--path',str(root),'--script']
    validator = NativeMapValidator([*command,'res://scripts/online/'+scripts[1],'--'])
    with PersistentEngine([*command,'res://scripts/online/'+scripts[0],'--'],size=workers) as engine:
        yield compose_application(raw,connect,engine,validator)
