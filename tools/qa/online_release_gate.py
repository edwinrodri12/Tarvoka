#!/usr/bin/env python3
"""Local, opt-in TARVOKA Online acceptance; no downloads or cloud access."""
import argparse
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]


@dataclass(frozen=True)
class Stage:
    name: str
    command: tuple
    cwd: Path
    timeout: int
    marker: str
    native: bool = False


def python_stages(root):
    backend = root / 'backend/postgres'
    groups = (
        ('backend-contracts', ('test_authority_worker', 'test_projection_worker', 'test_match_service', 'test_invitation_service', 'test_invitation_routes', 'test_player_inbox', 'test_player_directory', 'test_order_wire', 'test_psql_harness'), 77),
        ('backend-transport', ('test_token_verifier', 'test_http_adapter', 'test_directory_http', 'test_godot_process_engine', 'test_projection_process', 'test_boundary_hardening'), 36),
        ('backend-pool', ('test_persistent_engine',), 11),
    )
    stages = [Stage(name, (sys.executable, '-m', 'unittest', '-v', *modules), backend, 120, f'Ran {count} tests') for name, modules, count in groups]
    return stages + [
        Stage('tcp-client', (sys.executable, 'tests/test_online_client_framing.py'), root, 60, 'Ran 7 tests'),
        Stage('http-fixture', (sys.executable, 'tests/online_android_http_acceptance.py', '--self-test'), root, 60, 'Ran 3 tests'),
    ]


def native_stages(root, godot):
    base = (str(godot), '--headless', '--path', str(root), '--script')
    cases = (
        ('foundation', 'test_online_workshop_foundation.gd', 'PASS online workshop: map edits, JSON, authority, fog, revision, resume'),
        ('loopback', 'test_online_loopback.gd', 'PASS online loopback: two seats, split frames, replay, reconnect and editor'),
        ('editor', 'test_community_map_editor_screen.gd', 'PASS community map editor: screen, tile targeting, units and immutable drafts'),
        ('android-client', 'test_online_android_client.gd', 'PASS Android online client: routes, privacy, pagination, revision, retry and session isolation'),
        ('android-journal', 'test_online_pending_journal.gd', 'PASS Android pending journal: scoped restart, exact replay, staged recovery and corruption'),
    )
    stages = [Stage(name, (*base, 'res://tests/'+script), root, 90, marker, True) for name, script, marker in cases]
    harnesses = (
        ('independent-host', 'tests/online_process_acceptance.py', 'PASS online independent processes: authenticated clients and durable restart'),
        ('trusted-worker', 'tests/online_trusted_worker_acceptance.py', 'PASS trusted Godot worker: authority, snapshot transition, stale and turn'),
        ('persistent-pool', 'backend/postgres/test_persistent_godot_acceptance.py', 'PASS persistent Godot pool: reference parity, fresh authority, fault recovery and parallel isolation'),
        ('tactical-orders', 'tests/online_battle_http_acceptance.py', 'PASS tactical fixture: eleven HTTP exchanges, three unique orders and one exact retry'),
        ('android-http-restart', 'tests/online_android_http_acceptance.py', 'PASS Android online HTTP fixture: two processes, eight requests, one committed order and exact replay'),
    )
    return stages + [Stage(name, (sys.executable, script, '--godot', str(godot), '--root', str(root)), root, 240, marker, True) for name, script, marker in harnesses]


def database_stages(root, psql, godot):
    base = (str(psql), '-X', '-At', '-v', 'ON_ERROR_STOP=1')
    scripts = (
        ('db-cas', 'test_online_match_cas.sql', 'PASS online postgres: permissions, CAS, replay, rollback and terminal authority'),
        ('db-invitations', 'test_private_invitations.sql', 'PASS private invitations: permissions, identity, replay, rollback, cancellation and expiry'),
        ('db-inbox', 'test_player_inbox.sql', 'PASS player inbox: private scopes, metadata, expiry and keyset pagination'),
        ('db-directory', 'test_player_directory.sql', 'PASS player directory: private profiles, unique handles, exact opt-in lookup and permissions'),
    )
    stages = [Stage(name, (*base, '-f', 'backend/postgres/'+script), root, 90, marker) for name, script, marker in scripts]
    races = (
        ('db-cas-race', 'test_online_match_race.py', 'PASS online postgres race: distinct orders and exact duplicate receipt'),
        ('db-invitation-race', 'test_invitation_race.py', 'PASS private invitation races: duplicate join and join versus cancellation'),
        ('db-directory-race', 'test_player_directory_race.py', 'PASS player directory race: one owner per handle and replay'),
    )
    stages += [Stage(name, (sys.executable, 'backend/postgres/'+script), root, 90, marker) for name, script, marker in races]
    joint = Stage('joint', (sys.executable, 'backend/postgres/test_joint_online_acceptance.py', '--godot', str(godot), '--root', str(root), '--persistent'), root, 300, 'PASS joint online integration: Godot, PostgreSQL, privacy, replay and concurrent CAS', True)
    return stages, joint


def run_stage(stage, env, logdir):
    path = logdir / (stage.name + '.log')
    result = {'stage': stage.name, 'log': str(path), 'status': 'failed'}
    try:
        with path.open('wb') as log:
            proc = subprocess.run(stage.command, cwd=stage.cwd, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=stage.timeout, check=False)
        result['returncode'] = proc.returncode
        output = path.read_text(encoding='utf-8', errors='replace')
        if stage.marker.startswith('Ran '):
            receipt = bool(re.search(r'^'+re.escape(stage.marker)+r' in ', output, re.M)) and 'OK' in output.splitlines()
        else:
            receipt = stage.marker in output.splitlines()
        native_error = stage.native and any(x in output for x in ('SCRIPT ERROR:', 'ERROR:', 'Assertion failed'))
        if proc.returncode == 0 and receipt and not native_error:
            result['status'] = 'passed'
    except (OSError, subprocess.TimeoutExpired) as exc:
        result['reason'] = type(exc).__name__
    print(f"{result['status'].upper()} {stage.name}", flush=True)
    return result


def isolated_env(directory):
    env = {k: v for k, v in os.environ.items() if not k.startswith('PG') and k not in ('PYTHONOPTIMIZE', 'PYTHONPATH', 'PYTHONHOME')}
    for name in ('XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'APPDATA', 'LOCALAPPDATA'):
        path = directory / name.lower()
        path.mkdir(exist_ok=True)
        env[name] = str(path)
    return env


def require_version(executable, pattern, env):
    result = subprocess.run((str(executable), '--version'), env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10, check=True)
    if not re.search(pattern, result.stdout):
        raise RuntimeError('unsupported runtime version')


def full_database(root, bindir, godot, env, logdir, native_passed):
    # Only a fresh local Unix-socket cluster, never an existing database or DSN.
    if os.name != 'posix' or os.geteuid() == 0:
        raise RuntimeError('local PostgreSQL QA requires a non-root POSIX user')
    tools = {name: bindir / name for name in ('initdb', 'pg_ctl', 'psql')}
    if not all(p.is_file() and os.access(p, os.X_OK) for p in tools.values()):
        raise RuntimeError('PostgreSQL 16/17 executable set unavailable')
    require_version(tools['initdb'], r'\b(?:16|17)\.\d+\b', env)
    migrations = sorted((root / 'backend/postgres').glob('[0-9][0-9][0-9]_*.sql'))
    if len(migrations)<17 or [int(sql.name[:3]) for sql in migrations]!=list(range(1,len(migrations)+1)):
        raise RuntimeError('incomplete PostgreSQL migration set')
    with tempfile.TemporaryDirectory(prefix='tarvoka-pg-', dir='/tmp') as tmp, tempfile.TemporaryDirectory(prefix='tarvoka-db-') as database:
        base = Path(tmp)
        data, sock = Path(database)/'data', base/'sock'
        sock.mkdir(mode=0o700)
        pg = dict(env, PGHOST=str(sock), PGPORT='5432', PGDATABASE='postgres', PGUSER='tarvoka_qa', PGCONNECT_TIMEOUT='5', PATH=str(bindir)+os.pathsep+env.get('PATH', ''))
        def checked(command, name, timeout=60):
            with (logdir/(name+'.log')).open('wb') as log:
                subprocess.run(command, env=pg, cwd=root, stdout=log, stderr=subprocess.STDOUT, check=True, timeout=timeout)
        checked((str(tools['initdb']), '-D', str(data), '--username=tarvoka_qa', '--auth-local=trust', '--auth-host=reject', '--no-locale', '--encoding=UTF8'), 'db-init')
        try:
            checked((str(tools['pg_ctl']), '-D', str(data), '-l', str(logdir/'postgres-server.log'), '-o', f"-c listen_addresses='' -c unix_socket_directories='{sock}'", '-w', 'start'), 'db-start')
            base_sql = (str(tools['psql']), '-X', '-v', 'ON_ERROR_STOP=1')
            roles = ('anon','authenticated','service_role','tarvoka_workshop_reviewer','tarvoka_online_maintenance')
            role_sql = ''.join(f'CREATE ROLE {role} NOLOGIN;' for role in roles)+'ALTER ROLE service_role BYPASSRLS;'
            checked((*base_sql, '-c', role_sql), 'db-roles')
            for script in migrations:
                checked((*base_sql, '-f', str(script)), 'migration-'+script.name[:3])
            stages, joint = database_stages(root, tools['psql'], godot)
            results = [run_stage(stage, pg, logdir) for stage in stages]
            if native_passed and all(r['status']=='passed' for r in results):
                results.append(run_stage(joint, pg, logdir))
            else:
                results.append({'stage':'joint', 'status':'blocked', 'reason':'native or database prerequisite failed'})
            return results
        finally:
            # Even a partially successful start is stopped using its own data directory.
            if (data/'postmaster.pid').exists():
                checked((str(tools['pg_ctl']), '-D', str(data), '-m', 'immediate', '-w', 'stop'), 'db-stop')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--scope', choices=('python','native','full'), default='python')
    parser.add_argument('--stage', help='Run one named Python or native stage only; never claims full acceptance')
    parser.add_argument('--godot', type=Path)
    parser.add_argument('--postgres-bin', type=Path)
    parser.add_argument('--log-dir', type=Path, required=True)
    args = parser.parse_args(argv)
    root, logs = args.root.resolve(), args.log_dir.resolve()
    if logs.exists() and (not logs.is_dir() or any(logs.iterdir())):
        parser.error('log directory must be new or empty')
    if args.scope!='python' and (args.godot is None or not args.godot.is_file()):
        parser.error('native/full scope requires explicit local Godot 4.3 executable')
    if args.stage and args.scope=='full':
        parser.error('full scope cannot select a single stage')
    if args.scope=='full' and args.postgres_bin is None:
        parser.error('full scope requires local PostgreSQL 16/17 binary directory')
    logs.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='tarvoka-qa-env-') as tmp:
        env = isolated_env(Path(tmp))
        planned = python_stages(root)
        native_plan = []
        if args.scope!='python':
            godot = args.godot.resolve()
            require_version(godot, r'^4\.3\.stable(?:\.|\s|$)', env)
            native_plan = native_stages(root, godot)
        if args.stage:
            selected = [stage for stage in planned+native_plan if stage.name==args.stage]
            if not selected:
                parser.error('unknown stage for selected scope')
            results = [run_stage(stage, env, logs) for stage in selected]
        else:
            results = [run_stage(stage, env, logs) for stage in planned]
            native = [run_stage(stage, env, logs) for stage in native_plan]
            results.extend(native)
            if args.scope=='full':
                try:
                    results.extend(full_database(root,args.postgres_bin.resolve(),godot,env,logs,all(r['status']=='passed' for r in native)))
                except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
                    results.append({'stage':'database-setup-or-cleanup','status':'blocked','reason':type(exc).__name__})
    passed = all(r['status']=='passed' for r in results)
    report = {'scope':args.scope,'selected_stage':args.stage,'complete_scope':args.stage is None,'status':'passed' if passed else 'failed','stages':results}
    (logs/'report.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    print(f"{sum(r['status']=='passed' for r in results)}/{len(results)} stages passed; scope={args.scope}; {logs/'report.json'}")
    return 0 if passed else 1


if __name__=='__main__':
    raise SystemExit(main())
