#!/usr/bin/env python3
"""Deterministic concurrent lease tests for the exact M06 Java adapter.

Runs real production Java with independent Android/Godot doubles, not on a device.
"""
import argparse
import hashlib
from pathlib import Path
import subprocess
import tempfile

PIN='2b3d2dc52af9574c306c51e9a84e090f2f72a1fb'
STUBS={
'android/graphics/Insets.java': 'package android.graphics; public class Insets { public int left,top,right,bottom=66; }',
'android/os/Build.java': 'package android.os; public class Build { public static class VERSION { public static volatile int SDK_INT=36; } }',
'android/util/Log.java': '''package android.util;
import java.util.concurrent.atomic.AtomicInteger;
public class Log { public static final AtomicInteger infos=new AtomicInteger(), warnings=new AtomicInteger();
 public static int i(String t,String m){return infos.incrementAndGet();} public static int w(String t,String m,Throwable e){return warnings.incrementAndGet();} }''',
'android/view/WindowInsets.java': '''package android.view;
import android.graphics.Insets;
public class WindowInsets { public volatile Runnable readHook; public volatile boolean broken;
 public boolean isVisible(int t){return true;} public Insets getInsets(int t){Runnable r=readHook;if(r!=null)r.run();if(broken)throw new IllegalStateException("read failure");return new Insets();}
 public static class Type { public static int navigationBars(){return 2;} public static int systemBars(){return 3;} public static int displayCutout(){return 4;} } }''',
'android/view/View.java': '''package android.view;
public class View { public int width=2280,height=1080; public WindowInsets insets=new WindowInsets();
 public boolean isShown(){return true;} public int getWidth(){return width;} public int getHeight(){return height;}
 public WindowInsets getRootWindowInsets(){return insets;} public void getLocationOnScreen(int[] p){p[0]=0;p[1]=0;} }''',
'android/view/ViewGroup.java': '''package android.view;
import java.util.ArrayList; public class ViewGroup extends View { public ArrayList<View> children=new ArrayList<>();
 public int getChildCount(){return children.size();} public View getChildAt(int i){return children.get(i);} }''',
'android/view/SurfaceView.java':'package android.view; public class SurfaceView extends View {}',
'android/view/Window.java':'package android.view; public class Window { public ViewGroup decor=new ViewGroup(); public View getDecorView(){return decor;} }',
'android/app/Activity.java': '''package android.app;
import android.view.Window; import java.util.concurrent.ConcurrentLinkedQueue;
public class Activity { public Window window=new Window(); public volatile boolean destroyed,finishing,inline,reject; public volatile Runnable postHook;
 public ConcurrentLinkedQueue<Runnable> queue=new ConcurrentLinkedQueue<>();
 public boolean isFinishing(){return finishing;} public boolean isDestroyed(){return destroyed;} public boolean hasWindowFocus(){return true;}
 public Window getWindow(){return window;} public void runOnUiThread(Runnable r){Runnable h=postHook;if(h!=null)h.run();if(reject)throw new IllegalStateException("post failure");if(inline)r.run();else queue.add(r);}
 public void one(){Runnable r=queue.poll();if(r==null)throw new AssertionError("empty queue");r.run();} }''',
'org/godotengine/godot/Godot.java':'package org.godotengine.godot; import android.app.Activity; public class Godot { public volatile Activity activity; }',
'org/godotengine/godot/plugin/GodotPlugin.java':'''package org.godotengine.godot.plugin;
import android.app.Activity; import org.godotengine.godot.Godot; public abstract class GodotPlugin {final Godot g;public GodotPlugin(Godot g){this.g=g;}public abstract String getPluginName();public Activity getActivity(){return g.activity;} }''',
'org/godotengine/godot/plugin/UsedByGodot.java':'package org.godotengine.godot.plugin; import java.lang.annotation.*; @Retention(RetentionPolicy.RUNTIME) public @interface UsedByGodot {}',
}
TEST=r'''package com.godot.game;
import android.app.Activity;
import android.view.SurfaceView;
import android.util.Log;
import org.godotengine.godot.Godot;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicReference;
public class ThreadedLeaseTest {
 static void check(boolean ok,String msg){if(!ok)throw new AssertionError(msg);}
 static Activity activity(int width){Activity a=new Activity();SurfaceView s=new SurfaceView();s.width=width;a.window.decor.children.add(s);return a;}
 static String sample(int width){return "1,0,0,"+width+",1080,0,0,2280,1014";}
 static void waitFor(CountDownLatch l){try{check(l.await(5,TimeUnit.SECONDS),"latch timeout");}catch(InterruptedException e){throw new AssertionError(e);}}
 static class Gate {final CountDownLatch entered=new CountDownLatch(1),release=new CountDownLatch(1);void block(){entered.countDown();waitFor(release);}}
 static class Worker {final AtomicReference<Throwable> failure=new AtomicReference<>();final Thread thread;
  Worker(Runnable r){thread=new Thread(()->{try{r.run();}catch(Throwable e){failure.set(e);}});thread.setDaemon(true);thread.start();}
  void join(){try{thread.join(6000);}catch(InterruptedException e){throw new AssertionError(e);}check(!thread.isAlive(),"worker timeout");if(failure.get()!=null)throw new AssertionError(failure.get());}}
 static class Fixture {final Godot g=new Godot();final Activity old=activity(2280),next=activity(1800);final TarvokaSafeInsets p;
  Fixture(){g.activity=old;p=new TarvokaSafeInsets(g);Log.infos.set(0);Log.warnings.set(0);}}
 static void swap(boolean fail,boolean scheduling){
  Fixture f=new Fixture(); Gate gate=new Gate(); Worker worker;
  if(scheduling){f.old.postHook=gate::block;f.old.reject=fail;worker=new Worker(()->check(f.p.requestSnapshot().isEmpty(),"obsolete scheduling return"));}
  else {f.old.window.decor.insets.readHook=gate::block;f.old.window.decor.insets.broken=fail;check(f.p.requestSnapshot().isEmpty(),"initial capture");worker=new Worker(f.old::one);}
  try{
   waitFor(gate.entered);f.g.activity=f.next;
   check(f.p.requestSnapshot().isEmpty()&&f.next.queue.size()==1,"new owner cannot schedule while old blocked");
   f.next.one();check(f.p.requestSnapshot().equals(sample(1800)),"new owner cannot publish while old blocked");
   check(f.next.queue.size()==1,"new owner pending request");
   gate.release.countDown();worker.join();if(scheduling&&!fail)f.old.one();
   check(f.p.requestSnapshot().equals(sample(1800)),"obsolete task erased replacement sample");
   check(f.next.queue.size()==1,"obsolete task released replacement lease");
   check(Log.infos.get()==1,"obsolete task logged stale geometry");check(Log.warnings.get()==0,"obsolete task logged failure");
   f.next.one();check(f.p.requestSnapshot().equals(sample(1800)),"replacement not recoverable");f.next.one();
  }finally{gate.release.countDown();worker.join();}
  System.out.println("PASS blocked "+(scheduling?"scheduling":"capture")+" / "+(fail?"exception":"success"));
 }
 static void coalesce(){
  Fixture f=new Fixture();Gate gate=new Gate();f.old.postHook=gate::block;
  Worker owner=new Worker(()->check(f.p.requestSnapshot().isEmpty(),"initial post"));
  try{waitFor(gate.entered);Worker[] others=new Worker[12];for(int i=0;i<others.length;i++)others[i]=new Worker(()->{for(int j=0;j<50;j++)check(f.p.requestSnapshot().isEmpty(),"unexpected sample");});
   for(Worker w:others)w.join();check(f.old.queue.isEmpty(),"duplicate post while owner blocked");gate.release.countDown();owner.join();check(f.old.queue.size()==1,"duplicate pending callback");f.old.one();
   check(f.p.requestSnapshot().equals(sample(2280)),"coalesced sample absent");f.old.one();check(Log.infos.get()==1,"duplicate log");
  }finally{gate.release.countDown();owner.join();}
  System.out.println("PASS 600 concurrent requests coalesce before initial scheduling returns");
 }
 static void revoke(){Fixture f=new Fixture();Gate gate=new Gate();f.old.window.decor.insets.readHook=gate::block;
  f.p.requestSnapshot();Worker worker=new Worker(f.old::one);
  try{waitFor(gate.entered);f.old.destroyed=true;check(f.p.requestSnapshot().isEmpty(),"inactive query");f.old.destroyed=false;
   f.old.window.decor.insets.readHook=null;((SurfaceView)f.old.window.decor.children.get(0)).width=1700;
   f.p.requestSnapshot();f.old.one();check(f.p.requestSnapshot().equals(sample(1700)),"same-owner new lease missing");
   gate.release.countDown();worker.join();check(f.p.requestSnapshot().equals(sample(1700)),"revoked lease changed sample");
   check(f.old.queue.size()==1,"revoked lease released replacement");f.old.one();check(Log.infos.get()==1,"revoked lease logged");
  }finally{gate.release.countDown();worker.join();}
  System.out.println("PASS same-owner revoke while old read blocked");}
 static void inline(){Fixture f=new Fixture();f.old.inline=true;check(f.p.requestSnapshot().equals(sample(2280)),"synchronous UI callback lost sample");check(f.old.queue.isEmpty(),"inline queued");f.old.reject=true;check(f.p.requestSnapshot().isEmpty(),"inline failure not invalidated");f.old.reject=false;check(f.p.requestSnapshot().equals(sample(2280)),"inline recovery");System.out.println("PASS synchronous UI scheduling and recovery");}
 public static void main(String[] args){switch(args[0]){case "capture":swap(false,false);break;case "capture-error":swap(true,false);break;case "post":swap(false,true);break;case "post-error":swap(true,true);break;case "coalesce":coalesce();break;case "revoke":revoke();break;case "inline":inline();break;default:throw new AssertionError("unknown case");}}
}'''
CASES=('capture','capture-error','post','post-error','coalesce','revoke','inline')

def compile_source(root, source):
    package=root/'com/godot/game';package.mkdir(parents=True,exist_ok=True)
    (package/'TarvokaSafeInsets.java').write_bytes(source)
    classes=root/'classes'
    subprocess.run(['javac','--release','8','-d',str(classes),*map(str,sorted(root.rglob('*.java')))],check=True,capture_output=True,timeout=30)
    return classes

def run(classes,case):
    return subprocess.run(['java','-cp',str(classes),'com.godot.game.ThreadedLeaseTest',case],capture_output=True,text=True,timeout=25)

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',type=Path,required=True);p.add_argument('--negative-tests',action='store_true');a=p.parse_args();raw=a.source.read_bytes()
    if hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()!=PIN:raise ValueError('Wrong source blob')
    with tempfile.TemporaryDirectory(prefix='tarvoka-threaded-lease-') as d:
        root=Path(d)
        for path,text in STUBS.items():
            f=root/path;f.parent.mkdir(parents=True,exist_ok=True);f.write_text(text)
        package=root/'com/godot/game';package.mkdir(parents=True);(package/'ThreadedLeaseTest.java').write_text(TEST)
        classes=compile_source(root,raw)
        for case in CASES:
            result=run(classes,case)
            if result.returncode!=0:raise AssertionError(case+' '+result.stdout+result.stderr)
            print(result.stdout.strip())
        if a.negative_tests:
            mutations=[('stale publication','if (!owns(request, activity) || activity.isFinishing() || activity.isDestroyed()) return;','if (activity.isFinishing() || activity.isDestroyed()) return;','capture','obsolete task erased replacement sample'),('stale release','pending.compareAndSet(request, null);','pending.set(null);','capture','obsolete task released replacement lease'),('stale failure','if (!owns(request, activity)) return;\n            snapshot =','snapshot =','capture-error','obsolete task erased replacement sample')]
            for label,old,new,case,expected in mutations:
                text=raw.decode();count=text.count(old)
                if count!=(2 if label=='stale release' else 1):raise ValueError('Mutation anchor count: '+label)
                result=run(compile_source(root,text.replace(old,new).encode()),case)
                if result.returncode==0 or expected not in result.stderr:raise AssertionError('Mutation escaped intended check: '+label+' '+result.stdout+result.stderr)
                print('PASS rejected '+label)
    print('PASS exact Java threaded host suite; Android runtime not certified')
if __name__=='__main__':main()
