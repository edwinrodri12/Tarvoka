#!/usr/bin/env python3
"""Assemble the exact combined Main audio candidate in an isolated checkout.

Never change either source branch or the original WAVs. This port preserves
the canonical SFX board/Main scripts and detached standalone settings. The
actual active Main has one four-control panel and the music scene bridge,
without a second tactical-action listener.
"""
from pathlib import Path
import hashlib
import shutil
import subprocess
import sys

SFX = "7ffb0a35668de6134fe6293e08c97af65d6cbc40"
MUSIC = "178135f3d583a4ee2fd8af66cc1629b800cc222e"
REFERENCE = "a25feea19ccf9b7a119036c82c86d93fe8b4f0a4"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def blob(p):
    raw = p.read_bytes()
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def replace(s, old, new):
    check(s.count(old) == 1, "source anchor changed: " + old[:100])
    return s.replace(old, new)


def exact(p, sha):
    check(blob(p) == sha, "unexpected input blob: " + str(p))


def copy_new(src, dst):
    check(src.is_file() and not dst.exists(), "not a new path: " + str(dst))
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)
    check(src.read_bytes() == dst.read_bytes(), "copy differs: " + str(dst))


def git_head(p):
    return subprocess.check_output(["git", "-C", str(p), "rev-parse", "HEAD"], text=True).strip()


def assemble(root, music, ref):
    check(not (root / ".git").exists() and (root / "receipts").is_dir(),
          "isolated candidate with receipts required")
    check(git_head(music) == MUSIC and git_head(ref) == REFERENCE, "pinned input checkout changed")
    exact(root / "scripts/ui/Main.gd", "491826a9649f7ecd1c96647488267e46c8f66099")
    exact(root / "scripts/ui/TouchBoard.gd", "1cbfd492fa68a612dae991dbb7caea450f3d7945")
    exact(root / "scripts/ui/SettingsHomeScreen.gd", "0b3f1ffe776535cbd5a92504f40cf10b3c964ad5")
    exact(root / "scenes/Main.tscn", "adc4fa265535f8d969a646c6a2a7bfa69dc61687")
    exact(root / "project.godot", "fd7aae9756a73c7ed519b1cb2f73ff9062d4c8a9")
    exact(music / "scripts/audio/MainAudioBridge.gd", "1dfaf36ff3b94e24de333967d342790edd03c920")
    exact(music / "scripts/audio/CampaignAudioRouter.gd", "46cad060125f3b28643ae40119b801ed9ef32adc")
    exact(ref / "scripts/audio/AudioPreferencesV2.gd", "84df9a8bd605b70763f61afe728ce857ccee38c0")
    exact(ref / "tools/patch_joint_audio_contract.py", "ed9c1e5b6141f32403222ab86d0a28182aa9f6f3")
    changed = []
    for name in ["AudioDirector", "AudioPreferences", "MainAudioBridge", "CampaignAudioRouter"]:
        path = Path("scripts/audio") / (name + ".gd")
        copy_new(music / path, root / path)
        changed.append(str(path))
    for name in ["AudioPreferencesV2", "AudioSettingsPanel"]:
        path = Path("scripts/audio") / (name + ".gd")
        copy_new(ref / path, root / path)
        changed.append(str(path))
    bank = Path("assets/audio/v1")
    waves = sorted((music / bank).glob("*.wav"))
    check(len(waves) == 12, "unexpected original music inventory")
    for wav in waves:
        path = bank / wav.name
        copy_new(wav, root / path)
        changed.append(str(path))
    subprocess.run([sys.executable, str(ref / "tools/patch_joint_audio_contract.py"), str(root)], check=True)
    changed.append("scripts/audio/SfxMixerV1.gd")
    path = root / "scripts/audio/MainAudioBridge.gd"
    s = path.read_text()
    s = replace(s, ' or not board.has_signal("tactical_action_committed")', '')
    s = replace(s, '    board.connect("tactical_action_committed",_on_action)\n', '')
    start = s.index("func _human_action_allowed()")
    end = s.index("func _on_phase(", start)
    s = s[:start] + '# Tactical move/attack/impact receipts belong exclusively to TouchBoard SFX.\n' + s[end:]
    s = replace(s, '    settings.call("bind_audio",director)', '    if director.music==null:\n        director.queue_free()\n        return\n    settings.call("bind_audio",director)')
    path.write_text(s)
    path = root / "scenes/Main.tscn"
    s = path.read_text()
    s = replace(s, "load_steps=2", "load_steps=3")
    s = replace(s, '[ext_resource type="Script" path="res://scripts/ui/Main.gd" id="1"]', '[ext_resource type="Script" path="res://scripts/ui/Main.gd" id="1"]\n[ext_resource type="Script" path="res://scripts/audio/MainAudioBridge.gd" id="2_audio"]')
    s += '\n[node name="AudioBridge" type="Node" parent="."]\nscript = ExtResource("2_audio")\n'
    path.write_text(s)
    changed.append("scenes/Main.tscn")
    path = root / "project.godot"
    s = replace(path.read_text(), "[display]", '[autoload]\n\nCampaignAudioRouter="*res://scripts/audio/CampaignAudioRouter.gd"\n\n[display]')
    path.write_text(s)
    changed.append("project.godot")
    path = root / "scripts/ui/SettingsHomeScreen.gd"
    s = path.read_text()
    s = replace(s, 'const SfxMixer = preload("res://scripts/audio/SfxMixerV1.gd")', 'const SfxMixer = preload("res://scripts/audio/SfxMixerV1.gd")\nconst UnifiedPanel=preload("res://scripts/audio/AudioSettingsPanel.gd")\nconst Director=preload("res://scripts/audio/AudioDirector.gd")\nvar audio_panel: UnifiedPanel')
    s = replace(s, "    sync_from(board,minimap_preference)\n    _change_category(0)", "    sync_from(board,minimap_preference)\n    if is_instance_valid(audio_panel):\n        audio_panel.reload()\n    _change_category(0)")
    s = replace(s, "func _sound_level_changed(value: float,key: String) -> void:\n", """# Detached fixtures and standalone SFX remain unchanged. Only the active
# scene director switches the existing fifth category to the unified panel.
func bind_audio(director: Director) -> void:
    if not is_instance_valid(director) or is_instance_valid(audio_panel) or primary==null:
        return
    audio_panel=UnifiedPanel.new()
    audio_panel.bind_audio(director)
    primary.add_child(audio_panel)
    sound_panel.hide()
    for slider in sound_levels.values():
        slider.editable=false
    _refresh()
    _reflow()

func _sound_level_changed(value: float,key: String) -> void:
    if is_instance_valid(audio_panel):
        return
""")
    s = replace(s, "    category_index = index\n", "    if index==4 and category_index!=4 and is_instance_valid(audio_panel):\n        audio_panel.reload()\n    category_index = index\n")
    s = replace(s, "    sound_panel.visible=category_index==4\n", "    var combined: bool=is_instance_valid(audio_panel)\n    sound_panel.visible=category_index==4 and not combined\n    if combined:\n        audio_panel.visible=category_index==4\n        if category_index==4:\n            section_heading.text=\"MEZCLA DE AUDIO\"\n            section_caption.text=\"General, música, efectos y ambiente.\"\n    footer_note.text=\"PULSA APLICAR PARA GUARDAR\" if combined and category_index==4 else \"LOS CAMBIOS SE GUARDAN AUTOMÁTICAMENTE\"\n")
    s = replace(s, '        secondary_badges.text="Preferencias independientes de las partidas y de la música."', '''        secondary_badges.text="Preferencias independientes de las partidas y de la música."
        if combined:
            detail_copy.text="Cuatro niveles independientes. General controla toda la mezcla. La prueba utiliza el volumen guardado. Pulsa APLICAR para confirmar."
            secondary_badges.text="Un perfil de sonido · sin cambios en las partidas."''')
    path.write_text(s)
    changed.append("scripts/ui/SettingsHomeScreen.gd")
    # Verify critical tactical scripts remain byte-exact after assembly.
    exact(root / "scripts/ui/Main.gd", "491826a9649f7ecd1c96647488267e46c8f66099")
    exact(root / "scripts/ui/TouchBoard.gd", "1cbfd492fa68a612dae991dbb7caea450f3d7945")
    check(len(set(changed)) == len(changed), "duplicate assembly path")
    (root / "receipts/assembled-paths.txt").write_text("\n".join(sorted(changed)) + "\n")
    print("PASS exact isolated Main audio assembly: %d source paths; Main and TouchBoard unchanged" % len(changed))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: assemble_unified_main_audio.py ISOLATED_PROJECT MUSIC_CHECKOUT REFERENCE_CHECKOUT")
    assemble(*(Path(p).resolve() for p in sys.argv[1:]))
