"""Fetch exact public Studio evidence for the offline M07 replay auditor."""
import argparse
import json
from pathlib import Path
import re
import tempfile
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, urlopen
from uuid import uuid4

from review_m07_v16_package import MAX_PACK, SOURCES, need, sha, unique_json, verify_candidate
from review_m07_v16_release_link import PROFILE, archive

BASE_URL = 'https://edwinrodri12.github.io/Tarvoka/'


def fetch_file(name, limit, commit, opener):
    url = BASE_URL + name + '?' + urlencode({'rev': commit, 'qa': uuid4().hex})
    with opener(Request(url, headers={'Cache-Control': 'no-cache', 'Accept-Encoding': 'identity',
                                      'User-Agent': 'TARVOKA-M07-Public-QA'}), timeout=60) as response:
        final = urlsplit(response.geturl())
        need((final.scheme, final.netloc, final.path) == ('https', 'edwinrodri12.github.io', '/Tarvoka/' + name),
             'unexpected public response URL')
        need(response.status == 200, 'public response not complete')
        raw = response.read(limit + 1)
        need(0 < len(raw) <= limit, 'public response size: ' + name)
        return raw


def retrieve(pre, commit, output, opener=urlopen):
    need(re.fullmatch('[a-f0-9]{40}', commit), 'invalid source commit')
    output = Path(output)
    need(not output.exists() and output.parent.is_dir(), 'output must be a new directory')
    with archive(*pre) as z:
        expected = unique_json(z.read('studio-version.json'))
        sources = {p: sha(z.read(p)) for p in SOURCES}
    need(expected.get('source_commit') == commit and expected.get('m07_inspection_profile') == PROFILE,
         'predeployment identity mismatch')
    identity = dict(m07_inspection_revision='V1.6', m07_inspection_status='EN REVISION',
                    m07_inspection_profile=PROFILE, m07_inspection_sources_sha256=sources)
    raw = fetch_file('studio-version.json', 65536, commit, opener)
    served = unique_json(raw)
    need(served == expected, 'stale or different public manifest')
    pack = fetch_file('index.pck', MAX_PACK, commit, opener)
    receipt = verify_candidate(pack, served, identity, commit)
    page = fetch_file('index.html', 8 * 1024 * 1024, commit, opener)
    need(b'href="?unidad=m07"' in page and b'M07 Desembarco V1.6' in page and commit[:12].encode() in page,
         'public navigation or revision mismatch')
    repeated = fetch_file('studio-version.json', 65536, commit, opener)
    need(unique_json(repeated) == served, 'deployment changed during fetch')
    result = dict(source_commit=commit, bundle_sha256=receipt['bundle_sha256'],
                  manifest_sha256=sha(raw), html_sha256=sha(page), compiled_resources=len(receipt['compiled']),
                  url=BASE_URL, scope='served package and menu identity; browser replay still required')
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        stage = Path(tmp) / 'evidence'
        stage.mkdir()
        for name, data in [('studio-version.json', raw), ('index.pck', pack), ('index.html', page),
                           ('receipt.json', (json.dumps(result, indent=2)+'\n').encode())]:
            (stage / name).write_bytes(data)
        need(not output.exists(), 'output appeared during fetch')
        stage.rename(output)
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--pre', nargs=2, required=True, metavar=('ZIP','SHA256'))
    p.add_argument('--commit', required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    print(json.dumps(retrieve(a.pre, a.commit, a.out), indent=2))


if __name__ == '__main__':
    main()
