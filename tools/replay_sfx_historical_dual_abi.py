#!/usr/bin/env python3
"""Replay only the archived historical Android QA run, never release approval.
Requires the pinned audit modules, the canonical reference and cryptography.
The narrow APK signature parser accepts this run's RSA/SHA256 v2/v3 profile.
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import zipfile

import audit_native_audio_pcm as pcm
import audit_godot43_abi_parity as parity
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.exceptions import InvalidSignature

SOURCE='425e8337cdc00131db9be348b19c553465be4c91'
RUN=49426463750
CERT='a1a72e57dc2d56c547aa3d6a990c258a5b766562401bc21e7ef18df8f498c3bb'
ARCHIVES={
    'x86_64':(16841955990,40240842,'6a6c7221f748450b4aa2c28d7fd54b58fded5e6fbc398bb4fa300155911847b7'),
    'arm64-v8a':(16841316997,37836393,'04cc3fe2075b6b120325a66fa8201df60c944ad3b2ce7cbf2eb001f54b9dd446'),
    'evidence':(16841716642,272072,'d7065eda584a133b5db740086b15f049e4b780dbfb1e1f0498efd86e8a4ac144'),
}
APKS={'x86_64':'124c8a9776432117055df5900d8225b03793774fa53ded257c3f762d5d1aaa43',
      'arm64-v8a':'ab55debee792b460a6f43f9822d50d6f9d171265123085da84471c9b7aff762a'}
BLOBS={'audit_native_audio_pcm.py':'e453785b5b46c3a134680654c2fd35818f83b7dd',
       'audit_godot43_abi_parity.py':'399112554091d4390ab0c22ceda84d0c28aededf',
       'sfx_pcm_v32_reference.json':'ee785cadf9e72ea204b8c30bd4e3ecca44ab0296'}


def need(ok,msg):
    if not ok: raise ValueError(msg)


def sha(b): return hashlib.sha256(b).hexdigest()


def git_blob(p):
    b=p.read_bytes()
    return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()


def lp(b):
    need(len(b)>=4,'truncated length prefix')
    n=struct.unpack_from('<I',b)[0]
    need(n<=len(b)-4,'invalid length prefix')
    return b[4:4+n],b[4+n:]


def single(b):
    value,rest=lp(b)
    need(not rest,'expected one length-prefixed item')
    return value


def signed_apk(raw):
    # This historical pair has a single-disk, comment-free classic EOCD.
    e=len(raw)-22
    need(e>=0 and raw[e:e+4]==b'PK\x05\x06','unexpected EOCD')
    disk,cd_disk,n1,n2,cd_len,cd,comment=struct.unpack_from('<4H2IH',raw,e+4)
    need(disk==cd_disk==comment==0 and n1==n2>0 and cd+cd_len==e and cd>=32,'invalid central directory')
    need(raw[cd-16:cd]==b'APK Sig Block 42','missing APK signing block')
    size=struct.unpack_from('<Q',raw,cd-24)[0]
    start=cd-size-8
    need(32<=size<=65536 and start>=0 and struct.unpack_from('<Q',raw,start)[0]==size,'invalid signing block size')
    pairs={}; pos=start+8
    while pos<cd-24:
        need(pos+12<=cd-24,'truncated signing pair')
        n,k=struct.unpack_from('<QI',raw,pos)
        need(n>=4 and pos+8+n<=cd-24 and k not in pairs,'invalid or duplicate signing pair')
        pairs[k]=raw[pos+12:pos+8+n];pos+=8+n
    need(pos==cd-24 and set(pairs)=={0x7109871a,0xf05368c0,0x42726577},'unexpected signing profile')
    need(not any(pairs[0x42726577]),'nonzero signing padding')
    eocd=bytearray(raw[e:]);struct.pack_into('<I',eocd,16,start)
    chunks=[]
    for section in (memoryview(raw)[:start],memoryview(raw)[cd:e],eocd):
        for i in range(0,len(section),1048576):
            block=section[i:i+1048576]
            h=hashlib.sha256(b'\xa5'+struct.pack('<I',len(block)));h.update(block);chunks.append(h.digest())
    digest=hashlib.sha256(b'\x5a'+struct.pack('<I',len(chunks))+b''.join(chunks)).digest()
    schemes={}
    for version,key in ((2,0x7109871a),(3,0xf05368c0)):
        signer=single(single(pairs[key]));signed,rest=lp(signer)
        sdk=b''
        if version==3:
            sdk,rest=rest[:8],rest[8:]
            need(sdk==struct.pack('<II',24,2147483647),'unexpected SDK interval')
        signatures,rest=lp(rest);public=single(rest)
        digests,remain=lp(signed);certs,remain=lp(remain)
        if version==3:
            need(remain[:8]==sdk,'signed SDK interval mismatch');remain=remain[8:]
        attrs,tail=lp(remain)
        need((version==2 and attrs==struct.pack('<III',8,0xbeeff00d,3) and tail==b'\0'*4) or
             (version==3 and not attrs and not tail),'unexpected signed attributes')
        cert_bytes=single(certs);cert=x509.load_der_x509_certificate(cert_bytes)
        need(sha(cert_bytes)==CERT,'wrong QA signer certificate')
        pub=cert.public_key()
        need(isinstance(pub,rsa.RSAPublicKey) and pub.key_size==2048 and public==pub.public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo),'wrong signer public key')
        sig=single(signatures);dg=single(digests)
        need(sig[:4]==dg[:4]==struct.pack('<I',0x0103),'unexpected signature algorithm')
        need(single(dg[4:])==digest,'signed APK content digest mismatch')
        try: pub.verify(single(sig[4:]),signed,padding.PKCS1v15(),hashes.SHA256())
        except InvalidSignature as error: raise ValueError('invalid APK signer signature') from error
        schemes['v'+str(version)]={'content_digest_sha256':digest.hex(),'algorithm':'RSA_PKCS1_SHA256','verified':True}
    return {'certificate_sha256':CERT,'qa_key_only':True,'schemes':schemes}


def extract_exact(path,key,dest):
    artifact,size,digest=ARCHIVES[key]
    b=path.read_bytes()
    need(len(b)==size and sha(b)==digest,'wrong original archive '+key)
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and all('/' not in n and '\\' not in n and n not in ('.','..') for n in names) and z.testzip() is None,'invalid archived entries '+key)
        need(len(names)==(31 if key=='evidence' else 5),'wrong archive inventory '+key)
        dest.mkdir()
        z.extractall(dest)
    need((dest/'source-commit.txt').read_text().strip()==SOURCE,'wrong archived source')
    return {'id':artifact,'zip_bytes':size,'zip_sha256':digest,'entries':len(names)}


def replay(x86,arm,evidence,reference,self_test=False):
    for module in (pcm,parity):
        p=Path(module.__file__);need(git_blob(p)==BLOBS[p.name],'audit source differs '+p.name)
    need(git_blob(reference)==BLOBS['sfx_pcm_v32_reference.json'],'canonical reference differs')
    with tempfile.TemporaryDirectory() as folder:
        root=Path(folder);ev=root/'evidence'
        archives={k:extract_exact(p,k,root/k) for k,p in zip(ARCHIVES,(x86,arm,evidence))}
        manifest=(ev/'source.sha256').read_bytes();report_hashes={};packages={};paths=[];negative=0
        for abi in parity.ABIS:
            d=root/abi;p=d/f'TARVOKA-combined-audio-{abi}.apk';paths.append(p)
            need((d/'source.sha256').read_bytes()==manifest,'source manifests differ')
            b=p.read_bytes();need(sha(b)==APKS[abi] and (d/'apk.sha256').read_text().split()[0]==APKS[abi],'APK digest differs')
            sig=signed_apk(b)
            result=pcm.audit(p,json.loads(reference.read_text()),json.loads((ev/f'{abi}-music-pack.json').read_text()))
            name=f'{abi}-direct-pcm.json';encoded=(json.dumps(result,indent=2,sort_keys=True)+'\n').encode()
            need(encoded==(ev/name).read_bytes(),'direct PCM replay differs '+abi);report_hashes[name]=sha(encoded)
            packages[abi]={'apk_sha256':APKS[abi],'signatures':sig,'sfx_count':result['sfx_count'],'loops':result['sfx_loops'],'sfx_pcm_bytes':result['sfx_pcm_bytes'],'sfx_identity_sha256':result['sfx_identity_sha256'],'original_audio_count':result['music_count'],'original_audio_frames':result['music_pcm_frames']}
            if self_test:
                for offset in (128,len(b)-6):
                    changed=bytearray(b);changed[offset]^=1
                    try: signed_apk(bytes(changed))
                    except ValueError: negative+=1
                    else: raise ValueError('modified APK accepted')
        out=root/'cross-abi.json';result=parity.audit(paths,SOURCE,out)
        for name in ('cross-abi.json','cross-abi-inventory.json'):
            data=(root/name).read_bytes();need(data==(ev/name).read_bytes(),'ABI replay differs '+name);report_hashes[name]=sha(data)
        return {'status':'PASS_HISTORICAL_DUAL_ABI_ARCHIVE_REPLAY_ONLY','source_commit':SOURCE,'run_id':RUN,'archives':archives,'auditor_git_blobs':BLOBS,'source_manifest_sha256':sha(manifest),'packages':packages,'byte_identical_recomputed_reports':report_hashes,'abi_assets':result['assets'],'identical_assets':result['identical_count'],'unused_padding_only_assets':result['unused_padding_only_count'],'equivalent_assets':result['equivalent_count'],'signature_negative_cases':negative,'physical_audio_tested':False,'android_device_tested':False,'public_deploy':False,'release_approved':False,'current_candidate_certified':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('x86','arm','evidence','reference','output'):p.add_argument(name,type=Path)
    p.add_argument('--self-test',action='store_true');a=p.parse_args()
    report=replay(a.x86,a.arm,a.evidence,a.reference,a.self_test)
    a.output.write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
    print('PASS historical dual ABI replay, direct PCM, v2/v3 signatures; not release approval')
