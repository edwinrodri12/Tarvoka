#!/usr/bin/env python3
"""Static loader invariants for the pinned experimental ARM64 library pair.
Not Android linker execution, minimum SDK certification or a security audit.
"""
import argparse
import collections
import hashlib
import json
import struct
from pathlib import Path

PAGE = 16384
PINS = {
    'libgodot_android.so': '87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8',
    'libc++_shared.so': '77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754',
}
RELA_TYPES = {257, 1025, 1027}  # ABS64, GLOB_DAT, RELATIVE


def need(ok, message):
    if not ok:
        raise ValueError(message)


def aligned_up(value, alignment):
    return (value + alignment - 1) // alignment * alignment


def inspect(raw):
    need(len(raw) >= 64 and raw[:7] == b'\x7fELF\x02\x01\x01', 'Expected little-endian ELF64')
    kind, machine, version, _, phoff, _, _, ehsize, phsize, count, *_ = struct.unpack_from('<HHIQQQIHHHHHH', raw, 16)
    need((kind, machine, version, ehsize, phsize) == (3, 183, 1, 64, 56) and 0 < count < 256 and 64 <= phoff <= len(raw)-count*56, 'Invalid ARM64 ELF header')
    headers = [struct.unpack_from('<IIQQQQQQ', raw, phoff+i*56) for i in range(count)]
    loads = sorted((p for p in headers if p[0] == 1), key=lambda p:p[3])
    need(bool(loads) and loads[0][2:4] == (0, 0), 'Missing header load')
    previous = 0
    for _, flags, offset, addr, _, filesz, memsz, align in loads:
        need(flags in (4, 5, 6) and 0 < memsz and filesz <= memsz and offset+filesz <= len(raw) and addr+memsz < 2**64, 'Unsafe load permissions or bounds')
        need(align >= PAGE and align & (align-1) == 0 and offset % align == addr % align, 'Load alignment mismatch')
        need(addr//PAGE*PAGE >= previous, 'Load pages overlap')
        previous = aligned_up(addr+memsz, PAGE)
    def file_offset(addr, length):
        matches = [p[2]+addr-p[3] for p in loads if p[3] <= addr and addr+length <= p[3]+p[5]]
        need(len(matches) == 1 and length > 0, 'Dynamic table outside file-backed load')
        return matches[0]
    def writable(addr, length):
        return any(p[1] == 6 and p[3] <= addr and addr+length <= p[3]+p[6] for p in loads)
    stacks = [p for p in headers if p[0] == 0x6474e551]
    need(len(stacks) == 1 and stacks[0][1] == 6, 'Executable or missing GNU_STACK')
    # Rounded RELRO pages may extend past p_memsz, but must never cover
    # another load; the preceding page-overlap test and exact load match
    # enforce this conservative layout without requiring a rounded p_memsz.
    relro = [p for p in headers if p[0] == 0x6474e552]
    need(len(relro) == 1 and writable(relro[0][3], relro[0][6]) and any(p[1] == 6 and p[3] == relro[0][3] and p[6] == relro[0][6] for p in loads), 'Invalid GNU_RELRO mapping')
    notes = []
    for p in headers:
        if p[0] != 4:
            continue
        start, size = p[2], p[5]
        need(start+size <= len(raw) and file_offset(p[3],size) == start, 'Invalid note bounds')
        at, end = start, start+size
        while at < end:
            need(at+12 <= end, 'Truncated note header')
            namesz, descsz, typ = struct.unpack_from('<III', raw, at)
            at += 12
            need(at+aligned_up(namesz,4) <= end, 'Truncated note name')
            name = raw[at:at+namesz]
            at += aligned_up(namesz, 4)
            need(at+aligned_up(descsz,4) <= end, 'Truncated note payload')
            desc = raw[at:at+descsz]
            at += aligned_up(descsz,4)
            if name == b'Android\0' and typ == 1:
                need(len(desc) == 132, 'Unexpected Android identification note')
                notes.append(dict(api=struct.unpack_from('<I',desc)[0], ndk=desc[4:68].split(b'\0')[0].decode('ascii'), build=desc[68:132].split(b'\0')[0].decode('ascii')))
    need(len(notes) == 1 and notes[0]['api'] == 21, 'Unexpected Android API identification')
    dyn = [p for p in headers if p[0] == 2]
    need(len(dyn) == 1 and dyn[0][5] % 16 == 0 and file_offset(dyn[0][3],dyn[0][5]) == dyn[0][2], 'Invalid PT_DYNAMIC')
    tags = {}
    terminated = False
    for off in range(dyn[0][2],dyn[0][2]+dyn[0][5],16):
        tag, value = struct.unpack_from('<QQ',raw,off)
        if tag == 0:
            terminated = True
            break
        if tag == 1:  # multiple DT_NEEDED allowed
            continue
        need(tag not in tags, 'Duplicate dynamic tag')
        tags[tag] = value
    need(terminated and not ({15,22,29,35,36,37,0x6000000f,0x60000010,0x60000011,0x60000012,0x6fffe000,0x6fffe001,0x6fffe003} & tags.keys()), 'Unsupported relocation format, textrel or search path')
    need(tags.get(30) == 8 and tags.get(0x6ffffffb) == 1, 'Expected immediate binding')
    need(tags.get(9) == tags.get(11) == 24 and tags.get(20) == 7, 'Unexpected RELA/SYM entry format')
    need(4 in tags and 6 in tags and 5 in tags and 10 in tags, 'Missing dynamic symbol tables')
    buckets, symbols = struct.unpack_from('<II',raw,file_offset(tags[4],8))
    need(0 < buckets and 0 < symbols <= 100000, 'Invalid dynamic symbol count')
    file_offset(tags[4],8+4*(buckets+symbols))
    file_offset(tags[6],24*symbols)
    file_offset(tags[5],tags[10])
    relative = tags.get(0x6ffffff9)
    need(type(relative) is int and relative > 0, 'Missing relative relocation prefix')
    targets = set()
    tables = []
    result = {}
    for name, a, s, allowed in [('rela',7,8,RELA_TYPES),('plt',23,2,{1026})]:
        need(a in tags and s in tags and tags[s] % 24 == 0 and tags[s]//24 <= 1000000, 'Invalid relocation table size')
        start = file_offset(tags[a],tags[s])
        stop = start+tags[s]
        need(all(stop <= x or start >= y for x,y in tables), 'Overlapping relocation tables')
        tables.append((start,stop))
        counts = collections.Counter()
        for off in range(start,start+tags[s],24):
            addr, info, _ = struct.unpack_from('<QQq',raw,off)
            typ, symbol = info & 0xffffffff, info >> 32
            need(typ in allowed and symbol < symbols and (symbol == 0 if typ == 1027 else symbol > 0), 'Unsupported relocation type or symbol index')
            if name == 'rela':
                need((typ == 1027) == ((off-start)//24 < relative), 'Invalid relative relocation prefix')
            need(addr % 8 == 0 and writable(addr,8) and addr not in targets, 'Invalid or duplicate relocation target')
            targets.add(addr)
            counts[typ] += 1
        result[name] = dict(count=sum(counts.values()), types=dict(sorted(counts.items())))
    need(tags.get(0x6ffffff9) == result['rela']['types'].get(1027), 'Relative relocation count mismatch')
    return dict(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw), android_note=notes[0], load_segments=len(loads), dynamic_symbols=symbols, relocations=result, total_relocations=len(targets), page_size=PAGE)


def audit(directory):
    directory = Path(directory)
    need({p.name for p in directory.iterdir()} == set(PINS), 'Unexpected library inventory')
    rows = {}
    for name, pin in PINS.items():
        raw = (directory/name).read_bytes()
        need(hashlib.sha256(raw).hexdigest() == pin, 'Native pin mismatch: '+name)
        rows[name] = inspect(raw)
    return dict(schema=1,status='PASS',libraries=rows,scope='Pinned static ELF loader invariants; no actual Android loading or runtime certification')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('directory',type=Path)
    args=p.parse_args()
    try:
        print(json.dumps(audit(args.directory),indent=2))
    except (OSError,ValueError,struct.error) as exc:
        p.exit(1,'Native loader audit failed: '+str(exc)+'\n')


if __name__=='__main__':
    main()
