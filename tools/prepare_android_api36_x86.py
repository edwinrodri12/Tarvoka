#!/usr/bin/env python3
"""Prepare x86_64 API36 emulator-only experiment, reusing certified patch helpers.

No ARM64 library replacement or 16KiB claim. No production credentials.
"""
import argparse
import json
from pathlib import Path
import zipfile

from prepare_android_api36_lab import checked_entries, config, need, preset, replace_once, sha, wrapper

PACKAGE = "com.edwinrodri12.tarvoka.playableqa"


def x86_preset(original):
    s = preset(original)
    for old, new in (
        ('gradle_build/export_format=1', 'gradle_build/export_format=0'),
        ('package/unique_name="com.edwinrodri12.tarvoka.api36lab"', 'package/unique_name="' + PACKAGE + '"'),
        ('package/name="TARVOKA API36 LAB"', 'package/name="TARVOKA Playable QA"'),
        ('export_path="build/TARVOKA-api36-lab.aab"', 'export_path="build/TARVOKA-playable-emulator-qa.apk"'),
        ('architectures/arm64-v8a=true', 'architectures/arm64-v8a=false'),
        ('architectures/x86_64=false', 'architectures/x86_64=true'),
    ):
        import re
        s = replace_once(s, "^" + re.escape(old) + "$", new)
    # Explicitly disable immersive mode for this disposable QA preset.
    need("screen/immersive_mode=" not in s, "Unexpected explicit immersive preset")
    return s.rstrip() + '\nscreen/immersive_mode=false\n'


def bridge_manifest(raw):
    """Enable the AndroidX Back dispatcher only on the Godot activity."""
    import re
    import xml.etree.ElementTree as ET
    a="{http://schemas.android.com/apk/res/android}"
    text=raw.decode("utf-8")
    root=ET.fromstring(text)
    app=root.find("application")
    need(app is not None and not any(a+"enableOnBackInvokedCallback" in e.attrib for e in root.iter()),
         "Unexpected existing Back override")
    acts=[e for e in app.findall("activity") if e.get(a+"name")==".GodotApp"]
    need(len(acts)==1,"Unexpected Godot activity")
    patched,n=re.subn(r'(?m)^([ \t]*)android:name="\.GodotApp"[ \t]*$',r'\1android:name=".GodotApp"\n\1android:enableOnBackInvokedCallback="true"',text)
    need(n==1,"Exact Godot activity anchor missing")
    acts[0].set(a+"enableOnBackInvokedCallback","true")
    def canon(e):return (e.tag,sorted(e.attrib.items()),(e.text or "").strip(),[canon(x) for x in e])
    need(canon(root)==canon(ET.fromstring(patched)),"Unexpected manifest changes")
    return patched.encode("utf-8")


def bridge_activity(raw):
    """Preserve existing Godot dispatch, add one lifecycle-bound AndroidX callback on API33+."""
    text=raw.decode("utf-8")
    need("OnBackPressedCallback" not in text and "TARVOKA_BACK_BRIDGE" not in text,
         "Unexpected pre-existing Back bridge")
    import re
    text=replace_once(text,r'^import android\.os\.Bundle;$',
                      'import android.os.Bundle;\nimport android.os.Build;\nimport android.util.Log;\nimport androidx.activity.OnBackPressedCallback;')
    text=replace_once(text,r'^([ \t]*)super\.onCreate\(savedInstanceState\);$', '''		super.onCreate(savedInstanceState);
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
				@Override
				public void handleOnBackPressed() {
					Log.i("TARVOKA_BACK_BRIDGE", "committed");
					GodotApp.super.onBackPressed();
				}
			});
		}''')
    need(text.count("GodotApp.super.onBackPressed();")==1 and
         text.count("super.onCreate(savedInstanceState);")==1,"Unexpected bridge dispatch count")
    # Isolated layout experiment: preserve the successful Back policy, and
    # constrain the content root using live system/cutout insets. No polling.
    need(text.rstrip().endswith("}") and "onWindowFocusChanged(" not in text,
         "Unexpected activity focus implementation")
    focus_override = '''
    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus && Build.VERSION.SDK_INT >= 36) {
            getWindow().getDecorView().post(new Runnable() {
                @Override public void run() {
                    if (!hasWindowFocus() || isFinishing() || isDestroyed()) return;
                    android.view.WindowInsetsController controller = getWindow().getInsetsController();
                    if (controller == null) return;
                    controller.setSystemBarsBehavior(android.view.WindowInsetsController.BEHAVIOR_DEFAULT);
                    controller.hide(android.view.WindowInsets.Type.statusBars());
                    controller.show(android.view.WindowInsets.Type.navigationBars());
                    Log.i("TARVOKA_NAV_VISIBLE_LAB", "requested status-hidden navigation-visible");
                    attachSafeContentLab();
                }
            });
        }
    }
'''
    safe_content = '''
    private android.view.ViewGroup labRoot;
    private int labLeft, labTop, labRight, labBottom;
    private String labLastReceipt = "";
    private final android.view.ViewTreeObserver.OnGlobalLayoutListener labLayout =
            new android.view.ViewTreeObserver.OnGlobalLayoutListener() {
                @Override public void onGlobalLayout() { updateSafeContentLab(); }
            };

    private void attachSafeContentLab() {
        android.view.View candidate = findViewById(android.R.id.content);
        if (!(candidate instanceof android.view.ViewGroup)) {
            Log.e("TARVOKA_SAFE_CONTENT_LAB", "missing content root");
            return;
        }
        if (labRoot != candidate) {
            detachSafeContentLab();
            labRoot = (android.view.ViewGroup) candidate;
            labLeft = labRoot.getPaddingLeft();
            labTop = labRoot.getPaddingTop();
            labRight = labRoot.getPaddingRight();
            labBottom = labRoot.getPaddingBottom();
            labRoot.getViewTreeObserver().addOnGlobalLayoutListener(labLayout);
        }
        labRoot.requestApplyInsets();
        updateSafeContentLab();
    }

    private void updateSafeContentLab() {
        if (Build.VERSION.SDK_INT < 36 || labRoot == null || isFinishing() || isDestroyed()) return;
        android.view.WindowInsets insets = labRoot.getRootWindowInsets();
        if (insets == null || !insets.isVisible(android.view.WindowInsets.Type.navigationBars())) return;
        if (labRoot.getWidth() <= 0 || labRoot.getHeight() <= 0) return;
        android.graphics.Insets reserved = insets.getInsets(
                android.view.WindowInsets.Type.systemBars() | android.view.WindowInsets.Type.displayCutout());
        android.graphics.Rect bounds = getWindowManager().getCurrentWindowMetrics().getBounds();
        int[] at = new int[2];
        labRoot.getLocationOnScreen(at);
        int left = Math.max(labLeft, bounds.left + reserved.left - at[0]);
        int top = Math.max(labTop, bounds.top + reserved.top - at[1]);
        int right = Math.max(labRight, at[0] + labRoot.getWidth() - bounds.right + reserved.right);
        int bottom = Math.max(labBottom, at[1] + labRoot.getHeight() - bounds.bottom + reserved.bottom);
        if (left + right >= labRoot.getWidth() || top + bottom >= labRoot.getHeight()) {
            Log.e("TARVOKA_SAFE_CONTENT_LAB", "invalid content geometry");
            return;
        }
        if (labRoot.getPaddingLeft()!=left || labRoot.getPaddingTop()!=top ||
                labRoot.getPaddingRight()!=right || labRoot.getPaddingBottom()!=bottom) {
            labRoot.setPadding(left,top,right,bottom);
            labRoot.setClipToPadding(true);
        }
        String value = "root=" + at[0] + "," + at[1] + "," + labRoot.getWidth() + "," + labRoot.getHeight() +
                " insets=" + reserved.left + "," + reserved.top + "," + reserved.right + "," + reserved.bottom +
                " padding=" + left + "," + top + "," + right + "," + bottom +
                " children=" + labRoot.getChildCount();
        if (!value.equals(labLastReceipt)) {
            labLastReceipt=value;
            Log.i("TARVOKA_SAFE_CONTENT_LAB", value);
        }
    }

    private void detachSafeContentLab() {
        if (labRoot != null && labRoot.getViewTreeObserver().isAlive()) {
            labRoot.getViewTreeObserver().removeOnGlobalLayoutListener(labLayout);
        }
        labRoot = null;
        labLastReceipt = "";
    }

    @Override protected void onDestroy() {
        detachSafeContentLab();
        super.onDestroy();
    }
'''
    need("onDestroy(" not in text and "TARVOKA_SAFE_CONTENT_LAB" not in text,
         "Unexpected existing content lifecycle")
    text = text.rstrip()[:-1] + focus_override + safe_content + "}\n"
    need(text.count("GodotApp.super.onBackPressed();")==1 and
         text.count("controller.show(android.view.WindowInsets.Type.navigationBars());")==1,
         "Unexpected navigation bridge count")
    return text.encode("utf-8")


def verify_back_tree(raw):
    """Require a single binary attribute on the intended launcher activity."""
    import re
    lines=raw.splitlines()
    hits=[i for i,l in enumerate(lines) if "A: android:enableOnBackInvokedCallback" in l]
    need(len(hits)==1,"Missing or duplicate Back override in packaged APK")
    i=hits[0]
    need(re.fullmatch(r"\s*A: android:enableOnBackInvokedCallback\(0x[0-9a-fA-F]+\)=\(type 0x12\)0xffffffff",lines[i]),
         "Back bridge flag is not true")
    depth=len(lines[i])-len(lines[i].lstrip())
    begin=next((j for j in range(i-1,-1,-1) if lines[j].lstrip().startswith("E: ") and len(lines[j])-len(lines[j].lstrip())<depth),None)
    need(begin is not None and lines[begin].lstrip().startswith("E: activity "),"Override is not on activity")
    end=next((j for j in range(begin+1,len(lines)) if lines[j].lstrip().startswith("E: ")),len(lines))
    need(any(re.fullmatch(r'\s*A: android:name\(0x[0-9a-fA-F]+\)="com.godot.game.GodotApp"(?: \(Raw: "[^"]*"\))?',l) for l in lines[begin+1:end]),
         "Wrong activity for Back override")
    return True


def prepare(project, template):
    b = project / "android" / "build"
    need(not b.parent.exists(), "Refusing existing Android project")
    p = project / "export_presets.cfg"
    s = x86_preset(p.read_text())
    b.mkdir(parents=True)
    with zipfile.ZipFile(template) as z:
        for i in checked_entries(z):
            if i.is_dir():
                continue
            q = b / i.filename
            q.parent.mkdir(parents=True, exist_ok=True)
            q.write_bytes(z.read(i))
    for n, fn in (("config.gradle", config), ("gradle/wrapper/gradle-wrapper.properties", wrapper)):
        q = b / n
        q.write_text(fn(q.read_text()))
    manifest=b/"AndroidManifest.xml"
    manifest.write_bytes(bridge_manifest(manifest.read_bytes()))
    activity=b/"src/com/godot/game/GodotApp.java"
    need(activity.is_file() and not activity.is_symlink(),"Missing Godot launcher source")
    raw_activity=activity.read_bytes()
    activity.write_bytes(bridge_activity(raw_activity))
    (b / "gradlew").chmod(0o755)
    (b / ".gdignore").write_text("")
    (b.parent / ".build_version").write_text("4.3.stable\n")
    with zipfile.ZipFile(b / "libs/debug/godot-lib.template_debug.aar") as z:
        names = {i.filename for i in checked_entries(z)}
        expected = {"jni/x86_64/libgodot_android.so", "jni/x86_64/libc++_shared.so"}
        need({n for n in names if n.startswith("jni/x86_64/") and n.endswith(".so")} == expected,
             "Unexpected stock x86_64 library inventory")
        native = {"lib/" + n.removeprefix("jni/"): sha(z.read(n)) for n in sorted(expected)}
    p.write_text(s)
    return {"scope": "api36_x86_behavior_only", "package": PACKAGE, "target_sdk": 36,
            "native": native, "activity_back_dispatcher_bridge": True,
            "navigation_visibility_experiment": "api36_status_hidden_navigation_visible",
            "safe_content_experiment": "dynamic_window_insets_root_padding",
            "activity_original_sha256":sha(raw_activity),"activity_patched_sha256":sha(activity.read_bytes()), "arm64_certified": False, "production_approved": False}


def verify(apk, receipt):
    r = json.loads(receipt.read_text())
    need(r.get("package") == PACKAGE and r.get("target_sdk") == 36 and
         r.get("navigation_visibility_experiment") == "api36_status_hidden_navigation_visible", "Wrong experiment receipt")
    expected = r["native"]
    need(set(expected) == {"lib/x86_64/libgodot_android.so", "lib/x86_64/libc++_shared.so"},
         "Wrong native receipt")
    with zipfile.ZipFile(apk) as z:
        names = {i.filename for i in checked_entries(z)}
        actual = {n for n in names if n.startswith("lib/") and n.endswith(".so")}
        need(actual == set(expected), "Unexpected APK native library inventory")
        need(all(sha(z.read(n)) == expected[n] for n in actual), "Stock native payload changed")
        need(z.testzip() is None, "APK CRC failed")
    print("PASS exact stock x86_64 payload; not ARM64 or 16KiB certification")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("prepare")
    for key in ("project", "template", "out"):
        a.add_argument("--" + key, required=True, type=Path)
    a = sub.add_parser("verify")
    a.add_argument("--apk", required=True, type=Path)
    a.add_argument("--receipt", required=True, type=Path)
    a = sub.add_parser("verify-back-tree")
    a.add_argument("--manifest",required=True,type=Path)
    a = p.parse_args()
    try:
        if a.cmd == "prepare":
            need(not a.out.exists(), "Receipt must be new")
            result = prepare(a.project, a.template)
            with a.out.open("x", encoding="utf-8") as f:
                json.dump(result, f, indent=2)
                f.write("\n")
        elif a.cmd=="verify":
            verify(a.apk, a.receipt)
        else:
            verify_back_tree(a.manifest.read_text())
            print("PASS exact launcher-only Back dispatcher flag")
    except (OSError, ValueError, zipfile.BadZipFile) as e:
        p.exit(1, "API36 x86 behavior experiment failed: " + str(e) + "\n")


if __name__ == "__main__":
    main()
