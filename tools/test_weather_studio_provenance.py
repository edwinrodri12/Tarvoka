"""Regression fixtures execute the exact weather blocks in Pages scripts."""
import copy
import hashlib
import json
import os
import re
import tempfile
import textwrap
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = (
    "scripts/ui/WeatherBiomeStudioAdapter.gd",
    "scripts/ui/BattleWeather3D.gd",
    "scripts/core/Weather.gd",
    "tests/test_weather_biome_studio.gd",
)
PASSED = []


def section(source, start, end):
    assert source.count(start) == 1, "Missing or ambiguous start: " + start
    begin = source.index(start)
    finish = source.index(end, begin)
    return source[begin:finish]


def good(label, fn):
    result = fn()
    PASSED.append(label)
    return result


def bad(label, fn):
    try:
        fn()
    except (AssertionError, FileNotFoundError):
        PASSED.append(label)
    else:
        raise AssertionError("False acceptance: " + label)


def main():
    identity = (ROOT / ".github/scripts/tarvoka-studio-identity.sh").read_text()
    workflow = (ROOT / ".github/workflows/tarvoka-3d-pages.yml").read_text()
    capture = section(identity, "weather_receipt = Path(", "(root / 'studio-version.json').write_text")
    public = textwrap.dedent(section(
        workflow,
        "                  assert manifest.get('weather_v21_identity_sha256'",
        "                  assert manifest['medic_preview_revision']",
    ))
    # Preview must include the identity-bearing index and manifest, and may
    # not upload a candidate to Pages outside the existing deploy contract.
    assert workflow.index("Archive verified weather Web preview") > workflow.index("id: studio_identity")
    assert workflow.index("Archive verified weather Web preview") < workflow.index("Upload GitHub Pages web site")
    deploy = section(workflow, "  deploy:\n", "    needs: build")
    assert "github.event_name != 'pull_request'" in deploy and "refs/heads/main" in deploy
    assert "art/weather-presentation-continuity" not in deploy
    export = workflow.index('--export-release "Web Studio" build/web/index.html')
    assert "sha256sum -c /tmp/tarvoka-weather-v21-source.sha256" in workflow[export-650:export]
    PASSED.append("preview identity order, unchanged deploy scope, pre-export verification")
    with tempfile.TemporaryDirectory() as tmp:
        cwd = Path.cwd()
        os.chdir(tmp)
        try:
            receipt = Path(tmp) / "receipt.sha256"
            code = compile(capture.replace("/tmp/tarvoka-weather-v21-source.sha256", str(receipt)),
                           "weather identity block", "exec")
            public_code = compile(public, "public weather verification", "exec")

            def run_capture():
                scope = dict(Path=Path, hashlib=hashlib, json=json, re=re, info={})
                exec(code, scope)
                return scope["info"]

            def run_public(manifest, expected):
                exec(public_code, dict(manifest=manifest, weather_identity=expected,
                                       hashlib=hashlib, json=json, re=re))

            assert good("no weather legacy build", run_capture) == {}
            for name in FILES:
                path = Path(name)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("fixture " + name)
            lines = [hashlib.sha256(Path(name).read_bytes()).hexdigest() + "  " + name for name in FILES]

            def write(rows):
                receipt.write_text("\n".join(rows) + "\n")

            bad("missing receipt", run_capture)
            write(lines)
            info = good("exact four files", run_capture)
            expected = info["weather_v21_identity_sha256"]
            write(list(reversed(lines)))
            assert good("canonical order independent", run_capture) == info
            write(lines[:-1])
            bad("incomplete receipt", run_capture)
            write(lines + [lines[0]])
            bad("duplicate receipt", run_capture)
            write(lines + ["0"*64 + "  unexpected.gd"])
            bad("unknown file", run_capture)
            write(lines + ["invalid"])
            bad("malformed line", run_capture)
            write(lines)
            path = Path(FILES[1])
            old = path.read_bytes()
            path.write_bytes(b"changed")
            bad("changed staged source", run_capture)
            path.write_bytes(old)
            path.unlink()
            bad("missing staged source", run_capture)
            path.write_bytes(old)
            good("exact public identity", lambda: run_public(info, expected))
            bad("wrong public identity", lambda: run_public(info, "0"*64))
            bad("stale public manifest", lambda: run_public({}, expected))
            changed = copy.deepcopy(info)
            changed["weather_v21_files_sha256"][FILES[1]] = "1"*64
            bad("tampered public file hash", lambda: run_public(changed, expected))
            missing = copy.deepcopy(info)
            del missing["weather_v21_files_sha256"][FILES[0]]
            bad("missing public source", lambda: run_public(missing, expected))
            extra = copy.deepcopy(info)
            extra["weather_v21_files_sha256"]["extra"] = "2"*64
            bad("unexpected public source", lambda: run_public(extra, expected))
            good("legacy public identity empty", lambda: run_public({}, ""))
            bad("unexpected legacy weather identity", lambda: run_public(
                {"weather_v21_files_sha256": {FILES[0]: "0"*64}}, ""))
        finally:
            os.chdir(cwd)
    print(f"PASS WEATHER STUDIO PROVENANCE: {len(PASSED)} checks")
    for label in PASSED:
        print("PASS", label)


if __name__ == "__main__":
    main()
