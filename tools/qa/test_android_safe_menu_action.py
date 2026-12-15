#!/usr/bin/env python3
"""Measured menu selection replay with separate synthetic API35 geometry."""
import argparse
import copy
import json
from pathlib import Path
import re
import unittest
import zipfile
import android_safe_menu_action as menu
from test_android_system_bar_policy import BASE, PIN, digest, fixture


def latest(raw,pid):
    native=None;row=None
    for line in raw.splitlines():
        n=re.fullmatch(r'I/TARVOKA_SAFE_INSETS\s*\(\s*(\d+)\): (1(?:,-?\d+){8})',line)
        m=re.fullmatch(r'[VDIWEAF]/godot\s*\(\s*(\d+)\): TARVOKA_SAFE_MENU (.+)',line,re.I)
        if n or m:menu.need((n or m)[1]==pid,'Foreign PID in menu receipt')
        if n:native=n[2]
        if m:
            row=json.loads(m[2]);menu.need(row['snapshot']==native,'Menu receipt not bound to native sample')
    menu.need(row is not None and row['snapshot']==native,'No current measured menu receipt')
    return row


class Tests(unittest.TestCase):
    def test_historical_actions_exact(self):
        self.assertEqual(digest(self.archive.read_bytes()),PIN)
        with zipfile.ZipFile(self.archive) as z:
            count=0
            for i in range(14):
                folder=BASE+f'safe-menu/{i:02d}/'
                a=json.loads(z.read(folder+'action.json'))
                for phase in ('before','dispatch'):
                    f=json.loads(z.read(folder+phase+'-focus.json'))
                    row=latest(z.read(folder+phase+'.log').decode(),f['pid'])
                    self.assertEqual(row['screen'],a['screen'])
                    self.assertEqual(menu.choose(row,f['windows'],'36',a['target']),{'kind':a['kind'],'points':a['points']})
                    count+=1
            self.assertEqual(count,28)
        print('PASS exact historical menu selection in 28 before/dispatch samples')

    def setUp(self):
        self.row={'screen':'story','snapshot':'1,0,0,2280,1080,0,66,2280,1014',
                  'viewport':[0,0,1520,720],'safe':[0,74/1.5,1520,(1006-74)/1.5],
                  'root':[0,0,1520,720],
                  'controls':{'back':{'rect':[12,62,116,62],'clip':[0,0,1520,720],'scroll':False,'disabled':False}}}

    def test_api35_current_target(self):
        self.assertEqual(menu.choose(self.row,fixture(),'35','back'),{'kind':'tap','points':[105,140]})
        old=copy.deepcopy(self.row);old['controls']['back']['rect'][1]=12
        with self.assertRaisesRegex(ValueError,'overlaps system area'):menu.choose(old,fixture(),'35','back')

    def test_reject_stale_native_and_projection(self):
        old=copy.deepcopy(self.row);old['snapshot']='1,0,0,2280,1080,0,0,2280,1014'
        with self.assertRaisesRegex(ValueError,'overlaps measured bars'):menu.choose(old,fixture(),'35','back')
        old=copy.deepcopy(self.row);old['safe'][1]=0
        with self.assertRaisesRegex(ValueError,'projection mismatch'):menu.choose(old,fixture(),'35','back')

    def test_reject_wrong_screen_size_or_inventory(self):
        for key,value in [('root',[0,0,1500,720]),('screen','unknown'),('controls',{})]:
            old=copy.deepcopy(self.row);old[key]=value
            with self.assertRaises(ValueError):menu.choose(old,fixture(),'35','back')
        with self.assertRaisesRegex(ValueError,'Unknown menu target'):menu.choose(self.row,fixture(),'35','other')

    def test_reject_disabled_or_undersized_target(self):
        for key,value in [('disabled',True),('rect',[12,62,43,62]),('clip',[0,0,1,1])]:
            old=copy.deepcopy(self.row);old['controls']['back'][key]=value
            with self.assertRaises(ValueError):menu.choose(old,fixture(),'35','back')

    def test_scrolled_target_and_clipping(self):
        row=copy.deepcopy(self.row)
        c=row['controls']['back'];c['scroll']=True;c['clip']=[0,60,600,300];c['rect']=[12,400,116,62]
        self.assertEqual(menu.choose(row,fixture(),'35','back'),{'kind':'scroll','points':[450,428,450,202,450]})
        c['rect'][1]=0
        self.assertEqual(menu.choose(row,fixture(),'35','back')['kind'],'scroll')
        c['rect'][1]=70
        self.assertEqual(menu.choose(row,fixture(),'35','back')['kind'],'tap')
        c['clip'][1]=0
        with self.assertRaisesRegex(ValueError,'overlaps system area'):menu.choose(row,fixture(),'35','back')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archive',type=Path)
    Tests.archive=p.parse_args().archive
    unittest.main(argv=[__file__],verbosity=2)
