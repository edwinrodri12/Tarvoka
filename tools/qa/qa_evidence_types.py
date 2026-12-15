"""Portable JSON and raster checks for QA, not gameplay validation.

Godot SaveCodec accepts integral JSON numbers represented as floats, but
never treats a boolean as an integer. Preserve that distinction throughout
nested evidence and reject non-finite numbers, including overflow exponents.
"""
import json
import math

from PIL import Image

MAX_SAVE_BYTES = 262144
APP_CROP = (0, 0, 2280, 1014)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def parse(raw):
    def pairs(items):
        out = {}
        for key, value in items:
            require(key not in out, 'Duplicate JSON key: ' + key)
            out[key] = value
        return out
    def invalid(value):
        raise ValueError('Non-finite JSON: ' + value)
    def finite(value):
        number = float(value)
        require(math.isfinite(number), 'Non-finite JSON number: ' + value)
        return number
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=invalid, parse_float=finite)


def same(left, right):
    """Structural equality, with JSON number equivalence but no bool coercion."""
    a, b = type(left), type(right)
    if a in (int, float) and b in (int, float):
        return (a is int or math.isfinite(left)) and (b is int or math.isfinite(right)) and left == right
    if a is not b:
        return False
    if a is dict:
        return left.keys() == right.keys() and all(same(left[k], right[k]) for k in left)
    if a is list:
        return len(left) == len(right) and all(same(x, y) for x, y in zip(left, right))
    return a in (str, bool, type(None)) and left == right


def save_matches(raw, expected):
    require(isinstance(raw, bytes) and 0 < len(raw) <= MAX_SAVE_BYTES, 'Invalid save byte count')
    actual = parse(raw)
    require(isinstance(actual, dict) and isinstance(expected, dict), 'Save is not an object')
    return same(actual, expected)


def capture(path):
    """Require decoded, nonuniform RGB inside the app; ignore system bars.

    This is only a blank-frame sanity check, not a visual quality verdict.
    """
    with Image.open(path) as im:
        require(im.format == 'PNG' and im.size == (2280, 1080), 'Wrong physical capture dimensions')
        im.load()
        app = im.convert('RGB').crop(APP_CROP)
        require(any(lo != hi for lo, hi in app.getextrema()), 'Uniform app capture')
