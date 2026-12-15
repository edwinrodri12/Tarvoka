#!/usr/bin/env python3
"""Exercise actual adapter with deterministic Android clock and UI queue doubles."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import tempfile

STUBS = {
    'android/os/SystemClock.java': '''package android.os;
public class SystemClock { public static long now=0; public static long elapsedRealtime(){return now;} }''',
    'android/os/Build.java': '''package android.os;
public class Build { public static class VERSION { public static int SDK_INT=36; } }''',
    'android/graphics/Insets.java': '''package android.graphics;
public class Insets { public int left,top,right,bottom=66; }''',
    'android/util/Log.java': '''package android.util;
public class Log { public static int infos,warnings; public static int i(String t,String m){return ++infos;} public static int w(String t,String m,Throwable e){return ++warnings;} }''',
    'android/view/WindowInsets.java': '''package android.view;
import android.graphics.Insets;
public class WindowInsets { public boolean visible=true,broken; public Runnable duringRead;
 public boolean isVisible(int t){return visible;}
 public Insets getInsets(int t){if(duringRead!=null){Runnable r=duringRead;duringRead=null;r.run();}if(broken)throw new IllegalStateException("insets unavailable");return new Insets();}
 public static class Type { public static int navigationBars(){return 2;} public static int systemBars(){return 3;} public static int displayCutout(){return 4;} } }''',
    'android/view/View.java': '''package android.view;
public class View { public int width=2280,height=1080; public boolean shown=true,attached=true; public Runnable duringLocation; public WindowInsets insets=new WindowInsets();
 public boolean isShown(){return shown;} public boolean isAttachedToWindow(){return attached;} public int getWidth(){return width;} public int getHeight(){return height;}
 public WindowInsets getRootWindowInsets(){return insets;} public void getLocationOnScreen(int[] p){p[0]=0;p[1]=0;if(duringLocation!=null){Runnable r=duringLocation;duringLocation=null;r.run();}} }''',
    'android/view/ViewGroup.java': '''package android.view;
import java.util.ArrayList;
public class ViewGroup extends View { public ArrayList<View> children=new ArrayList<>(); public int getChildCount(){return children.size();} public View getChildAt(int i){return children.get(i);} }''',
    'android/view/Surface.java': '''package android.view;
public class Surface { public boolean valid=true; public boolean isValid(){return valid;} }''',
    'android/view/SurfaceHolder.java': '''package android.view;
public class SurfaceHolder { public Surface surface=new Surface(); public Surface getSurface(){return surface;} }''',
    'android/view/SurfaceView.java': '''package android.view;
public class SurfaceView extends View { public SurfaceHolder holder=new SurfaceHolder(); public SurfaceHolder getHolder(){return holder;} }''',
    'android/view/Window.java': '''package android.view;
public class Window { public ViewGroup decor=new ViewGroup(); public View getDecorView(){return decor;} }''',
    'android/app/Activity.java': '''package android.app;
import android.view.Window; import java.util.ArrayDeque;
public class Activity { public Window window=new Window(); public boolean finishing,destroyed,reject,inline,focused=true;
 public ArrayDeque<Runnable> queue=new ArrayDeque<>(); public boolean isFinishing(){return finishing;} public boolean isDestroyed(){return destroyed;} public boolean hasWindowFocus(){return focused;} public Window getWindow(){return window;}
 public void runOnUiThread(Runnable r){if(reject)throw new IllegalStateException("post rejected"); if(inline)r.run();else queue.add(r);} public void drain(){while(!queue.isEmpty())queue.remove().run();} }''',
    'org/godotengine/godot/Godot.java': '''package org.godotengine.godot;
import android.app.Activity; public class Godot { public Activity activity=new Activity(); }''',
    'org/godotengine/godot/plugin/GodotPlugin.java': '''package org.godotengine.godot.plugin;
import org.godotengine.godot.Godot; import android.app.Activity;
public abstract class GodotPlugin { final Godot godot; public GodotPlugin(Godot g){godot=g;} public abstract String getPluginName(); public Activity getActivity(){return godot.activity;} }''',
    'org/godotengine/godot/plugin/UsedByGodot.java': '''package org.godotengine.godot.plugin;
import java.lang.annotation.*; @Retention(RetentionPolicy.RUNTIME) public @interface UsedByGodot {}''',
}
TEST = '''package com.godot.game;
import android.app.Activity;
import android.os.SystemClock;
import android.util.Log;
import android.view.SurfaceView;
import org.godotengine.godot.Godot;
public class FreshnessTest {
    static final String VALID="1,0,0,2280,1080,0,0,2280,1014";
    static int checks=0;
    static void check(boolean ok,String name){checks++;if(!ok)throw new AssertionError(name);}
    public static void main(String[] args){
        Godot g=new Godot(); Activity a=g.activity; a.window.decor.children.add(new SurfaceView());
        TarvokaSafeInsets p=new TarvokaSafeInsets(g);
        check(p.requestSnapshot().isEmpty(),"initial sample unavailable"); a.drain();
        check(p.requestSnapshot().equals(VALID),"initial sample valid");
        SystemClock.now=999;
        check(p.requestSnapshot().equals(VALID),"sample within deadline");
        SystemClock.now=1000;
        check(p.requestSnapshot().isEmpty(),"stalled UI queue must expire sample");
        for(int i=0;i<100;i++)check(p.requestSnapshot().isEmpty(),"expired sample cannot revive");
        check(a.queue.size()==1,"no queue flood while stalled");
        a.drain();
        check(Log.infos==2,"same geometry after expiry republishes native evidence");
        check(p.requestSnapshot().equals(VALID),"recovered sample valid");
        SystemClock.now=1500; a.drain();
        check(Log.infos==2,"fresh identical refresh does not flood logs");
        SystemClock.now=2499;
        check(p.requestSnapshot().equals(VALID),"unchanged capture refreshes lifetime");
        SystemClock.now=2500;
        check(p.requestSnapshot().isEmpty(),"refreshed sample expires at boundary");
        a.window.decor.insets.duringRead=()->SystemClock.now+=1000;
        a.drain();
        check(p.requestSnapshot().isEmpty(),"slow in-progress capture cannot publish stale sample");
        a.drain(); check(p.requestSnapshot().equals(VALID),"fast capture recovers"); a.drain();
        check(Log.infos==3,"recovery reissues native evidence once");
        p.requestSnapshot(); a.focused=false; a.drain();
        check(p.requestSnapshot().isEmpty(),"focus loss revokes snapshot"); a.drain();
        a.focused=true; p.requestSnapshot(); a.drain();
        check(p.requestSnapshot().equals(VALID),"focus recovery");
        Activity b=new Activity(); b.window.decor.children.add(new SurfaceView()); g.activity=b;
        check(p.requestSnapshot().isEmpty(),"activity switch retires owner"); b.drain();
        check(p.requestSnapshot().equals(VALID),"new owner publishes");
        a.drain(); check(b.queue.size()==1,"old callback cannot release new request");
        b.drain(); b.reject=true;
        check(p.requestSnapshot().isEmpty(),"posting failure retires sample");
        b.reject=false; p.requestSnapshot(); b.drain();
        check(p.requestSnapshot().equals(VALID),"posting failure recovery"); b.drain();
        // UI recovers without a game-thread poll at the expiration boundary.
        p.requestSnapshot(); SystemClock.now+=1000; b.drain();
        check(p.requestSnapshot().isEmpty(),"recovery before next game poll still exposes expiration");
        b.drain(); check(p.requestSnapshot().equals(VALID),"next poll obtains renewed sample"); b.drain();
        // Android may run a callback immediately on its UI thread.
        b.inline=true; SystemClock.now+=1000;
        check(p.requestSnapshot().isEmpty(),"inline recovery must not hide expiry");
        check(p.requestSnapshot().equals(VALID),"inline refresh visible on next poll");
        check(b.queue.isEmpty(),"inline refresh schedules no extra work");
        b.inline=false; p.requestSnapshot();
        b.window.decor.insets.duringRead=()->b.focused=false;
        b.drain(); check(p.requestSnapshot().isEmpty(),"focus loss during capture rejects completed geometry");
        b.drain(); b.focused=true; p.requestSnapshot(); b.drain();
        check(p.requestSnapshot().equals(VALID),"valid focus recovers after interrupted capture");
        b.window.decor.insets.broken=true; b.drain();
        check(p.requestSnapshot().isEmpty(),"read exception retires live lease"); b.drain();
        b.window.decor.insets.broken=false; p.requestSnapshot(); b.drain();
        check(p.requestSnapshot().equals(VALID),"read exception recovery");
        Activity c=new Activity(); c.window.decor.children.add(new SurfaceView());
        b.window.decor.insets.broken=true;
        b.window.decor.insets.duringRead=()->{g.activity=c;p.requestSnapshot();c.drain();};
        int warnings=Log.warnings; b.drain();
        check(p.requestSnapshot().equals(VALID),"obsolete failed read cannot erase replacement");
        check(Log.warnings==warnings,"obsolete failed read cannot emit active warning");
        c.destroyed=true;
        check(p.requestSnapshot().isEmpty(),"inactive owner invalidates pending lease");
        c.destroyed=false;
        check(p.requestSnapshot().isEmpty() && c.queue.size()==2,"new lease after owner recovers");
        c.queue.remove().run();
        check(p.requestSnapshot().isEmpty() && c.queue.size()==1,"retired work cannot release new lease");
        c.drain(); check(p.requestSnapshot().equals(VALID),"same owner re-entry"); c.drain();
        SurfaceView surface=(SurfaceView)c.window.decor.children.get(0);
        surface.holder.surface.valid=false; p.requestSnapshot(); c.drain();
        check(p.requestSnapshot().isEmpty(),"visible view with invalid native surface rejected"); c.drain();
        surface.holder.surface.valid=true; p.requestSnapshot(); c.drain();
        check(p.requestSnapshot().equals(VALID),"native surface recreation recovers");
        surface.duringLocation=()->surface.holder.surface.valid=false;
        c.drain(); check(p.requestSnapshot().isEmpty(),"surface lost during geometry read rejected"); c.drain();
        surface.holder.surface.valid=true; p.requestSnapshot(); c.drain();
        check(p.requestSnapshot().equals(VALID),"surface valid after loss");
        surface.duringLocation=()->surface.holder.surface=new android.view.Surface();
        c.drain(); check(p.requestSnapshot().isEmpty(),"replacement surface during read rejected"); c.drain();
        p.requestSnapshot(); c.drain(); check(p.requestSnapshot().equals(VALID),"replacement surface sampled separately");
        surface.attached=false; c.drain();
        check(p.requestSnapshot().isEmpty(),"detached visible surface rejected"); c.drain();
        surface.attached=true; c.window.decor.attached=false; p.requestSnapshot(); c.drain();
        check(p.requestSnapshot().isEmpty(),"detached decor rejected"); c.drain();
        c.window.decor.attached=true; p.requestSnapshot(); c.drain();
        check(p.requestSnapshot().equals(VALID),"reattached render hierarchy recovers"); c.drain();
        android.os.Build.VERSION.SDK_INT=35;
        check(p.requestSnapshot().isEmpty() && c.queue.isEmpty(),"API35 never schedules native adapter");
        android.os.Build.VERSION.SDK_INT=36; g.activity=null;
        check(p.requestSnapshot().isEmpty(),"no activity no sample");
        System.out.println("PASS native safe-insets freshness checks="+checks);
    }
}
'''


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,default=Path(__file__).resolve().parents[1]/'android/TarvokaSafeInsets.java')
    args=parser.parse_args()
    raw=args.source.read_bytes()
    with tempfile.TemporaryDirectory(prefix='tarvoka-freshness-') as folder:
        root=Path(folder)
        for name,source in STUBS.items():
            p=root/name; p.parent.mkdir(parents=True,exist_ok=True); p.write_text(source)
        package=root/'com/godot/game'; package.mkdir(parents=True)
        (package/'TarvokaSafeInsets.java').write_bytes(raw)
        (package/'FreshnessTest.java').write_text(TEST)
        classes=root/'classes'
        subprocess.run(['javac','--release','8','-d',str(classes),*map(str,sorted(root.rglob('*.java')))],check=True)
        subprocess.run(['java','-cp',str(classes),'com.godot.game.FreshnessTest'],check=True)
    print('PASS source SHA256 '+hashlib.sha256(raw).hexdigest())

if __name__=='__main__': main()
