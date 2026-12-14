#!/usr/bin/env python3
"""Narrow fail-closed audit of actual compiled Android QA manifest, no SDK.

Only standard Android binary XML and this isolated package contract are
supported. This is not an Android installer or general manifest validator.
"""
import argparse
import hashlib
import json
import struct
import zipfile
from pathlib import Path

ANDROID = 'http://schemas.android.com/apk/res/android'
NONE = 0xffffffff
PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
PLUGIN = 'org.godotengine.plugin.v2.TarvokaSafeInsets'
CLASS = 'com.godot.game.TarvokaSafeInsets'


def need(ok, reason):
    if not ok:
        raise ValueError(reason)


def parse(data):
    def read(fmt, pos):
        need(0 <= pos <= len(data)-struct.calcsize(fmt), 'Truncated binary XML')
        return struct.unpack_from(fmt, data, pos)

    def chunk(pos):
        kind, header, size = read('<HHI', pos)
        need(8 <= header <= size and pos+size <= len(data), 'Invalid XML chunk')
        return kind, header, size

    need(chunk(0) == (3, 8, len(data)), 'Expected Android binary XML root')
    strings = None
    stack, nodes = [], []
    pos = 8
    while pos < len(data):
        kind, header, size = chunk(pos)
        end = pos+size
        if kind == 1:
            need(strings is None and header >= 28, 'Invalid string pool')
            count, styles, flags, start, style_start = read('<5I', pos+8)
            need(count <= 100000 and header+4*(count+styles) <= start <= size, 'Invalid string offsets')
            limit = pos+(style_start or size)
            need(pos+start <= limit <= end, 'Invalid string pool bounds')
            strings = []
            for i in range(count):
                at = pos+start+read('<I', pos+header+4*i)[0]
                need(at < limit, 'String offset outside pool')
                if flags & 0x100:
                    def length8(q):
                        need(q < limit, 'Truncated UTF8 length')
                        n = data[q]; q += 1
                        if n & 128:
                            need(q < limit, 'Truncated UTF8 length')
                            n = ((n & 127)<<8)|data[q]; q += 1
                        return n, q
                    _, at = length8(at)
                    n, at = length8(at)
                    need(at+n < limit and data[at+n] == 0, 'Invalid UTF8 string')
                    strings.append(data[at:at+n].decode('utf-8'))
                else:
                    n = read('<H', at)[0]; at += 2
                    if n & 0x8000:
                        n = ((n & 0x7fff)<<16)|read('<H', at)[0]; at += 2
                    need(at+2*n+2 <= limit and data[at+2*n:at+2*n+2] == b'\0\0', 'Invalid UTF16 string')
                    strings.append(data[at:at+2*n].decode('utf-16le'))
        elif kind in (0x102, 0x103):
            need(strings is not None and header == 16 and size >= (36 if kind == 0x102 else 24), 'Invalid element header')
            def string(i):
                if i == NONE:
                    return None
                need(i < len(strings), 'String index outside pool')
                return strings[i]
            ns, name = read('<II', pos+16)
            tag = (string(ns), string(name))
            need(tag[1] is not None, 'Missing element name')
            if kind == 0x102:
                offset, width, count = read('<HHH', pos+24)
                at = pos+16+offset
                need(offset >= 20 and width == 20 and at+width*count <= end, 'Invalid attribute layout')
                attrs = {}
                for i in range(count):
                    ns, name, raw, value_size, reserved, value_type, value = read('<IIIHBBI', at+i*width)
                    key = (string(ns), string(name))
                    need(key[1] is not None, 'Missing attribute name')
                    need(value_size == 8 and reserved == 0 and key not in attrs, 'Invalid or duplicate attribute')
                    if value_type == 3:
                        parsed = string(value)
                        need(raw == NONE or string(raw) == parsed, 'String attribute disagrees with raw value')
                    elif value_type == 0x12:
                        parsed = bool(value)
                    elif value_type in (0x10, 0x11):
                        parsed = value
                    else:
                        parsed = ('typed', value_type, value)
                    attrs[key] = parsed
                nodes.append((tuple(stack), tag, attrs))
                stack.append(tag)
            else:
                need(stack and stack.pop() == tag, 'Mismatched element end')
        elif kind not in (0x180, 0x100, 0x101):
            raise ValueError('Unsupported XML chunk: '+hex(kind))
        pos = end
    need(pos == len(data) and strings is not None and not stack and nodes, 'Incomplete binary XML')
    return nodes


def audit(data):
    nodes = parse(data)
    root = (None, 'manifest')
    app = (None, 'application')
    def unique(path, tag):
        found = [attrs for parent, name, attrs in nodes if parent == path and name == (None, tag)]
        need(len(found) == 1, 'Missing or duplicate '+tag)
        return found[0]
    need(sum(not parent for parent, _, _ in nodes) == 1, 'Expected one root element')
    manifest = unique((), 'manifest')
    sdk = unique((root,), 'uses-sdk')
    application = unique((root,), 'application')
    need(manifest.get((None, 'package')) == PACKAGE, 'Wrong QA package')
    need(sdk.get((ANDROID, 'targetSdkVersion')) == 36, 'Wrong target SDK')
    need(application.get((ANDROID, 'debuggable')) is True, 'Not disposable debug package')
    need(not any(tag[1].startswith('uses-permission') for _, tag, _ in nodes), 'Unexpected permission')
    metadata = [attrs for path, tag, attrs in nodes if path == (root, app) and tag == (None, 'meta-data') and attrs.get((ANDROID, 'name')) == PLUGIN]
    need(len(metadata) == 1 and metadata[0].get((ANDROID, 'value')) == CLASS, 'Wrong plugin registration')
    activities = [attrs for path, tag, attrs in nodes if path == (root, app) and tag == (None, 'activity') and attrs.get((ANDROID, 'name')) == 'com.godot.game.GodotApp']
    need(len(activities) == 1 and activities[0].get((ANDROID, 'exported')) is True, 'Wrong game activity')
    return {'status':'PASS', 'manifest_sha256':hashlib.sha256(data).hexdigest(), 'package':PACKAGE,
            'target_sdk':36, 'debuggable':True, 'permissions':0, 'plugin':PLUGIN, 'class':CLASS,
            'production_approved':False, 'runtime_certified':False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk', type=Path)
    args = p.parse_args()
    with zipfile.ZipFile(args.apk) as z:
        need(z.namelist().count('AndroidManifest.xml') == 1, 'Missing or duplicate binary manifest')
        report = audit(z.read('AndroidManifest.xml'))
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
