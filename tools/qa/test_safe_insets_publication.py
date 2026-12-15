#!/usr/bin/env python3
"""Host regression for lifecycle changes during native safe-insets capture."""
import argparse
import hashlib
import subprocess
import tempfile
from pathlib import Path

STUBS = {
    'android/graphics/Insets.java': 'package android.graphics; public class Insets {public int left,top,right,bottom=66;}',
    'android/os/Build.java': 'package android.os; public class Build {public static class VERSION {public static int SDK_INT=36;}}',
    'android/util/Log.java': 'package android.util; public class Log {public static int infos,warnings; public static int i(String t,String m){return ++infos;} public static int w(String t,String m,Throwable e){return ++warnings;}}',
    'android/view/WindowInsets.java': '''package android.view;
import android.graphics.Insets;
public class WindowInsets {public Runnable duringRead; public Insets edges=new Insets(); public boolean isVisible(int t){return true;} public Insets getInsets(int t){if(duringRead!=null){Runnable r=duringRead;duringRead=null;r.run();}return edges;} public static class Type {public static int navigationBars(){return 2;} public static int systemBars(){return 3;} public static int displayCutout(){return 4;}}}''',
    'android/view/View.java': '''package android.view;
public class View {public int width=2280,height=1080; public WindowInsets insets=new WindowInsets(); public boolean isShown(){return true;} public int getWidth(){return width;} public int getHeight(){return height;} public WindowInsets getRootWindowInsets(){return insets;} public void getLocationOnScreen(int[] p){p[0]=0;p[1]=0;}}''',
    'android/view/ViewGroup.java': 'package android.view; import java.util.ArrayList; public class ViewGroup extends View {public ArrayList<View> children=new ArrayList<>(); public int getChildCount(){return children.size();} public View getChildAt(int i){return children.get(i);}}',
    'android/view/SurfaceView.java': 'package android.view; public class SurfaceView extends View {}',
    'android/view/Window.java': 'package android.view; public class Window {public ViewGroup decor=new ViewGroup(); public View getDecorView(){return decor;}}',
    'android/app/Activity.java': '''package android.app;
import android.view.Window; import java.util.ArrayDeque;
public class Activity {public Window window=new Window(); public boolean finishing,destroyed,focused=true; public ArrayDeque<Runnable> queue=new ArrayDeque<>(); public boolean isFinishing(){return finishing;} public boolean isDestroyed(){return destroyed;} public boolean hasWindowFocus(){return focused;} public Window getWindow(){return window;} public void runOnUiThread(Runnable r){queue.add(r);} public void drain(){while(!queue.isEmpty())queue.remove().run();}}''',
    'org/godotengine/godot/Godot.java': 'package org.godotengine.godot; import android.app.Activity; public class Godot {public Activity activity=new Activity();}',
    'org/godotengine/godot/plugin/GodotPlugin.java': 'package org.godotengine.godot.plugin; import org.godotengine.godot.Godot; import android.app.Activity; public abstract class GodotPlugin {final Godot g; public GodotPlugin(Godot g){this.g=g;} public abstract String getPluginName(); public Activity getActivity(){return g.activity;}}',
    'org/godotengine/godot/plugin/UsedByGodot.java': 'package org.godotengine.godot.plugin; import java.lang.annotation.*; @Retention(RetentionPolicy.RUNTIME) public @interface UsedByGodot {}',
}
TEST = '''package com.godot.game;
import android.app.Activity;
import android.os.Build;
import android.util.Log;
import android.view.SurfaceView;
import org.godotengine.godot.Godot;
public class PublicationHostTest {
    static void check(boolean ok,String name){if(!ok)throw new AssertionError(name);}
    static final String VALID="1,0,0,2280,1080,0,0,2280,1014";
    static final String CHANGED="1,0,0,2280,1080,0,0,2280,990";
    static void scenario(int api,String kind){
        Build.VERSION.SDK_INT=api;
        Godot g=new Godot(); Activity a=g.activity;
        a.window.decor.children.add(new SurfaceView());
        TarvokaSafeInsets p=new TarvokaSafeInsets(g);
        check(p.requestSnapshot().isEmpty(),"initial"); a.drain();
        check(p.requestSnapshot().equals(VALID),"prime valid cache"); a.drain();
        int infos=Log.infos,warnings=Log.warnings;
        a.window.decor.insets.edges.bottom=90;
        a.window.decor.insets.duringRead=()->{
            if(kind.equals("focus"))a.focused=false;
            if(kind.equals("finishing"))a.finishing=true;
            if(kind.equals("destroyed"))a.destroyed=true;
        };
        p.requestSnapshot(); a.drain();
        // Recover before the next polling call: the completion must already
        // have invalidated the prior sample and refused the newer one.
        a.focused=true; a.finishing=false; a.destroyed=false;
        check(p.requestSnapshot().isEmpty(),"stale sample after "+kind+" API"+api);
        check(Log.infos==infos,"invalid sample published "+kind);
        check(Log.warnings==warnings,"ordinary lifecycle state logged as failure");
        check(a.queue.size()==1,"new capture not scheduled");
        a.drain(); check(p.requestSnapshot().equals(CHANGED),"fresh recovery "+kind); a.drain();
        check(Log.infos==infos+1,"recovery must publish once");
        System.out.println("PASS API"+api+" "+kind+" during capture invalidates old geometry and recovers");
    }
    public static void main(String[] args){
        for(int api:new int[]{35,36})for(String kind:new String[]{"focus","finishing","destroyed"})scenario(api,kind);
    }
}'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=Path(__file__).resolve().parents[1]/'android/TarvokaSafeInsets.java')
    raw = parser.parse_args().source.read_bytes()
    with tempfile.TemporaryDirectory(prefix='tarvoka-publication-') as directory:
        root = Path(directory)
        for name, body in {**STUBS, 'com/godot/game/PublicationHostTest.java': TEST}.items():
            dest = root/name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text(body, encoding='utf-8')
        (root/'com/godot/game/TarvokaSafeInsets.java').write_bytes(raw)
        classes = root/'classes'
        subprocess.run(['javac', '--release', '8', '-d', str(classes), *map(str, sorted(root.rglob('*.java')))], check=True)
        subprocess.run(['java', '-cp', str(classes), 'com.godot.game.PublicationHostTest'], check=True)
    print('PASS real plugin source SHA256 '+hashlib.sha256(raw).hexdigest())


if __name__ == '__main__':
    main()
