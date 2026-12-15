#!/usr/bin/env python3
"""Compile the actual generated Back bridge against deterministic host doubles.

This verifies the generated Java control flow, not AndroidX or Godot runtime.
The fixture contains the historical patch anchors, not the official template.
"""
import hashlib
from pathlib import Path
import subprocess
import tempfile

from prepare_android_api36_x86 import bridge_activity

ACTIVITY = b'''package com.godot.game;
import android.os.Bundle;
public class GodotApp extends GodotActivity {
    @Override public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
    }
}
'''
STUBS = {
    'android/os/Bundle.java': '''package android.os; public class Bundle {}''',
    'android/os/Build.java': '''package android.os;
public class Build { public static class VERSION { public static int SDK_INT; }
 public static class VERSION_CODES { public static final int TIRAMISU=33; } }''',
    'android/util/Log.java': '''package android.util;
public class Log { public static int backs, bars;
 public static int i(String tag,String msg){if(tag.equals("TARVOKA_BACK_BRIDGE"))backs++;if(tag.equals("TARVOKA_NAV_VISIBLE_LAB"))bars++;return 0;} }''',
    'android/view/WindowInsets.java': '''package android.view;
public class WindowInsets { public static class Type { public static int statusBars(){return 1;} public static int navigationBars(){return 2;} } }''',
    'android/view/WindowInsetsController.java': '''package android.view;
public class WindowInsetsController { public static final int BEHAVIOR_DEFAULT=1;
 public int behavior=-1,hidden,shown,calls;
 public void setSystemBarsBehavior(int value){behavior=value;calls++;}
 public void hide(int value){hidden=value;calls++;}
 public void show(int value){shown=value;calls++;} }''',
    'android/view/View.java': '''package android.view;
import java.util.ArrayDeque;
public class View { public final ArrayDeque<Runnable> queue=new ArrayDeque<>();
 public boolean post(Runnable r){queue.add(r);return true;}
 public void drain(){while(!queue.isEmpty())queue.remove().run();} }''',
    'android/view/Window.java': '''package android.view;
public class Window { public View decor=new View(); public WindowInsetsController controller=new WindowInsetsController();
 public View getDecorView(){return decor;} public WindowInsetsController getInsetsController(){return controller;} }''',
    'androidx/activity/OnBackPressedCallback.java': '''package androidx.activity;
public abstract class OnBackPressedCallback { public final boolean enabled;
 public OnBackPressedCallback(boolean enabled){this.enabled=enabled;} public abstract void handleOnBackPressed(); }''',
    'androidx/activity/OnBackPressedDispatcher.java': '''package androidx.activity;
public class OnBackPressedDispatcher { public Object owner; public OnBackPressedCallback callback; public int count;
 public void addCallback(Object owner,OnBackPressedCallback cb){this.owner=owner;callback=cb;count++;}
 public void dispatch(){if(callback==null || !callback.enabled)throw new AssertionError("Missing enabled callback");callback.handleOnBackPressed();} }''',
    'com/godot/game/GodotActivity.java': '''package com.godot.game;
import android.os.Bundle; import android.view.Window; import androidx.activity.OnBackPressedDispatcher;
public class GodotActivity { public final Window window=new Window(); public final OnBackPressedDispatcher dispatcher=new OnBackPressedDispatcher();
 public int created,back,focusEvents; public boolean focused,finishing,destroyed;
 public void onCreate(Bundle state){created++;} public void onBackPressed(){back++;}
 public void onWindowFocusChanged(boolean focus){focused=focus;focusEvents++;}
 public boolean hasWindowFocus(){return focused;} public boolean isFinishing(){return finishing;} public boolean isDestroyed(){return destroyed;}
 public Window getWindow(){return window;} public OnBackPressedDispatcher getOnBackPressedDispatcher(){return dispatcher;} }''',
}
TEST = '''package com.godot.game;
import android.os.Build; import android.os.Bundle; import android.util.Log;
public class BackBridgeTest {
    static void check(boolean ok,String reason){if(!ok)throw new AssertionError(reason);}
    static GodotApp create(int sdk){Build.VERSION.SDK_INT=sdk;GodotApp a=new GodotApp();a.onCreate(new Bundle());check(a.created==1,"super create exactly once");return a;}
    public static void main(String[] args){
        for(int sdk: new int[]{23,32,33,34,35,36}){
            GodotApp a=create(sdk);
            check(a.dispatcher.count==(sdk>=33?1:0),"Back registration API "+sdk);
            int old=Log.backs;
            if(sdk>=33){check(a.dispatcher.owner==a,"lifecycle owner");a.dispatcher.dispatch();a.dispatcher.dispatch();check(a.back==2 && Log.backs==old+2,"one superclass dispatch per committed Back");}
            else {a.onBackPressed();check(a.back==1 && Log.backs==old,"legacy superclass path unchanged");}
            a.onWindowFocusChanged(true);
            check(a.focusEvents==1,"super focus once");
            check(a.window.decor.queue.size()==(sdk>=36?1:0),"focus policy only API36");
            if(sdk<36)check(a.window.controller.calls==0,"older API bar policy untouched");
            else {a.window.decor.drain();check(a.window.controller.behavior==1 && a.window.controller.hidden==1 && a.window.controller.shown==2 && a.window.controller.calls==3,"API36 requests correct bars");}
        }
        System.out.println("PASS bridge API23/32 legacy, API33/34/35/36 Back dispatch, API35 bars untouched");
        for(String mode:new String[]{"focus","finishing","destroyed","controller"}){
            GodotApp a=create(36);int old=Log.bars;a.onWindowFocusChanged(true);
            if(mode.equals("focus"))a.onWindowFocusChanged(false);
            if(mode.equals("finishing"))a.finishing=true;
            if(mode.equals("destroyed"))a.destroyed=true;
            if(mode.equals("controller"))a.window.controller=null;
            a.window.decor.drain();
            check(Log.bars==old,"inactive focus request emitted "+mode);
            if(a.window.controller!=null)check(a.window.controller.calls==0,"inactive focus request mutated bars "+mode);
        }
        System.out.println("PASS bridge posted focus work refuses lost focus, finishing, destroyed and missing controller");
        GodotApp a=create(36);a.onWindowFocusChanged(false);check(a.window.decor.queue.isEmpty(),"lost focus never posts");
        a.onWindowFocusChanged(true);a.window.decor.drain();a.onWindowFocusChanged(false);a.onWindowFocusChanged(true);a.window.decor.drain();
        check(a.dispatcher.count==1 && a.window.controller.calls==6,"focus recovery retains single callback");
        a.dispatcher.dispatch();check(a.back==1,"single Back after focus recovery");
        System.out.println("PASS bridge focus recovery retains single lifecycle Back callback");
    }
}'''


def run():
    generated=bridge_activity(ACTIVITY)
    with tempfile.TemporaryDirectory(prefix='tarvoka-back-host-') as directory:
        root=Path(directory)
        sources={**STUBS,'com/godot/game/GodotApp.java':generated.decode(),'com/godot/game/BackBridgeTest.java':TEST}
        for name,content in sources.items():
            path=root/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_text(content,encoding='utf-8')
        classes=root/'classes'
        subprocess.run(['javac','--release','8','-d',str(classes),*map(str,sorted(root.rglob('*.java')))],check=True)
        subprocess.run(['java','-cp',str(classes),'com.godot.game.BackBridgeTest'],check=True)
    print('PASS generated bridge fixture SHA256 '+hashlib.sha256(generated).hexdigest())


if __name__=='__main__':
    run()
