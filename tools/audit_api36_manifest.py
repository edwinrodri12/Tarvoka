#!/usr/bin/env python3
"""Audit manifest exposure of the exact API36 lab or future offline release.

The lab can pass its static manifest contract while release stays blocked.
No privacy-policy, runtime, device, or store approval is inferred.
"""
import argparse
import hashlib
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ANDROID = "{http://schemas.android.com/apk/res/android}"
DIST = "{http://schemas.android.com/apk/distribution}"
PACKAGE = "com.edwinrodri12.tarvoka"
LAB = PACKAGE + ".api36lab"
RELEASE_LAB = PACKAGE + ".api36releaseqa"
LAUNCHER = "com.godot.game.GodotApp"
RECEIVER = "androidx.profileinstaller.ProfileInstallReceiver"
FILE_PROVIDER = "androidx.core.content.FileProvider"
STARTUP = "androidx.startup.InitializationProvider"
SERVICE = "org.godotengine.godot.GodotDownloaderService"
PHOENIX = "org.godotengine.godot.utils.ProcessPhoenix"
PROFILE_ACTIONS = sorted("androidx.profileinstaller.action." + s for s in
                         ("INSTALL_PROFILE", "SKIP_FILE", "SAVE_PROFILE", "BENCHMARK_OPERATION"))
COMPONENTS = {"activity", "activity-alias", "service", "provider", "receiver"}
MAX = 2 * 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def read(path):
    need(0 < path.stat().st_size <= MAX, "Unexpected evidence size: " + path.name)
    return path.read_bytes()


def xml(data):
    need(not re.search(rb"<!\s*(DOCTYPE|ENTITY)", data, re.I), "XML declarations forbidden")
    return ET.fromstring(data)


def attr(e, key, default=None):
    return e.get(ANDROID + key, default)


def boolean(e, key, default=None):
    v = attr(e, key)
    if v is None:
        return default
    need(v in ("true", "false"), "Invalid boolean: " + key)
    return v == "true"


def aapt_tree(data, *, allow_distribution=False):
    """Strict subset of aapt dump xmltree; keep references opaque."""
    stack, root = [], None
    for line in data.decode("utf-8").splitlines():
        if not line.strip():
            continue
        n = len(line) - len(line.lstrip(" "))
        s = line.strip()
        if s.startswith("N: "):
            allowed={"N: android=http://schemas.android.com/apk/res/android"}
            if allow_distribution:allowed.add("N: dist=http://schemas.android.com/apk/distribution")
            need(s in allowed,"Unexpected binary XML namespace")
            continue
        if s.startswith("E: "):
            m = re.fullmatch(r"E: ([A-Za-z0-9_.:-]+) \(line=\d+\)", s)
            need(m is not None, "Unsupported binary XML element")
            tag=m[1]
            if ":" in tag:
                need(allow_distribution and tag.startswith("dist:") and tag.count(":")==1,"Unexpected element namespace")
                tag=DIST+tag.removeprefix("dist:")
            e = ET.Element(tag)
            while stack and stack[-1][0] >= n:
                stack.pop()
            if stack:
                stack[-1][1].append(e)
            else:
                need(root is None, "Multiple binary XML roots")
                root = e
            stack.append((n, e))
            continue
        m = re.fullmatch(r"A: ([\w:.-]+)(?:\(0x[0-9a-fA-F]+\))?=(.*)", s)
        need(m is not None and stack and stack[-1][0] < n, "Unsupported binary XML line: " + s)
        key = m[1]
        if key.startswith("android:"):key=ANDROID+key.removeprefix("android:")
        elif key.startswith("dist:"):
            need(allow_distribution,"Unexpected distribution attribute")
            key=DIST+key.removeprefix("dist:")
        else:need(":" not in key,"Unexpected attribute namespace")
        raw = m[2]
        if raw.startswith('"'):
            q = re.fullmatch(r'"([^"]*)"(?: \(Raw: "[^"]*"\))?', raw)
            need(q is not None, "Unsupported string attribute")
            value = q[1]
        elif raw.startswith("@0x"):
            need(re.fullmatch(r"@0x[0-9a-fA-F]+", raw), "Unsupported reference")
            value = raw
        else:
            q = re.fullmatch(r"\(type 0x([0-9a-fA-F]+)\)0x([0-9a-fA-F]+)", raw)
            need(q is not None, "Unsupported typed attribute")
            kind, val = int(q[1], 16), int(q[2], 16)
            if kind == 0x12:
                need(val in (0, 0xffffffff), "Noncanonical boolean")
                value = "true" if val else "false"
            elif kind == 0x10:
                value = str(val)
            elif kind == 0x11:
                value = "0x" + format(val, "08x")
            else:
                raise ValueError("Unsupported attribute type")
        e = stack[-1][1]
        need(key not in e.attrib, "Duplicate binary XML attribute")
        e.set(key, value)
    need(root is not None, "Missing binary XML root")
    return root


def one(e, tag):
    xs = e.findall(tag)
    need(len(xs) == 1, "Expected exactly one " + tag)
    return xs[0]


def filters(e):
    rows = []
    for f in e.findall("intent-filter"):
        need(not f.attrib, "Unexpected intent-filter attributes")
        need(all(x.tag in ("action", "category") and len(x) == 0 and
                 set(x.attrib) == {ANDROID + "name"} for x in f), "Unexpected intent routing")
        row = (sorted(attr(x, "name") for x in f.findall("action")),
               sorted(attr(x, "name") for x in f.findall("category")))
        need(row[0], "Empty intent-filter actions")
        rows.append(row)
    return sorted(rows)


def projection(root, profile):
    need(root.tag == "manifest", "Expected manifest root")
    need(profile in ("lab","release","release_lab"),"Unexpected manifest profile")
    package = {"lab": LAB, "release": PACKAGE, "release_lab": RELEASE_LAB}[profile]
    need(root.get("package") == package and not root.get("split"), "Wrong base package")
    need(all(x.tag in ("uses-sdk", "supports-screens", "uses-feature", "application") for x in root),
         "Unexpected manifest declaration (permissions, queries or other top-level element)")
    sdk, app = one(root, "uses-sdk"), one(root, "application")
    target, minimum = int(attr(sdk, "targetSdkVersion")), int(attr(sdk, "minSdkVersion"))
    need(target >= 36 and minimum == 21, "Wrong SDK contract")
    need(int(attr(root, "compileSdkVersion")) >= target, "Compile SDK below target")
    need(int(attr(root, "versionCode")) > 0 and bool(attr(root, "versionName")), "Missing version identity")
    need(boolean(app, "allowBackup") is False, "Unexpected application backup")
    need(boolean(app, "requestLegacyExternalStorage", False) is False, "Legacy external storage")
    need(boolean(app, "usesCleartextTraffic", False) is False, "Cleartext override")
    need(boolean(app, "debuggable", False) == (profile == "lab"), "Unexpected debuggable mode")
    need(boolean(app, "isGame") is True and attr(app, "appCategory") == "0", "Game category missing")
    forbidden = ("sharedUserId", "sharedUserLabel", "testOnly", "persistent", "networkSecurityConfig",
                 "backupAgent", "dataExtractionRules", "fullBackupContent", "permission",
                 "manageSpaceActivity", "allowTaskReparenting")
    need(all(attr(app, k) is None and attr(root, k) is None for k in forbidden),
         "Unexpected security-sensitive manifest override")
    need(all(x.tag in COMPONENTS | {"meta-data", "profileable"} for x in app), "Unexpected application child")
    prof = app.findall("profileable")
    need(len(prof) <= 1, "Duplicate profileable declaration")
    shell_profile = bool(prof and boolean(prof[0], "shell", False))
    if profile in ("release","release_lab"):
        need(not prof, "Release profiling requires separate explicit policy")
    expected = {LAUNCHER: ("activity", True), PHOENIX: ("activity", False),
                SERVICE: ("service", False), FILE_PROVIDER: ("provider", False),
                STARTUP: ("provider", False), RECEIVER: ("receiver", True)}
    actual = {}
    for e in app:
        if e.tag not in COMPONENTS:
            continue
        name = attr(e, "name")
        need(name in expected and name not in actual, "Unexpected or duplicate component: " + str(name))
        kind, exported = expected[name]
        need(e.tag == kind, "Component type changed")
        fs = filters(e)
        explicit = boolean(e, "exported")
        effective = explicit if explicit is not None else bool(fs)
        # Only the known filterless service may omit exported.
        need((explicit is not None or name == SERVICE) and effective == exported,
             "Component exported mismatch: " + name)
        need(all(x.tag in {"intent-filter", "meta-data"} for x in e), "Unexpected component child")
        need(all(attr(e, k) is None for k in ("readPermission", "writePermission", "taskAffinity",
                                            "allowTaskReparenting", "targetActivity", "isolatedProcess")),
             "Unexpected component override")
        permission = attr(e, "permission")
        need(permission == ("android.permission.DUMP" if name == RECEIVER else None), "Component permission changed")
        if name == LAUNCHER:
            need(fs == [(["android.intent.action.MAIN"],
                         ["android.intent.category.DEFAULT", "android.intent.category.LAUNCHER"])],
                 "Launcher routing changed")
            need(attr(e, "screenOrientation") == "0" and boolean(e, "resizeableActivity") is True,
                 "Landscape/resizing contract changed")
        elif name == RECEIVER:
            need(fs == [([a], []) for a in PROFILE_ACTIONS], "Profile receiver routing changed")
        else:
            need(not fs, "Unexpected intent-filter: " + name)
        authority = attr(e, "authorities")
        grant = boolean(e, "grantUriPermissions", False)
        need(authority == ({FILE_PROVIDER: package + ".fileprovider",
                           STARTUP: package + ".androidx-startup"}.get(name)), "Provider authority changed")
        need(grant == (name == FILE_PROVIDER), "URI grant policy changed")
        if name == FILE_PROVIDER:
            md = one(e, "meta-data")
            need(attr(md, "name") == "android.support.FILE_PROVIDER_PATHS" and
                 bool(attr(md, "resource")), "Missing FileProvider path resource")
        actual[name] = {"kind": kind, "exported": effective, "exported_explicit": explicit,
                        "permission": permission, "filters": fs, "authority": authority,
                        "grant_uri": grant, "process": attr(e, "process"),
                        "predictive_back_override": boolean(e, "enableOnBackInvokedCallback")}
    need(set(actual) == set(expected), "Component inventory changed")
    return {"package": package, "target_sdk": target, "min_sdk": minimum,
            "version_code": int(attr(root, "versionCode")), "version_name": attr(root, "versionName"),
            "requested_permissions": [], "allow_backup": False, "debuggable": profile == "lab",
            "is_game": True, "shell_profileable": shell_profile,
            "extract_native_libs": boolean(app, "extractNativeLibs"),
            "predictive_back_override": boolean(app, "enableOnBackInvokedCallback"),
            "components": actual}


def asset_pack(root, package):
    need(root.tag == "manifest" and root.get("package") == package and root.get("split") == "installTime",
         "Wrong installTime manifest")
    m = one(root, DIST + "module")
    need(len(root) == 1 and m.get(DIST + "type") == "asset-pack", "Unexpected installTime manifest declarations")
    f, d = one(m, DIST + "fusing"), one(m, DIST + "delivery")
    need(len(m) == 2 and f.get(DIST + "include") == "true" and len(f) == 0 and len(d) == 1
         and d[0].tag == DIST + "install-time" and len(d[0]) == 0, "Asset pack delivery changed")


def paths(root):
    need(root.tag == "paths" and not root.attrib, "Unexpected FileProvider root")
    result = []
    allowed = {"root-path", "files-path", "cache-path", "external-path",
               "external-files-path", "external-cache-path", "external-media-path"}
    for e in root:
        need(e.tag in allowed and set(e.attrib) == {"name", "path"} and len(e) == 0,
             "Unexpected FileProvider path declaration")
        n, p = e.get("name"), e.get("path")
        need(bool(n) and p is not None and not any(x["name"] == n for x in result), "Invalid FileProvider path identity")
        broad = e.tag in ("root-path", "external-path") or p in ("", ".", "/") or p.startswith("/") or ".." in p.split("/")
        result.append({"type": e.tag, "name": n, "path": p, "broad_scope_review": broad})
    need(bool(result), "Missing FileProvider paths")
    return result


def inspect(base, pack, binary, provider, profile):
    b = projection(xml(base), profile)
    u = projection(aapt_tree(binary), profile)
    need(b == u, "Bundle/APK manifest security projection differs")
    asset_pack(xml(pack), b["package"])
    p = paths(aapt_tree(provider))
    if profile=="release_lab":
        need(p==[{"type":"files-path","name":"exports","path":"exports/","broad_scope_review":False}],
             "Unexpected hardened FileProvider paths")
    reviews = ["Android16 predictive Back (gesture and button), edge-to-edge and display cutout runtime tests",
               "Game category and landscape behavior across tablets/foldables/multiwindow",
               "Privacy/data-safety review of final build and external services"]
    if any(x["broad_scope_review"] for x in p):
        reviews.append("Broad private/external FileProvider paths: review actual URI grants and narrow where compatible")
    if profile == "release_lab":
        reviews.append("Isolated non-debug laboratory ID and disposable signer; verify file sharing behavior before promotion")
    if profile == "lab":
        reviews.append("Debug package, temporary signer and profiling: not a production artifact")
    return {"scope": "static_manifest_security_projection", "profile": profile,
            "base_apk_projection": b, "asset_pack_install_time_fused": True,
            "file_provider_paths": p, "manual_reviews_required": reviews,
            "manifest_contract_passed": True, "production_approved": False,
            "runtime_certified": False, "privacy_certified": False,
            "limits": ["No permissions requested in these manifests does not prove absence of collection or IPC.",
                       "Unexported FileProvider does not establish safety of URI grants.",
                       "Profile receiver DUMP is a component access restriction, not a requested permission.",
                       "Selected security projection, not full binary XML equivalence or code audit."]}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for n in ("base", "pack", "apk-tree", "provider-tree", "out"):
        p.add_argument("--" + n, type=Path, required=True)
    p.add_argument("--profile", choices=("lab", "release", "release_lab"), required=True)
    a = p.parse_args()
    try:
        need(not a.out.exists() and not a.out.is_symlink(), "Report must be new")
        raw = [read(x) for x in (a.base, a.pack, a.apk_tree, a.provider_tree)]
        r = inspect(*raw, a.profile)
        r["input_sha256"] = dict(zip(("base", "pack", "apk_tree", "provider_tree"),
                                     (hashlib.sha256(x).hexdigest() for x in raw)))
        with a.out.open("x", encoding="utf-8") as f:
            json.dump(r, f, indent=2, sort_keys=True)
            f.write("\n")
        print("PASS static manifest contract; production and runtime reviews remain required")
    except (OSError, ValueError, TypeError, ET.ParseError) as e:
        p.exit(1, "Manifest audit failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
