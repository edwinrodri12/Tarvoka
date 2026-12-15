#!/usr/bin/env python3
"""Execute the real plugin on a JDK with deterministic Android/Godot doubles.

This exercises exception and scheduling paths, not Android device behavior.
No SDK, emulator, network or project build is required.
"""
import argparse
import hashlib
import shutil
import subprocess
import tempfile
from pathlib import Path

STUBS = {
    "android/graphics/Insets.java": """package android.graphics;
public class Insets { public int left,top,right,bottom; public Insets(int b){bottom=b;} }""",
    "android/os/Build.java": """package android.os;
public class Build { public static class VERSION { public static int SDK_INT=36; } }""",
    "android/util/Log.java": """package android.util;
public class Log { public static int infos,warnings; public static int i(String t,String m){return ++infos;} public static int w(String t,String m,Throwable e){return ++warnings;} }""",
    "android/view/WindowInsets.java": """package android.view;
import android.graphics.Insets;
public class WindowInsets { public boolean visible=true; public boolean broken=false; public Runnable duringRead;
 public Insets edges=new Insets(66); public int visibleType,requestedTypes;
 public boolean isVisible(int t){visibleType=t;return visible;}
 public Insets getInsets(int t){requestedTypes=t;if(duringRead!=null){Runnable r=duringRead;duringRead=null;r.run();}if(broken)throw new IllegalStateException("insets unavailable");return edges;}
 public static class Type { public static int navigationBars(){return 2;} public static int systemBars(){return 3;} public static int displayCutout(){return 4;} }
}""",
    "android/view/View.java": """package android.view;
public class View { public int width=2280,height=1080; public boolean shown=true; public WindowInsets insets=new WindowInsets();
 public boolean isShown(){return shown;} public int getWidth(){return width;} public int getHeight(){return height;}
 public WindowInsets getRootWindowInsets(){return insets;} public void getLocationOnScreen(int[] p){p[0]=0;p[1]=0;} }
""",
    "android/view/ViewGroup.java": """package android.view;
import java.util.ArrayList;
public class ViewGroup extends View { public ArrayList<View> children=new ArrayList<>(); public int getChildCount(){return children.size();} public View getChildAt(int i){return children.get(i);} }""",
    "android/view/SurfaceView.java": """package android.view;
public class SurfaceView extends View {}""",
    "android/view/Window.java": """package android.view;
public class Window { public ViewGroup decor=new ViewGroup(); public View getDecorView(){return decor;} }""",
    "android/app/Activity.java": """package android.app;
import android.view.Window;
import java.util.ArrayDeque;
public class Activity { public Window window=new Window(); public boolean finishing,destroyed,reject; public boolean focused=true;
 public ArrayDeque<Runnable> queue=new ArrayDeque<>();
 public boolean isFinishing(){return finishing;} public boolean isDestroyed(){return destroyed;} public boolean hasWindowFocus(){return focused;}
 public Window getWindow(){return window;} public void runOnUiThread(Runnable r){if(reject)throw new IllegalStateException("post rejected");queue.add(r);}
 public void drain(){while(!queue.isEmpty())queue.remove().run();} }""",
    "org/godotengine/godot/Godot.java": """package org.godotengine.godot;
import android.app.Activity;
public class Godot { public Activity activity=new Activity(); }""",
    "org/godotengine/godot/plugin/GodotPlugin.java": """package org.godotengine.godot.plugin;
import org.godotengine.godot.Godot; import android.app.Activity;
public abstract class GodotPlugin { final Godot godot; public GodotPlugin(Godot g){godot=g;} public abstract String getPluginName(); public Activity getActivity(){return godot.activity;} }""",
    "org/godotengine/godot/plugin/UsedByGodot.java": """package org.godotengine.godot.plugin;
import java.lang.annotation.*; @Retention(RetentionPolicy.RUNTIME) public @interface UsedByGodot {}""",
}

TEST = """package com.godot.game;
import android.app.Activity;
import android.os.Build;
import android.util.Log;
import android.view.SurfaceView;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.UsedByGodot;
public class SafeInsetsHostTest {
    static final String VALID="1,0,0,2280,1080,0,0,2280,1014";
    static void check(boolean ok,String name){if(!ok)throw new AssertionError(name);}
    public static void main(String[] args) throws Exception {
        Godot godot=new Godot(); Activity a=godot.activity;
        a.window.decor.children.add(new SurfaceView());
        TarvokaSafeInsets p=new TarvokaSafeInsets(godot);
        check(p.getPluginName().equals("TarvokaSafeInsets"),"plugin identity");
        check(p.getClass().getMethod("requestSnapshot").isAnnotationPresent(UsedByGodot.class),"runtime annotation");
        check(p.requestSnapshot().isEmpty(),"initial pending sample");
        for(int i=0;i<20;i++)p.requestSnapshot();
        check(a.queue.size()==1,"coalesced pending work");
        a.drain(); check(p.requestSnapshot().equals(VALID),"valid sample"); a.drain();
        check(Log.infos==1,"unchanged sample not logged again");
        System.out.println("PASS async coalescing and unchanged sample suppression");

        a.window.decor.insets.broken=true;
        p.requestSnapshot(); a.drain(); // Real plugin Runnable must catch failure.
        check(p.requestSnapshot().isEmpty(),"async failure clears old snapshot"); a.drain();
        check(Log.warnings==1,"one warning for repeated failure");
        a.window.decor.insets.broken=false;
        p.requestSnapshot(); a.drain(); check(p.requestSnapshot().equals(VALID),"async failure recovers"); a.drain();
        check(Log.infos==2,"recovered snapshot logged");
        System.out.println("PASS asynchronous capture exception containment and recovery");

        a.reject=true;
        check(p.requestSnapshot().isEmpty(),"schedule failure clears old snapshot");
        check(p.requestSnapshot().isEmpty() && Log.warnings==2,"post failure throttled after recovery");
        a.reject=false; p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().equals(VALID),"schedule failure releases pending flag"); a.drain();
        System.out.println("PASS scheduling exception containment and recovery");

        a.focused=false; p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().isEmpty(),"focus loss invalidates sample"); a.drain(); a.focused=true;
        a.window.decor.children.add(new SurfaceView()); p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().isEmpty(),"ambiguous surfaces rejected"); a.drain();
        a.window.decor.children.remove(1); a.window.decor.insets.visible=false; p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().isEmpty(),"hidden nav rejected"); a.drain();
        a.window.decor.insets.visible=true; p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().equals(VALID),"valid surface recovers"); a.drain();
        check(Log.warnings==2,"normal transient states are not exceptions");
        // Old Activity is still alive, but its cached and queued samples
        // must never be returned after Godot switches to another instance.
        p.requestSnapshot();
        Activity next=new Activity(); SurfaceView narrow=new SurfaceView(); narrow.width=2000;
        next.window.decor.children.add(narrow); godot.activity=next;
        check(p.requestSnapshot().isEmpty(),"old cached sample leaked after activity swap");
        a.drain(); check(p.requestSnapshot().isEmpty(),"old queued sample leaked after activity swap");
        check(next.queue.size()==1,"new activity cannot schedule after stale task");
        next.drain(); check(p.requestSnapshot().equals("1,0,0,2000,1080,0,0,2280,1014"),"new activity geometry"); next.drain();
        Activity third=new Activity(); third.window.decor.children.add(new SurfaceView());
        next.window.decor.insets.duringRead=()->godot.activity=third;
        p.requestSnapshot(); next.drain();
        check(p.requestSnapshot().isEmpty(),"activity replaced during capture published stale result");
        third.drain(); check(p.requestSnapshot().equals(VALID),"third activity recovers"); third.drain();
        a=third;
        System.out.println("PASS activity replacement before and during capture does not leak stale geometry");

        // Recreate while the old Activity has an outstanding Runnable that
        // may never execute. The replacement must schedule and publish now,
        // without waiting for the orphaned queue.
        p.requestSnapshot(); check(a.queue.size()==1,"old capture pending");
        Activity replacement=new Activity(); SurfaceView resized=new SurfaceView(); resized.width=1800;
        replacement.window.decor.children.add(resized); godot.activity=replacement;
        check(p.requestSnapshot().isEmpty() && replacement.queue.size()==1,"new activity schedules despite orphaned queue");
        replacement.drain();
        String resizedSample="1,0,0,1800,1080,0,0,2280,1014";
        check(p.requestSnapshot().equals(resizedSample) && replacement.queue.size()==1,"new activity publishes before old queue drains");
        a.drain(); // The old finally must not release the newer request.
        for(int i=0;i<20;i++)check(p.requestSnapshot().equals(resizedSample),"obsolete callback invalidated new sample");
        check(replacement.queue.size()==1,"obsolete callback released newer lease");
        replacement.drain();
        System.out.println("PASS orphaned UI queue cannot block or release replacement Activity capture");

        // Capture fails after switching owner from inside the real read.
        Activity latest=new Activity(); latest.window.decor.children.add(new SurfaceView());
        replacement.window.decor.insets.broken=true;
        replacement.window.decor.insets.duringRead=()->{
            godot.activity=latest;
            p.requestSnapshot(); latest.drain();
        };
        int previousWarnings=Log.warnings;
        p.requestSnapshot(); replacement.drain();
        check(p.requestSnapshot().equals(VALID),"obsolete failure erased newer snapshot");
        check(Log.warnings==previousWarnings,"obsolete failure emitted warning");
        latest.drain();
        System.out.println("PASS obsolete capture exception cannot invalidate replacement sample");

        // A pending task revoked by an inactive-state query must not be
        // revived by the same Activity becoming active before it executes.
        p.requestSnapshot(); latest.destroyed=true;
        check(p.requestSnapshot().isEmpty(),"destroyed activity revokes cached lease");
        latest.destroyed=false;
        check(p.requestSnapshot().isEmpty() && latest.queue.size()==2,"recovered activity schedules independent lease");
        latest.queue.remove().run();
        check(p.requestSnapshot().isEmpty() && latest.queue.size()==1,"revoked task published or released replacement lease");
        latest.drain(); check(p.requestSnapshot().equals(VALID),"same activity recovers after lease invalidation"); latest.drain();
        a=latest;
        System.out.println("PASS inactive query revokes pending capture before same-owner recovery");
        Build.VERSION.SDK_INT=34; check(p.requestSnapshot().isEmpty() && a.queue.isEmpty(),"API34 no work");
        Build.VERSION.SDK_INT=35;
        a.window.decor.insets.edges.left=24; a.window.decor.insets.edges.top=32;
        a.window.decor.insets.edges.right=48;
        check(p.requestSnapshot().isEmpty() && a.queue.size()==1,"API35 schedules after unsupported API");
        a.drain();
        String android15="1,0,0,2280,1080,24,32,2232,1014";
        check(p.requestSnapshot().equals(android15),"API35 asymmetric measured system insets");
        a.drain();
        check(a.window.decor.insets.visibleType==2 && a.window.decor.insets.requestedTypes==7,"API35 navigation visibility and system bars plus cutout masks");
        a.window.decor.insets.visible=false; p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().isEmpty(),"API35 hidden navigation clears cached sample"); a.drain();
        a.window.decor.insets.visible=true;
        p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().equals(android15),"API35 visible navigation recovers"); a.drain();
        Build.VERSION.SDK_INT=34;
        check(p.requestSnapshot().isEmpty() && a.queue.isEmpty(),"API34 revokes API35 sample");
        Build.VERSION.SDK_INT=36;
        a.window.decor.insets.edges.left=0; a.window.decor.insets.edges.top=0; a.window.decor.insets.edges.right=0;
        p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().equals(VALID),"API36 unchanged after API35 coverage"); a.drain();
        System.out.println("PASS API35 measured asymmetric insets, visibility recovery, API34 refusal and API36 parity");
        Build.VERSION.SDK_INT=36; a.destroyed=true; check(p.requestSnapshot().isEmpty() && a.queue.isEmpty(),"destroyed activity no work");
        a.destroyed=false; godot.activity=null; check(p.requestSnapshot().isEmpty(),"missing activity no work");
        System.out.println("PASS focus, ambiguous surface, hidden navigation and inactive activity guards");
    }
}
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path(__file__).resolve().parents[1]/"android/TarvokaSafeInsets.java")
    args = parser.parse_args()
    raw = args.source.read_bytes()
    with tempfile.TemporaryDirectory(prefix="tarvoka-insets-jdk-") as directory:
        root = Path(directory)
        for path, text in STUBS.items():
            target = root/path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(text, encoding="utf-8")
        package = root/"com/godot/game"
        package.mkdir(parents=True)
        (package/"TarvokaSafeInsets.java").write_bytes(raw)
        (package/"SafeInsetsHostTest.java").write_text(TEST, encoding="utf-8")
        for tool in ("javac", "java"):
            if not shutil.which(tool):
                raise RuntimeError("JDK unavailable: "+tool)
        classes = root/"classes"
        subprocess.run(["javac", "--release", "8", "-d", str(classes), *map(str, sorted(root.rglob("*.java")))], check=True)
        subprocess.run(["java", "-cp", str(classes), "com.godot.game.SafeInsetsHostTest"], check=True)
    print("PASS real plugin source SHA256 "+hashlib.sha256(raw).hexdigest())


if __name__ == "__main__":
    main()
