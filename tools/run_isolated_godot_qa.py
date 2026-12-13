#!/usr/bin/env python3
"""Run Godot 4.3 QA scripts with disposable Linux user-data directories.

Example: python3 tools/run_isolated_godot_qa.py --godot /opt/godot tests/test_autosave.gd
For graphical tests, run under an existing display (e.g. xvfb-run) and pass
--renderer gl_compatibility. The native profile probe always runs headless.
Does not import assets, install Godot, or modify project settings on disk.
"""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

PROBE = "tests/helpers/IsolatedProfileProbe.gd"
RECEIPT = "PASS isolated QA profile probe"
SCRIPT_FAILURE = re.compile(r"SCRIPT ERROR:|Assertion failed", re.IGNORECASE)


def resolve_tests(project, names):
    tests = (project / "tests").resolve(strict=True)
    result = []
    for name in names:
        relative = Path(name)
        if relative.is_absolute() or ".." in relative.parts:
            raise ValueError(f"Expected a project-relative test path: {name}")
        path = (project / relative).resolve(strict=True)
        if not path.is_relative_to(tests) or not path.is_file() or not path.name.startswith("test_") or path.suffix != ".gd":
            raise ValueError(f"Not a QA test script: {name}")
        result.append(path.relative_to(project).as_posix())
    return result


def resolve_receipts(project, tests, requirements):
    # Optional strict mode: every requested suite must have at least one
    # exact stdout receipt. Validate the whole plan before spawning Godot.
    if requirements is None:
        return {}
    expected = {script: set() for script in tests}
    for name, receipt in requirements:
        script = resolve_tests(project, [name])[0]
        if script not in expected:
            raise ValueError(f"Receipt supplied for an unrequested test: {name}")
        if (not isinstance(receipt, str) or not receipt.startswith("PASS ")
                or not receipt[5:].strip() or receipt != receipt.strip()
                or any(ord(ch) < 32 or ord(ch) == 127 for ch in receipt)
                or len(receipt.splitlines()) != 1 or receipt == RECEIPT):
            raise ValueError(f"Expected a single exact test PASS line: {name}")
        if receipt in expected[script]:
            raise ValueError(f"Duplicate receipt for test: {name}")
        expected[script].add(receipt)
    missing = [script for script, lines in expected.items() if not lines]
    if missing:
        raise ValueError("Missing receipt requirements: " + ", ".join(missing))
    return expected


def isolated_environment(profile, base):
    env = dict(base)
    for key, name in {
        "HOME": "home", "XDG_DATA_HOME": "data", "XDG_CONFIG_HOME": "config",
        "XDG_CACHE_HOME": "cache", "XDG_STATE_HOME": "state", "TMPDIR": "tmp",
    }.items():
        directory = profile / name
        directory.mkdir(mode=0o700)
        env[key] = str(directory)
    env["TARVOKA_QA_PROFILE"] = str(profile)
    return env


def execute(godot, project, script, env, timeout, renderer="headless", verbose=False):
    command = [godot]
    if renderer == "headless":
        command.append("--headless")
    elif renderer == "gl_compatibility":
        command.extend(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy"])
    else:
        raise ValueError(f"Unsupported QA renderer: {renderer}")
    if verbose:
        command.append("--verbose")
    command.extend(["--path", str(project), "--script", "res://" + script])
    return subprocess.run(
        command,
        cwd=project, env=env, capture_output=True, text=True, encoding="utf-8",
        errors="replace", timeout=timeout, check=False,
    )


def output(result):
    combined = result.stdout + "\n" + result.stderr
    print(combined, end="" if combined.endswith("\n") else "\n", flush=True)
    return combined


def timeout_output(error, phase):
    """Retain the last diagnostic bytes even when subprocess.run times out.
    TimeoutExpired captures bytes on some Python versions despite text=True.
    Bound each stream so a runaway engine cannot flood the CI log.
    """
    limit = 65536
    for name, value, stream in (("stdout", error.stdout, sys.stdout),
                                ("stderr", error.stderr, sys.stderr)):
        if not value:
            continue
        text = value.decode("utf-8", errors="replace") if isinstance(value, bytes) else str(value)
        print(f"QA timeout partial {phase} {name}:", file=stream, flush=True)
        if len(text) > limit:
            print(f"[earlier {len(text)-limit} characters omitted]", file=stream)
        print(text[-limit:], end="" if text.endswith("\n") else "\n", file=stream, flush=True)


def run(project, godot, names, timeout=90, base_env=None, renderer="headless", verbose=False,
        requirements=None):
    if not sys.platform.startswith("linux"):
        raise ValueError("This runner supports Linux only; no profile isolation is claimed on other platforms")
    project = Path(project).resolve(strict=True)
    if not (project / "project.godot").is_file() or not (project / PROBE).is_file():
        raise ValueError("Expected TARVOKA project and native isolation probe")
    executable = shutil.which(str(godot))
    if not executable:
        raise ValueError(f"Godot executable not found: {godot}")
    executable = str(Path(executable).resolve(strict=True))
    tests = resolve_tests(project, names)
    if not tests or not 1 <= timeout <= 600:
        raise ValueError("Provide at least one test and a timeout of 1–600 seconds")
    if renderer not in ("headless", "gl_compatibility"):
        raise ValueError(f"Unsupported QA renderer: {renderer}")
    expected = resolve_receipts(project, tests, requirements)
    for script in tests:
        print(f"QA: {script}", flush=True)
        with tempfile.TemporaryDirectory(prefix="tarvoka-qa-") as directory:
            profile = Path(directory).resolve(strict=True)
            env = isolated_environment(profile, os.environ if base_env is None else base_env)
            phase = "profile probe"
            try:
                probe = execute(executable, project, PROBE, env, timeout)
                log = output(probe)
                if probe.returncode or RECEIPT not in log.splitlines() or SCRIPT_FAILURE.search(log):
                    print("QA refused: native profile probe did not certify isolation", file=sys.stderr)
                    return 1
                phase = "test"
                result = execute(executable, project, script, env, timeout, renderer, verbose)
                log = output(result)
                if result.returncode or SCRIPT_FAILURE.search(log):
                    print(f"QA failed: {script}", file=sys.stderr)
                    return 1
                # A receipt from the probe, stderr, a different process or
                # a line merely containing the expected text is insufficient.
                missing = expected.get(script, set()) - set(result.stdout.splitlines())
                if missing:
                    print(f"QA failed: {script}: missing exact stdout receipts: {sorted(missing)}", file=sys.stderr)
                    return 1
            except subprocess.TimeoutExpired as error:
                timeout_output(error, phase)
                print(f"QA failed: {script}: {phase} timed out after {error.timeout} seconds", file=sys.stderr)
                return 1
            except OSError as error:
                print(f"QA failed: {script}: {error}", file=sys.stderr)
                return 1
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--timeout", type=int, default=90)
    parser.add_argument("--renderer", choices=("headless", "gl_compatibility"), default="headless",
                        help="Use an existing display for real OpenGL QA; probe remains headless")
    parser.add_argument("--verbose", action="store_true", help="Enable verbose engine logs for the test")
    parser.add_argument("--require-receipt", nargs=2, action="append", metavar=("TEST", "LINE"),
                        help="Require exact PASS stdout line; repeat for each suite/receipt")
    parser.add_argument("tests", nargs="+")
    args = parser.parse_args()
    try:
        return run(args.project, args.godot, args.tests, args.timeout,
                   renderer=args.renderer, verbose=args.verbose, requirements=args.require_receipt)
    except (ValueError, OSError) as error:
        print(f"QA refused: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
