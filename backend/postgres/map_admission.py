"""Workshop V1 admission preparation; no public publication or database writes."""
from decimal import Decimal
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import unicodedata

MAX_BYTES = 65536
MAX_REPLY = 1024
SIZES = {(10, 8), (24, 18), (40, 30)}
TILES = {"plain", "forest", "road", "mountain", "water"}
ROLE = re.compile(r"[a-z0-9_]{1,64}", re.ASCII)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate key")
        result[key] = value
    return result


def reject_constant(value):
    raise ValueError("nonfinite JSON")


def whole(value, low, high):
    return (type(value) in (int, Decimal) and low <= value <= high
            and value == int(value))


def canonical_map(raw):
    """Cheap strict shape checks; only Godot decides role/passability legality."""
    if type(raw) is not bytes or not 2 <= len(raw) <= MAX_BYTES:
        raise ValueError("map size")
    data = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object,
                      parse_float=Decimal, parse_constant=reject_constant)
    if type(data) is not dict or set(data) != {"schema_version", "title", "player_count", "terrain", "units", "fog"}:
        raise ValueError("map envelope")
    if not whole(data["schema_version"], 1, 1) or not whole(data["player_count"], 2, 2) or type(data["fog"]) is not bool:
        raise ValueError("map version or seats")
    title = data["title"]
    if (type(title) is not str or not title.strip() or len(title) > 80
            or any(unicodedata.category(ch) in ("Cc", "Cs", "Cf") for ch in title)):
        raise ValueError("map title")
    terrain = data["terrain"]
    if type(terrain) is not list or not terrain or type(terrain[0]) is not list:
        raise ValueError("terrain shape")
    w, h = len(terrain[0]), len(terrain)
    if (w, h) not in SIZES:
        raise ValueError("map dimensions")
    for row in terrain:
        if type(row) is not list or len(row) != w or any(type(tile) is not str or tile not in TILES for tile in row):
            raise ValueError("terrain tile")
    units = data["units"]
    if type(units) is not list or not 2 <= len(units) <= 128:
        raise ValueError("unit count")
    seats = set()
    for unit in units:
        if type(unit) is not dict or set(unit) != {"seat", "role", "x", "y"}:
            raise ValueError("unit envelope")
        if (not whole(unit["seat"], 0, 1) or not whole(unit["x"], 0, w-1)
                or not whole(unit["y"], 0, h-1) or type(unit["role"]) is not str
                or not ROLE.fullmatch(unit["role"])):
            raise ValueError("unit fields")
        for key in ("seat", "x", "y"):
            unit[key] = int(unit[key])
        seats.add(unit["seat"])
    if seats != {0, 1}:
        raise ValueError("both seats required")
    data["schema_version"] = 1
    data["player_count"] = 2
    # Preserve authored unit order: Godot assigns unit IDs by this sequence.
    document = json.dumps(data, ensure_ascii=False, sort_keys=True,
                          separators=(",", ":"), allow_nan=False).encode("utf-8")
    if len(document) > MAX_BYTES:
        raise ValueError("canonical map size")
    return document, w, h


def prepare_map(raw, validate):
    """Internal result only. Validation does not grant visibility or ranking."""
    try:
        document, width, height = canonical_map(raw)
    except (ValueError, TypeError, ArithmeticError, RecursionError):
        return {"ok": False, "code": "invalid_map"}
    digest = hashlib.sha256(document).hexdigest()
    try:
        receipt = validate(document)
        if type(receipt) is not dict or receipt.get("digest") != digest:
            raise ValueError("unbound validation receipt")
        if receipt == {"ok": False, "code": "invalid_map", "digest": digest} and type(receipt.get("ok")) is bool:
            return {"ok": False, "code": "invalid_map"}
        if receipt != {"ok": True, "code": "validated", "digest": digest} or type(receipt.get("ok")) is not bool:
            raise ValueError("unexpected validation receipt")
        return {"ok": True, "code": "validated", "map_id": digest,
                "document": document.decode("utf-8"), "width": width, "height": height}
    except Exception:
        return {"ok": False, "code": "unavailable"}


class NativeMapValidator:
    """Trusted executable configuration, private files, bounded one-shot worker."""
    def __init__(self, command, timeout=15):
        if not command or not 0 < timeout <= 60:
            raise ValueError("validator configuration")
        self.command = tuple(command)
        self.timeout = timeout

    def __call__(self, document):
        if type(document) is not bytes or not 2 <= len(document) <= MAX_BYTES:
            raise ValueError("validator input size")
        with tempfile.TemporaryDirectory(prefix="tarvoka-map-") as directory:
            source, target = Path(directory)/"map.json", Path(directory)/"receipt.json"
            with source.open("xb") as stream:
                source.chmod(0o600)
                stream.write(document)
            subprocess.run([*self.command, str(source), str(target)], check=True,
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=self.timeout)
            if target.is_symlink() or not target.is_file():
                raise ValueError("validator output")
            with target.open("rb") as stream:
                raw = stream.read(MAX_REPLY+1)
            if len(raw) > MAX_REPLY:
                raise ValueError("validator response size")
            return json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object,
                              parse_constant=reject_constant)
