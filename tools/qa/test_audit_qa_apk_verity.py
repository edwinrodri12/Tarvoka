import datetime
import hashlib
import struct
import unittest
from cryptography import x509
from cryptography.hazmat.primitives import hashes,serialization
from cryptography.hazmat.primitives.asymmetric import padding,rsa
from cryptography.x509.oid import NameOID
from audit_qa_apk_signatures import V2,V3,RSA256,content_digest
from audit_qa_apk_verity import VERITY_RSA256,verity_digest,records,signer


def lp(raw):
    return struct.pack('<I',len(raw))+raw


def algorithm(k,raw):
    return lp(struct.pack('<I',k)+lp(raw))


class VerityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        name=x509.Name([x509.NameAttribute(NameOID.COMMON_NAME,'Synthetic QA fixture')])
        now=datetime.datetime.now(datetime.timezone.utc)
        cls.cert=(x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(cls.key.public_key())
                  .serial_number(1).not_valid_before(now-datetime.timedelta(days=1))
                  .not_valid_after(now+datetime.timedelta(days=1)).sign(cls.key,hashes.SHA256()))
        cls.der=cls.cert.public_bytes(serialization.Encoding.DER)
        cls.pub=cls.key.public_key().public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo)

    def test_one_page_and_multilevel(self):
        salt=bytes(8); leaf=hashlib.sha256(salt+b'a'+bytes(4095)).digest()
        expected=hashlib.sha256(salt+leaf+bytes(4096-32)).digest()+struct.pack('<Q',1)
        self.assertEqual(verity_digest((b'a',)),expected)
        self.assertEqual(verity_digest((b'\x02'*(4096*128+1),)).hex(),
                         'fae7278c56707642a52789454ef9eca765c77308b8bb86a013922c0465eec3510100080000000000')
        self.assertEqual(verity_digest((b'a'*3000,b'b'*3000)),verity_digest((b'a'*3000+b'b'*3000,)))
        with self.assertRaises(ValueError):verity_digest((b'',))

    def test_algorithm_inventory(self):
        a=algorithm(RSA256,b'a'); b=algorithm(VERITY_RSA256,b'b')
        self.assertEqual(records(a+b),{RSA256:b'a',VERITY_RSA256:b'b'})
        for raw in (a,b,a+a+b,a+b+algorithm(0x9999,b'c'),a+b[:-1]):
            with self.assertRaises(ValueError):records(raw)

    def fixture(self,scheme,claimed,mutate=False):
        attrs=bytes.fromhex('080000000df0efbe03000000') if scheme==V2 else b''
        sdk=struct.pack('<II',24,2147483647) if scheme==V3 else b''
        signed=lp(b''.join(algorithm(k,v) for k,v in claimed.items()))+lp(lp(self.der))+sdk+lp(attrs)
        sig=self.key.sign(signed,padding.PKCS1v15(),hashes.SHA256())
        bad=bytes([sig[0]^1])+sig[1:] if mutate else sig
        sigs=algorithm(RSA256,sig)+algorithm(VERITY_RSA256,bad)
        return lp(lp(lp(signed)+sdk+lp(sigs)+lp(self.pub)))

    def test_both_schemes_and_verifiable_wrong_verity(self):
        parts=(b'a'*4096,b'xyz')
        expected={RSA256:content_digest(parts),VERITY_RSA256:verity_digest(parts)}
        for scheme in (V2,V3):
            with self.subTest(scheme=scheme):
                row=signer(self.fixture(scheme,expected),scheme,expected)
                self.assertEqual(row['algorithms'],['0x103','0x421'])
                wrong=dict(expected);wrong[VERITY_RSA256]=bytes(40)
                with self.assertRaisesRegex(ValueError,'0x421'):
                    signer(self.fixture(scheme,wrong),scheme,expected)
                with self.assertRaisesRegex(ValueError,'Invalid RSA signature'):
                    signer(self.fixture(scheme,expected,mutate=True),scheme,expected)


if __name__=='__main__':unittest.main()
