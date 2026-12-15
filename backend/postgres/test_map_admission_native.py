"""Native Godot acceptance for community map admission; no public publication."""
import argparse
from pathlib import Path

from map_admission import NativeMapValidator, prepare_map
from test_map_admission import sample, raw


def run(binary, root):
    validate = NativeMapValidator([str(binary), "--headless", "--path", str(root),
                                   "--script", "res://scripts/online/TrustedMapAdmissionV1.gd", "--"])
    for w, h in ((10,8),(24,18),(40,30)):
        result = prepare_map(raw(sample(w,h)), validate)
        assert result.get("ok") is True, (w,h,result)
        assert (result["width"],result["height"]) == (w,h)
    mixed = sample()
    mixed["terrain"][3][3] = "water"
    mixed["units"].extend([{"seat":0,"role":"patrol","x":3,"y":3},
                           {"seat":1,"role":"fighter","x":3,"y":3}])
    assert prepare_map(raw(mixed),validate)["ok"] is True

    for invalid_role in ("unknown_role","patrol"):
        data = sample()
        data["units"][0]["role"] = invalid_role
        assert prepare_map(raw(data),validate)=={"ok":False,"code":"invalid_map"}
    data = sample()
    data["terrain"][0][0] = "water"
    assert prepare_map(raw(data),validate)=={"ok":False,"code":"invalid_map"}
    data = sample()
    data["units"][1]["x"] = data["units"][1]["y"] = 0
    assert prepare_map(raw(data),validate)=={"ok":False,"code":"invalid_map"}
    print("PASS Workshop native admission: sizes, roles, terrain and layered occupancy")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--root",type=Path,default=Path.cwd())
    args = parser.parse_args()
    run(args.godot.resolve(),args.root.resolve())
