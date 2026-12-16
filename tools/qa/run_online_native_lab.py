#!/usr/bin/env python3
"""Rebuild the isolated native/HTTP/SQL lab. Requires PostgreSQL 17 tools on PATH."""
import argparse
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
BACKEND = ROOT / "backend/postgres"


def run_lab(folder, godot):
    # Never use ambient connection settings, existing databases or player profiles.
    env = {k: v for k, v in os.environ.items() if not k.startswith(("PG", "XDG_", "TARVOKA_"))}
    with socket.socket() as tcp:
        tcp.bind(("127.0.0.1", 0))
        port = tcp.getsockname()[1]
    env.update(HOME=str(folder), XDG_DATA_HOME=str(folder/"data"), XDG_CONFIG_HOME=str(folder/"config"),
               PGHOST="127.0.0.1", PGPORT=str(port), PGDATABASE="postgres", PGUSER="postgres",
               PGPASSWORD=secrets.token_hex(32), PGCONNECT_TIMEOUT="5", PYTHONUNBUFFERED="1")
    password = folder/"password"
    password.write_text(env["PGPASSWORD"]+"\n", encoding="ascii")
    data = folder/"cluster"

    def call(*command, cwd=ROOT, capture=False, timeout=240):
        result = subprocess.run(command, cwd=cwd, env=env, timeout=timeout, check=True,
                                stdout=subprocess.PIPE if capture else None, text=True)
        return result.stdout

    def native(script, *options):
        call(sys.executable, script, "--godot", godot, "--root", ROOT, *options, timeout=400)

    def sql(script):
        return call("psql", "-XqAt", "-v", "ON_ERROR_STOP=1", "-f", script, capture=True)

    call("initdb", "-D", data, "-U", "postgres", "-A", "scram-sha-256", "--pwfile", password,
         "--locale=C", "-E", "UTF8", capture=True)
    password.unlink()
    call("pg_ctl", "-D", data, "-l", folder/"service.log", "-o",
         f"-h 127.0.0.1 -k '' -p {port} -c jit=off", "-w", "start")
    try:
        actual = call("psql", "-XAt", "-c", "SHOW data_directory", capture=True).strip()
        if Path(actual).resolve() != data.resolve():
            raise RuntimeError("Wrong PostgreSQL cluster")
        roles = ("anon", "authenticated", "service_role", "tarvoka_workshop_reviewer", "tarvoka_online_maintenance")
        call("psql", "-Xq", "-v", "ON_ERROR_STOP=1", "-c",
             "".join(f"CREATE ROLE {role} NOLOGIN;" for role in roles) + "ALTER ROLE service_role BYPASSRLS;")
        call("createdb", "tarvoka_schema")
        env["PGDATABASE"] = "tarvoka_schema"
        migrations = sorted(BACKEND.glob("[0-9][0-9][0-9]_*.sql"))
        if [int(p.name[:3]) for p in migrations] != list(range(1, len(migrations)+1)) or len(migrations)<17:
            raise RuntimeError("Incomplete migration sequence")
        for migration in migrations:
            sql(migration)
        print("PASS SQL migrations", len(migrations), flush=True)
        env["PGDATABASE"] = "postgres"
        for db in ("tarvoka_qa", "tarvoka_workshop_qa", "tarvoka_joint_qa"):
            call("createdb", "-T", "tarvoka_schema", db)
        env["PGDATABASE"] = "tarvoka_qa"
        call(sys.executable, "-m", "unittest", "discover", "-p", "test_*.py", cwd=BACKEND)
        for test in sorted(BACKEND.glob("test_*.sql")):
            receipt = sql(test)
            if "PASS " not in receipt:
                raise RuntimeError("No SQL receipt for "+test.name)
            print(receipt.strip(), flush=True)
        for test in sorted(BACKEND.glob("test_*_race.py")):
            env["PGDATABASE"] = "tarvoka_workshop_qa" if "workshop" in test.name else "tarvoka_qa"
            call(sys.executable, test)
        for test in ("map_admission_native", "persistent_godot_acceptance", "workshop_client_http"):
            native(BACKEND/("test_"+test+".py"))
        env["PGDATABASE"] = "tarvoka_joint_qa"
        native(BACKEND/"test_joint_online_acceptance.py")
        native(BACKEND/"test_joint_online_acceptance.py", "--persistent")
        env["PGDATABASE"] = "tarvoka_workshop_qa"
        native(BACKEND/"test_workshop_joint.py")
        env["PGDATABASE"] = "tarvoka_qa"
        for test in sorted((ROOT/"tests").glob("online_*_acceptance.py")):
            native(test)
        for _ in range(2):
            native(ROOT/"tests/test_server_composition_native.py", "--public-rooms")
    finally:
        call("pg_ctl", "-D", data, "-w", "stop", "-m", "fast")
    print("PASS isolated PostgreSQL and Godot lab")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    binary = shutil.which(args.godot)
    if not binary or sys.flags.optimize or os.environ.get("PYTHONOPTIMIZE"):
        parser.error("Use normal Python and an installed Godot 4.3 executable")
    with tempfile.TemporaryDirectory(prefix="tarvoka-qa-") as tmp:
        run_lab(Path(tmp).resolve(), Path(binary).resolve())
