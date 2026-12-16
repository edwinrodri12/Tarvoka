extends RefCounted
# Shared validation for bounded JSON documents, independent of transport.
static func whole(v: Variant, lo: int, hi: int) -> bool:
    if not (v is int or v is float):
        return false
    return v >= lo and v <= hi and v == floor(v)

static func token(v: Variant) -> bool:
    return v is String and not v.is_empty() and v.length() <= 64

static func exact_keys(d: Dictionary, required: Array) -> bool:
    if d.size() != required.size():
        return false
    for k in required:
        if not d.has(k):
            return false
    return true
