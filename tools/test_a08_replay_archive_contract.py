"""Exercise the actual staged public replay shell against tampered fixtures."""
from pathlib import Path
import hashlib,os,subprocess,tempfile,textwrap
w=Path('.github/workflows/tarvoka-3d-pages.yml').read_text()
start='          (\n            cd /tmp/a08-tested\n'
end='          node /tmp/a08-tested/check-a08.cjs'
assert w.count(start)==w.count(end)==1
shell=textwrap.dedent(w[w.index(start):w.index(end)])
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp)
    (d/'ventral').mkdir()
    files=['check-a08.cjs','studio-version.json','check-ventral.cjs','ventral/receipt.json']
    for name in files:(d/name).write_text(name+' exact fixture')
    sums=d/'SHA256SUMS'
    sums.write_text(''.join(hashlib.sha256((d/name).read_bytes()).hexdigest()+'  '+name+'\n' for name in files))
    env=dict(os.environ,EXPECTED_A08_REPLAY=hashlib.sha256(sums.read_bytes()).hexdigest(),EXPECTED_A08_VENTRAL_REVIEW='ventral-v1')
    def run():
        return subprocess.run(['bash','-euo','pipefail','-c',shell.replace('/tmp/a08-tested',tmp)],env=env,capture_output=True,text=True)
    assert run().returncode==0
    for name in files:
        f=d/name
        old=f.read_bytes()
        f.write_bytes(old+b'x')
        assert run().returncode!=0,name
        f.write_bytes(old)
    old=sums.read_bytes()
    sums.write_bytes(old+b'\n')
    assert run().returncode!=0
    sums.write_bytes(old.splitlines(keepends=True)[0]+old.splitlines(keepends=True)[1])
    env['EXPECTED_A08_REPLAY']=hashlib.sha256(sums.read_bytes()).hexdigest()
    assert run().returncode!=0,'accepted missing seventh evidence'
    env['EXPECTED_A08_VENTRAL_REVIEW']=''
    assert run().returncode==0,'legacy replay should still work'
print('PASS A08 STAGED REPLAY CONTRACT: tamper rejection and exact legacy fallback')
