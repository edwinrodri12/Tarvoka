#!/usr/bin/env python3
"""Exercise physical geometry with the exact adapter and existing host doubles.

The doubles inject offsets/insets and do not reproduce Android rendering.
The unchanged baseline source and fixture must be supplied explicitly.
"""
import argparse
import hashlib
import importlib.util
import subprocess
import tempfile
from pathlib import Path

SOURCE = '767135744075240ba8fb858164dd9ecba5699ca1'
BASE = '47c17f157e20784401e7ad226a19ca8cd41615c4'


def blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()


def replace_once(text, old, new):
    if text.count(old) != 1:
        raise ValueError('Unexpected baseline fixture: '+old)
    return text.replace(old,new)


TEST = r'''package com.godot.game;
import android.app.Activity;
import android.graphics.Insets;
import android.util.Log;
import android.view.SurfaceView;
import android.view.ViewGroup;
import android.view.WindowInsets;
import org.godotengine.godot.Godot;
public class SafeInsetsGeometryTest {
    static int passed=0;
    static void check(boolean ok,String name){if(!ok)throw new AssertionError(name);}
    static void expect(TarvokaSafeInsets p,Activity a,String expected,String name){
        p.requestSnapshot(); a.drain();
        String actual=p.requestSnapshot(); a.drain();
        check(actual.equals(expected),name+": "+actual+" != "+expected);
        passed++; System.out.println("PASS "+name);
    }
    public static void main(String[] args){
        Godot godot=new Godot(); Activity a=godot.activity;
        ViewGroup decor=a.window.decor; SurfaceView surface=new SurfaceView();
        ViewGroup nested=new ViewGroup(); nested.children.add(surface); decor.children.add(nested);
        TarvokaSafeInsets p=new TarvokaSafeInsets(godot);
        expect(p,a,"1,0,0,2280,1080,0,0,2280,1014","nested full surface");
        decor.x=120;decor.y=48;surface.x=120;surface.y=48;
        expect(p,a,"1,120,48,2400,1128,120,48,2400,1062","nonzero physical window origin");
        Insets insets=decor.insets.injected;insets.left=60;insets.top=24;insets.right=32;insets.bottom=66;
        expect(p,a,"1,120,48,2400,1128,180,72,2368,1062","asymmetric cutouts and bottom bar");
        surface.x=180;surface.y=72;surface.width=2188;surface.height=990;
        expect(p,a,"1,180,72,2368,1062,180,72,2368,1062","already fitted physical surface");
        surface.x=140;surface.y=72;surface.width=2200;surface.height=1000;
        expect(p,a,"1,140,72,2340,1072,180,72,2368,1062","partially fitted surface preserves independent rectangles");
        surface.x=2368;surface.width=80;
        expect(p,a,"","touching but nonoverlapping safe rectangle rejected");
        surface.x=2500;
        expect(p,a,"","disjoint surface rejected");
        surface.x=180;surface.width=2188;surface.height=990;
        expect(p,a,"1,180,72,2368,1062,180,72,2368,1062","recovery after invalid surface");
        ViewGroup hidden=new ViewGroup();hidden.shown=false;hidden.children.add(new SurfaceView());decor.children.add(hidden);
        expect(p,a,"1,180,72,2368,1062,180,72,2368,1062","hidden nested second surface ignored");
        hidden.shown=true;
        expect(p,a,"","visible nested second surface rejected");
        hidden.children.clear();nested.shown=false;
        expect(p,a,"","hidden render subtree rejected");
        nested.shown=true;surface.width=0;
        expect(p,a,"","zero width render surface rejected");
        surface.width=2188;surface.height=0;
        expect(p,a,"","zero height render surface rejected");
        surface.height=990;insets.left=2280;
        expect(p,a,"","collapsed safe rectangle rejected");
        insets.left=60;WindowInsets original=decor.insets;decor.insets=null;
        expect(p,a,"","missing root insets rejected");
        decor.insets=original;decor.width=0;
        expect(p,a,"","uninitialized decor rejected");
        decor.width=2280;decor.height=0;
        expect(p,a,"","zero height decor rejected");
        decor.height=1080;a.window.decor=null;
        expect(p,a,"","missing decor rejected");
        a.window.decor=decor;
        expect(p,a,"1,180,72,2368,1062,180,72,2368,1062","recovery after invalid decor and insets");
        decor.x=-120;decor.y=-24;decor.width=1000;decor.height=600;
        surface.x=-60;surface.y=0;surface.width=908;surface.height=510;
        expect(p,a,"1,-60,0,848,510,-60,0,848,510","negative screen origin preserved");
        check(Log.warnings==0,"normal geometry transitions logged exceptions");
        check(passed==20,"fixture inventory");
        System.out.println("PASS 20 physical geometry fixtures; no exception warnings");
    }
}'''


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source',type=Path,required=True)
    p.add_argument('--baseline',type=Path,required=True)
    p.add_argument('--negative-tests',action='store_true')
    a=p.parse_args()
    raw=a.source.read_bytes(); baseline=a.baseline.read_bytes()
    if blob(raw)!=SOURCE or blob(baseline)!=BASE:
        raise ValueError('Wrong exact source or baseline fixture')
    spec=importlib.util.spec_from_file_location('baseline_insets',a.baseline)
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    stubs=dict(module.STUBS)
    key='android/view/View.java'
    stubs[key]=replace_once(stubs[key],'public int width=2280,height=1080;','public int width=2280,height=1080,x=0,y=0;')
    stubs[key]=replace_once(stubs[key],'p[0]=0;p[1]=0;','p[0]=x;p[1]=y;')
    key='android/view/WindowInsets.java'
    stubs[key]=replace_once(stubs[key],'public Runnable duringRead;','public Runnable duringRead; public Insets injected=new Insets(66);')
    stubs[key]=replace_once(stubs[key],'return new Insets(66);','if(t!=7)throw new IllegalArgumentException("wrong inset types");return injected;')
    with tempfile.TemporaryDirectory(prefix='tarvoka-insets-geometry-') as directory:
        root=Path(directory)
        for path,text in stubs.items():
            target=root/path;target.parent.mkdir(parents=True,exist_ok=True);target.write_text(text,encoding='utf-8')
        package=root/'com/godot/game';package.mkdir(parents=True)
        (package/'TarvokaSafeInsets.java').write_bytes(raw)
        (package/'SafeInsetsHostTest.java').write_text(module.TEST,encoding='utf-8')
        (package/'SafeInsetsGeometryTest.java').write_text(TEST,encoding='utf-8')
        classes=root/'classes'
        subprocess.run(['javac','--release','8','-d',str(classes),*map(str,sorted(root.rglob('*.java')))],check=True)
        for name in ('SafeInsetsHostTest','SafeInsetsGeometryTest'):
            subprocess.run(['java','-cp',str(classes),'com.godot.game.'+name],check=True)
        if a.negative_tests:
            variants=(
                ('omit decor offset','location[0]+excluded.left','excluded.left','nonzero physical window origin'),
                ('ignore top cutout','location[1]+excluded.top','location[1]','asymmetric cutouts and bottom bar'),
                ('ignore hidden views','if (!view.isShown()) return;','// injected fault: hidden views included','hidden nested second surface ignored'),
                ('accept touching surface','Math.max(l,sl) >= Math.min(r,sr)','Math.max(l,sl) > Math.min(r,sr)','touching but nonoverlapping safe rectangle rejected'),
                ('collapse geometry into decor','surface.getLocationOnScreen(location);','decor.getLocationOnScreen(location);','already fitted physical surface'),
            )
            # The exact input is authenticated above; mutate only copies in
            # the disposable compilation directory, never the supplied source.
            for label,old,new,expected in variants:
                (package/'TarvokaSafeInsets.java').write_text(replace_once(raw.decode('utf-8'),old,new),encoding='utf-8')
                subprocess.run(['javac','--release','8','-d',str(classes),*map(str,sorted(root.rglob('*.java')))],check=True)
                result=subprocess.run(['java','-cp',str(classes),'com.godot.game.SafeInsetsGeometryTest'],capture_output=True,text=True)
                if result.returncode==0 or 'java.lang.AssertionError: '+expected+':' not in result.stderr:
                    raise AssertionError('Mutation was not rejected by intended fixture: '+label+' '+result.stderr)
                print('PASS reject '+label)
    print('PASS exact Java and baseline blobs; host doubles only; Android runtime not certified')


if __name__=='__main__':main()
