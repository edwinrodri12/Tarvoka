#!/usr/bin/env python3
"""Prepare a disposable emulator-only QA checkout, never the production APK."""
import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path


def replace_once(text, before, after):
    if text.count(before) != 1:
        raise ValueError('Expected exactly one QA anchor: ' + before)
    return text.replace(before, after, 1)


def prepare(repo, mode_file):
    repo = repo.resolve()
    qa = repo / 'qa_android_ost43'
    if qa.exists():
        raise ValueError('QA checkout already modified; use a fresh disposable copy')
    project = repo / 'project.godot'
    preset = repo / 'export_presets.cfg'
    project_text = replace_once(project.read_text(), 'run/main_scene="res://scenes/Main.tscn"', 'run/main_scene="res://qa_android_ost43/runner.tscn"')
    preset_text = preset.read_text()
    for old, new in [('architectures/x86_64=false', 'architectures/x86_64=true'),
                     ('architectures/arm64-v8a=true', 'architectures/arm64-v8a=false'),
                     ('package/unique_name="com.edwinrodri12.tarvoka"', 'package/unique_name="com.edwinrodri12.tarvoka.audioqa"'),
                     ('package/name="TARVOKA"', 'package/name="TARVOKA Audio QA"')]:
        preset_text = replace_once(preset_text, old, new)
    music = repo / 'assets/audio/music'
    source = repo / 'tests/android_ost43'
    runner = (source / 'runner.gd').read_text()
    scene = replace_once((source / 'runner.tscn').read_text(), 'res://tests/android_ost43/runner.gd', 'res://qa_android_ost43/runner.gd')
    if (music / 'soundtrack_manifest.json').is_file():
        subprocess.run([sys.executable, str(repo/'tools/music/verify_ost43.py'), str(repo)], check=True)
        mode = 'originals'
    elif any(music.glob('*.ogg')):
        raise ValueError('Partial originals are forbidden; cannot silently replace them with fixtures')
    else:
        mode = 'fixtures'
        ids = []
        for line in (repo/'docs/OST43_MASTERS.sha256').read_text().splitlines():
            m = re.fullmatch(r'[0-9a-f]{64}  assets/audio/music/([a-z0-9_]+)\.ogg', line)
            if not m:
                raise ValueError('Invalid master inventory')
            ids.append(m.group(1))
        if len(ids) != 43 or len(set(ids)) != 43:
            raise ValueError('Expected 43 unique fixture identities')
        music.mkdir(parents=True, exist_ok=True)
        fixture = mode_file.with_name('qa_fixture.ogg')
        if fixture.exists():
            raise ValueError('Fixture staging file already exists')
        subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', 'sine=frequency=330:duration=128',
                        '-ac', '2', '-ar', '44100', '-c:a', 'libvorbis', str(fixture)], check=True)
        for name in ids:
            shutil.copyfile(fixture, music/(name+'.ogg'))
        fixture.unlink()
        runner = replace_once(runner, 'const EXPECT_REAL_MASTERS: bool=true', 'const EXPECT_REAL_MASTERS: bool=false')
    qa.mkdir()
    (qa/'runner.gd').write_text(runner)
    (qa/'runner.tscn').write_text(scene)
    project.write_text(project_text)
    preset.write_text(preset_text)
    mode_file.write_text(mode+'\n')
    print('PASS disposable audio QA setup: '+mode+'; x86_64 only; package com.edwinrodri12.tarvoka.audioqa')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo', type=Path)
    p.add_argument('--mode-file', type=Path, required=True)
    p.add_argument('--disposable-qa-checkout', action='store_true', required=True)
    a = p.parse_args()
    try:
        prepare(a.repo, a.mode_file.resolve())
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        p.exit(1, 'FAIL QA preparation: '+str(exc)+'\n')


if __name__ == '__main__':
    main()
