#!/usr/bin/env python3
"""Replay immutable historical API36 data and separate synthetic API35 tests."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import unittest
import zipfile
import android_system_bar_policy as policy

PIN='4f5699b61622e14f3e274765d5d1fb9d68e37cbf51bcaab6b117c29c9940835a'
BASE='pending_orders/android/'
PHASES=('before','dispatch','after')
POINTS=('home','end_initial','select_a','preview_a','cancel_a','restage_a','confirm_a','select_b','preview_b','home_cold','unselected_b_dest','select_b_cold','restage_b','confirm_b')


def digest(raw):return hashlib.sha256(raw).hexdigest()


def replay(path):
    policy.need(digest(path.read_bytes())==PIN,'Wrong historical runtime archive')
    with zipfile.ZipFile(path) as z:
        policy.need(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None,'Invalid archive')
        def load(n):return json.loads(z.read(n))
        device=load(BASE+'device.json')
        policy.need(device['sdk']=='36' and device['navigation_mode']=='2','Wrong historical device')
        receipt=load(BASE+'pending-order-receipt.json')
        policy.need(receipt['status']=='PASS' and receipt['schema']==7 and receipt['physical_phone'] is False,'Historical trial not approved')
        old=load('pending_orders/nav-visible-replay.json')
        hud=load('pending_orders/safe-hud-phase-replay.json')
        menus=load('pending_orders/safe-menu-replay.json')
        policy.need(hud['status']=='PASS' and hud['phases']==18 and menus['status']=='PASS' and menus['route_taps']==14,'Missing historical proof')
        actions=0; menu_phases=0; controls=0; top_rejections=0
        for name in POINTS:
            a=load(BASE+name+'-tap.json')
            for phase in PHASES:
                f=load(BASE+f'focus-tap-{name}-{phase}.json')
                policy.need(f['pid']==a['pid'],'Focus PID mismatch')
                bars=policy.check_action(f['windows'],'36',a)
                policy.need(bars==old['actions'][name][phase]['bars'],'Historical API36 policy changed')
                actions+=1
                # The very same observed rectangles can be used as synthetic
                # API35 data only after explicitly changing status visibility.
                if phase=='dispatch':
                    visible=re.sub(r'(type=statusBars\b[^\n]*?visible=)false',r'\g<1>true',f['windows'])
                    policy.need(policy.observe(visible,'35')['statusBars']['visible'],'Fixture did not expose status bar')
        for i in range(14):
            folder=BASE+f'safe-menu/{i:02d}/'
            a=load(folder+'action.json')
            policy.need(a['kind']=='tap','Unexpected historical menu action')
            observed=[]
            for phase in PHASES:
                f=load(folder+phase+'-focus.json')
                bars=policy.check_action(f['windows'],'36',{'physical':a['points']})
                observed.append(bars);menu_phases+=1
                if phase=='dispatch':
                    visible=re.sub(r'(type=statusBars\b[^\n]*?visible=)false',r'\g<1>true',f['windows'])
                    try:policy.check_action(visible,'35',{'physical':a['points']})
                    except ValueError as exc:
                        policy.need(str(exc)=='Action intersects system bar or lacks safe margin','Unexpected fixture rejection')
                        top_rejections+=1
            policy.need(observed[0]==observed[1]==observed[2],'Menu bar geometry changed')
        for key,row in hud['records'].items():
            f=load(BASE+f"focus-tap-{row['name']}-{row['phase']}.json")
            bars=policy.observe(f['windows'],'36')
            policy.check_controls(row['native_snapshot'],bars,row['controls'])
            controls+=len(row['controls'])
        return {'status':'PASS','archive_sha256':PIN,'historical_sdk':36,'tactical_focus_phases':actions,
                'menu_focus_phases':menu_phases,'hud_phases':len(hud['records']),'hud_controls':controls,
                'synthetic_api35_old_menu_points_rejected':top_rejections,'api35_runtime_certified':False,
                'production_approved':False}


def fixture(status='true',nav='true',hint=True):
    return (f'InsetsSource type=statusBars frame=[0,0][2280,66] visible={status}'+(' sideHint=TOP' if hint else '')+'\n'
            f'InsetsSource type=navigationBars frame=[0,1014][2280,1080] visible={nav}'+(' sideHint=BOTTOM' if hint else '')+'\n')


class Tests(unittest.TestCase):
    def test_historical_real_archive(self):
        report=replay(self.archive)
        self.assertEqual(report['tactical_focus_phases'],42)
        self.assertEqual(report['menu_focus_phases'],42)
        self.assertEqual(report['hud_phases'],18)
        self.assertEqual(report['synthetic_api35_old_menu_points_rejected'],7)
        print(json.dumps(report,sort_keys=True))

    def test_api35_observes_both_status_states(self):
        self.assertEqual(policy.bar_bounds(policy.observe(fixture(),'35')),[0,66,2280,1014])
        self.assertEqual(policy.bar_bounds(policy.observe(fixture(status='false'),'35')),[0,0,2280,1014])
        self.assertEqual(policy.observe(fixture(hint=False),'35'),policy.observe(fixture(),'35'))

    def test_api36_remains_strict(self):
        for dump in (fixture(),fixture(status='false',hint=False)):
            with self.assertRaises(ValueError):policy.observe(dump,'36')
        policy.observe(fixture(status='false'),'36')

    def test_actions_both_edges(self):
        for y in (0,66,73,1007,1014):
            with self.assertRaises(ValueError):policy.check_action(fixture(),'35',{'physical':[100,y]})
        for y in (74,1006):policy.check_action(fixture(),'35',{'physical':[100,y]})
        policy.check_action(fixture(),'35',{'name':'cancel_a','method':'SYSTEM_EDGE_SWIPE','physical':None,'swipe':list(policy.SWIPE)})

    def test_native_and_control_top_guard(self):
        bars=policy.observe(fixture(),'35')
        valid='1,0,0,2280,1080,0,66,2280,1014'
        self.assertEqual(policy.native_bounds(valid,bars),[0,74,2280,1006])
        with self.assertRaisesRegex(ValueError,'overlaps measured bars'):
            policy.native_bounds(valid.replace(',0,66,',',0,0,'),bars)
        with self.assertRaisesRegex(ValueError,'Control outside'):
            policy.check_controls(valid,bars,{'old':[10,28,90,94]})
        policy.check_controls(valid,bars,{'new':[10,74,90,140]})

    def test_already_fitted_surface_and_cutout(self):
        bars=policy.observe(fixture(),'35')
        self.assertEqual(policy.native_bounds('1,0,66,2280,1014,0,66,2280,1014',bars),[0,66,2280,1014])
        self.assertEqual(policy.native_bounds('1,0,0,2280,1080,24,66,2232,1014',bars),[32,74,2224,1006])

    def test_invalid_observations(self):
        for dump in ('',fixture(nav='false'),fixture()+fixture(status='false'),fixture().replace('sideHint=TOP','sideHint=LEFT'),fixture().replace('[2280,66]','[2200,66]')):
            with self.assertRaises(ValueError):policy.observe(dump,'35')
        with self.assertRaises(ValueError):policy.observe(fixture(),'34')

    def test_duplicate_identical_observations(self):
        self.assertEqual(policy.observe(fixture()*2,'35'),policy.observe(fixture(),'35'))

    def test_invalid_snapshot_and_controls(self):
        bars=policy.observe(fixture(),'35')
        for raw in ('','2,0,0,2280,1080,0,66,2280,1014','1,-1,0,2280,1080,0,66,2280,1014','1,0,0,2280,1080,0,66,2280,1080','1,0,0,2280,1080,0,66,1,67'):
            with self.assertRaises(ValueError):policy.native_bounds(raw,bars)
        for rect in ([0,74,0,80],[0,74,float('nan'),100],[0,74,2281,100],['0',74,100,100]):
            with self.assertRaises(ValueError):policy.check_controls('1,0,0,2280,1080,0,66,2280,1014',bars,{'bad':rect})


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archive',type=Path)
    Tests.archive=p.parse_args().archive
    unittest.main(argv=[__file__],verbosity=2)
