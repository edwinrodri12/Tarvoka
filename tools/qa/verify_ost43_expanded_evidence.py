#!/usr/bin/env python3
"""Verify native OST43 15/18-suite evidence, including actual campaign routes."""
import argparse
import json
import math
from pathlib import Path
import re
from verify_ost43_native_evidence import SUITES, index, need, read_zip, verify

EXPANDED = {
    **SUITES,
    'test_ost43_all_campaign_routes': 'PASS OST43 ALL CAMPAIGN ROUTES:',
    'test_ost43_prologue_route_races': 'PASS OST43 PROLOGUE ROUTE:',
    'test_sfx_unified_actual_main': 'Unified actual Main: checks=47 failures=0',
}
SAFE = {
    **EXPANDED,
    'test_ost43_director_reentry_isolation': 'OST43_REENTRY_CONTRACT checks=',
    'test_audio_settings_safe_area_composition': 'PASS 28 audio controls across four safe samples;',
    'test_3d_quality_audio_scope': 'PASS 3D quality switches preserve live audio scope;',
}
EXPECTED = [
    'antes_del_primer_disparo','silencio_de_radar','antes_del_primer_disparo','antes_del_primer_disparo','antes_del_primer_disparo','antes_del_primer_disparo','oceanos_de_guerra','muralla_de_hierro','muralla_de_hierro','punta_de_lanza',
    'punta_de_lanza','muralla_de_hierro','cielo_en_llamas','muralla_de_hierro','oceanos_de_guerra','muralla_de_hierro','silencio_de_radar','fronteras_en_llamas','fronteras_en_llamas','oceanos_de_guerra',
    'precio_de_la_victoria','precio_de_la_victoria','precio_de_la_victoria','ultima_linea','alas_supersonicas','precio_de_la_victoria','abismo_hostil','precio_de_la_victoria','cuenta_regresiva','precio_de_la_victoria',
    'expediente_nudo_siete','silencio_de_radar','expediente_nudo_siete','muralla_de_hierro','expediente_nudo_siete','expediente_nudo_siete','oceanos_de_guerra','expediente_nudo_siete','expediente_nudo_siete','expediente_nudo_siete',
    'precio_de_la_paz','precio_de_la_paz','precio_de_la_paz','oceanos_de_guerra','muralla_de_hierro','precio_de_la_paz','tormenta_de_acero','precio_de_la_paz','jefe_final','precio_de_la_paz',
]


def validate_routes(receipt, manifest, source):
    need(receipt['source_commit'] == source and receipt['failures'] == 0 and receipt['checks'] == 728, 'Campaign source/check count mismatch')
    rows = receipt['routes']
    need(len(rows) == 50 and [r['chapter'] for r in rows] == list(range(1,51)), 'Campaign chapter inventory mismatch')
    for chapter, row in enumerate(rows, 1):
        track = EXPECTED[chapter-1]
        need(row['scene'] == f'res://scenes/CampaignChapter{chapter:02d}.tscn' and row['track'] == track, f'Campaign route mismatch: {chapter}')
        original = manifest[track]
        need(row['loop'] is True and original['loop'] is True, f'Campaign loop mismatch: {chapter}')
        need(math.isfinite(row['duration']) and abs(row['duration']-original['seconds']) < .12, f'Campaign duration mismatch: {chapter}')
        need(math.isfinite(row['gain_db']) and abs(row['gain_db']-(original['gain_db']-8)) < .01, f'Campaign gain mismatch: {chapter}')
    return len(set(EXPECTED))


def verify_expanded(repo, native, loudness, source, native_sha, loudness_sha, mode):
    need(mode in ('composed','safe-geometry'), 'Invalid evidence mode')
    safe = mode == 'safe-geometry'
    root = 'ost43-safe-geometry/' if safe else 'ost43-composed/'
    result = verify(repo,native,loudness,source,native_sha,loudness_sha,suites=SAFE if safe else EXPANDED,native_root=root)
    manifest = index(json.loads((repo/'assets/audio/music/soundtrack_manifest.json').read_text())['tracks'])
    with read_zip(native,native_sha) as n:
        need(n.testzip() is None, 'Native evidence CRC failure')
        routes = json.loads(n.read('ost43-campaign-routes/routes.json'))
        distinct = validate_routes(routes,manifest,source)
        prologue = n.read(root+'test_ost43_prologue_route_races.log').decode()
        need(sum(line == 'OST43 PROLOGUE ROUTE: checks=17 failures=0' for line in prologue.splitlines()) == 1, 'Prologue check count mismatch')
        if safe:
            ownership = n.read(root+'test_ost43_director_reentry_isolation.log').decode()
            need(len(re.findall(r'^OST43_REENTRY_CONTRACT checks=[1-9][0-9]* failures=0 original_masters=true$',ownership,re.M)) == 1,'Original owner reentry mismatch')
    with read_zip(loudness,loudness_sha) as l:
        need(l.testzip() is None,'Loudness evidence CRC failure')
    result.update({'mode':mode,'actual_campaign_scenes':50,'campaign_checks':728,'distinct_campaign_scores':distinct,'prologue_checks':17,'actual_main_checks':47,'safe_geometry_native_gates':safe})
    return result


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for key in ('repo','native','loudness'):
        p.add_argument(key,type=Path)
    p.add_argument('--source',required=True); p.add_argument('--native-sha',required=True); p.add_argument('--loudness-sha',required=True)
    p.add_argument('--mode',choices=('composed','safe-geometry'),required=True); p.add_argument('--receipt',type=Path,required=True)
    a=p.parse_args(); result=verify_expanded(a.repo,a.native,a.loudness,a.source,a.native_sha,a.loudness_sha,a.mode)
    a.receipt.parent.mkdir(parents=True,exist_ok=True); a.receipt.write_text(json.dumps(result,indent=2)+'\n')
    print(f"PASS OST43 expanded evidence: {result['native_suites']} suites, 50 actual scenes, 728 campaign checks")
