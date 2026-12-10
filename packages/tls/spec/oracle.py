"""The reference for packages/tls/spec/*.feature: Python's hashlib and cryptography.

    py -3 -I oracle.py rsasign pkcs1|pss HASH BITS MSG  -> n e signature (hex), a fresh key
    py -3 -I oracle.py ecsign p256|p384 MSG            -> x y r s (hex), a fresh key
    py -3 -I oracle.py ecpub p256|p384 D               -> x y (hex) of the private key D
    py -3 -I oracle.py p256verify QX QY MSG R S        -> true or false: ECDSA P-256 with SHA-256
    py -3 -I oracle.py sslclient PORT CAFILE           -> connects to 127.0.0.1:PORT with Python's
      ssl (TLS 1.3 only, the name localhost, trusting CAFILE), sends "hello from
      python" and prints the version, the cipher and the reply; or "error: WHY"
    py -3 -I oracle.py keyform IN OUT FORM             -> writes the PEM key IN to OUT as FORM:
      traditional (SEC1 or PKCS#1), encrypted (PKCS#8 under a password),
      p384 (a new P-384 key, IN unread) or rsa3072 (a new RSA key, IN unread)
    py -3 -I oracle.py psssign KEYFILE MSG SALT        -> the RSA-PSS signature (hex) of MSG with
      SHA-256 and the salt SALT, under the PEM key KEYFILE: RFC 8017 9.1.1's
      encoding written out here, raised to d with Python's pow
    py -3 -I oracle.py rsaparts KEYFILE                -> the PEM RSA key's d, p, q, dp, dq and
      qinv (hex, big-endian: d as long as n, p, dp and qinv as long as p, q
      and dq as long as q), then p's and q's lengths in bits
    py -3 -I oracle.py pssverify KEYFILE MSG SIG       -> true or false: cryptography's RSA-PSS
      check (SHA-256, MGF1, a 32-byte salt) under the PEM key KEYFILE's public key
    py -3 -I oracle.py p256dh D PEER                   -> the shared x (hex), private key D, peer share PEER
    py -3 -I oracle.py hash ALG DATA                   (sha256 or sha384) -> digest hex
    py -3 -I oracle.py hkdf ALG IKM SALT INFO LENGTH                -> output key hex
    py -3 -I oracle.py label ALG SECRET LABEL CONTEXT LENGTH        -> HKDF-Expand-Label hex
      (RFC 8446 section 7.1: HKDF-Expand of the HkdfLabel struct, built here;
      LABEL is text without "tls13 ", the rest hex)

A hex argument "-" stands for no bytes.
"""
import calendar
import hashlib
import sys

from cryptography import x509
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec, padding, rsa
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature, encode_dss_signature
from cryptography.hazmat.primitives.kdf.hkdf import HKDF, HKDFExpand


def h(x):
    return b"" if x == "-" else bytes.fromhex(x)


def alg(name):
    return {"sha256": hashes.SHA256(), "sha384": hashes.SHA384(), "sha512": hashes.SHA512()}[name]


def main(argv):
    op = argv[1]
    if op == "rsasign":
        # a fresh key; prints n, e and the signature (hex), for pkcs1 or pss
        key = rsa.generate_private_key(public_exponent=65537, key_size=int(argv[4]))
        if argv[2] == "pss":
            pad = padding.PSS(mgf=padding.MGF1(alg(argv[3])), salt_length=alg(argv[3]).digest_size)
        else:
            pad = padding.PKCS1v15()
        sig = key.sign(h(argv[5]), pad, alg(argv[3]))
        pn = key.public_key().public_numbers()
        print(format(pn.n, "x"), format(pn.e, "x"), sig.hex())
    elif op == "ecsign":
        # a fresh key on p256 (SHA-256) or p384 (SHA-384); prints x, y, r, s (hex)
        curve, hname = {"p256": (ec.SECP256R1(), "sha256"), "p384": (ec.SECP384R1(), "sha384")}[argv[2]]
        key = ec.generate_private_key(curve)
        r, s = decode_dss_signature(key.sign(h(argv[3]), ec.ECDSA(alg(hname))))
        pn = key.public_key().public_numbers()
        print(format(pn.x, "x"), format(pn.y, "x"), format(r, "x"), format(s, "x"))
    elif op == "ecpub":
        # the public key of the private key d (hex) on p256 or p384: x, y (hex)
        curve = {"p256": ec.SECP256R1(), "p384": ec.SECP384R1()}[argv[2]]
        pn = ec.derive_private_key(int(argv[3], 16), curve).public_key().public_numbers()
        print(format(pn.x, "x"), format(pn.y, "x"))
    elif op == "p256verify":
        # whether (r, s) signs MSG under the public key (QX, QY), all hex
        pub = ec.EllipticCurvePublicNumbers(int(argv[2], 16), int(argv[3], 16), ec.SECP256R1()).public_key()
        try:
            pub.verify(encode_dss_signature(int(argv[5], 16), int(argv[6], 16)), h(argv[4]), ec.ECDSA(hashes.SHA256()))
            print("true")
        except InvalidSignature:
            print("false")
    elif op == "sslclient":
        import socket
        import ssl
        ctx = ssl.create_default_context(cafile=argv[3])
        ctx.minimum_version = ssl.TLSVersion.TLSv1_3
        # Python 3.13 checks strictly by default, which wants an Authority Key
        # Identifier in each certificate; make_certs.py's test PKI has none
        # (a public authority's certificates do), so that one flag is cleared
        ctx.verify_flags &= ~getattr(ssl, "VERIFY_X509_STRICT", 0)
        try:
            with socket.create_connection(("127.0.0.1", int(argv[2])), timeout=120) as raw:
                with ctx.wrap_socket(raw, server_hostname="localhost") as s:
                    s.sendall(b"hello from python")
                    reply = b""
                    while True:
                        part = s.recv(4096)
                        if not part:
                            break
                        reply += part
                    print(s.version(), s.cipher()[0], reply.decode("ascii"))
        except (ssl.SSLError, OSError) as e:
            print("error:", e)
    elif op == "keyform":
        from cryptography.hazmat.primitives import serialization
        if argv[4] == "p384":
            key = ec.generate_private_key(ec.SECP384R1())
            fmt, enc = serialization.PrivateFormat.PKCS8, serialization.NoEncryption()
        elif argv[4] == "rsa3072":
            key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
            fmt, enc = serialization.PrivateFormat.PKCS8, serialization.NoEncryption()
        else:
            with open(argv[2], "rb") as f:
                key = serialization.load_pem_private_key(f.read(), None)
            if argv[4] == "traditional":
                fmt, enc = serialization.PrivateFormat.TraditionalOpenSSL, serialization.NoEncryption()
            else:
                fmt, enc = serialization.PrivateFormat.PKCS8, serialization.BestAvailableEncryption(b"test password")
        with open(argv[3], "wb") as f:
            f.write(key.private_bytes(serialization.Encoding.PEM, fmt, enc))
        print("ok")
    elif op == "psssign":
        from cryptography.hazmat.primitives import serialization
        with open(argv[2], "rb") as f:
            key = serialization.load_pem_private_key(f.read(), None)
        n, d = key.public_key().public_numbers().n, key.private_numbers().d
        salt = bytes.fromhex(argv[4])
        em_bits = n.bit_length() - 1
        em_len = (em_bits + 7) // 8
        m_hash = hashlib.sha256(h(argv[3])).digest()
        hh = hashlib.sha256(bytes(8) + m_hash + salt).digest()
        db = bytes(em_len - len(salt) - 32 - 2) + bytes([1]) + salt
        mask, c = b"", 0
        while len(mask) < len(db):
            mask += hashlib.sha256(hh + c.to_bytes(4, "big")).digest()
            c += 1
        masked = bytearray(x ^ y for x, y in zip(db, mask))
        masked[0] &= 0xFF >> (8 * em_len - em_bits)
        em = bytes(masked) + hh + bytes([0xBC])
        k = (n.bit_length() + 7) // 8
        print(pow(int.from_bytes(em, "big"), d, n).to_bytes(k, "big").hex())
    elif op == "rsaparts":
        from cryptography.hazmat.primitives import serialization
        with open(argv[2], "rb") as f:
            key = serialization.load_pem_private_key(f.read(), None)
        pr = key.private_numbers()
        n = pr.public_numbers.n
        nl, pl, ql = (n.bit_length() + 7) // 8, (pr.p.bit_length() + 7) // 8, (pr.q.bit_length() + 7) // 8
        parts = [(pr.d, nl), (pr.p, pl), (pr.q, ql), (pr.dmp1, pl), (pr.dmq1, ql), (pr.iqmp, pl)]
        print(" ".join(x.to_bytes(l, "big").hex() for x, l in parts), pr.p.bit_length(), pr.q.bit_length())
    elif op == "pssverify":
        from cryptography.hazmat.primitives import serialization
        with open(argv[2], "rb") as f:
            pub = serialization.load_pem_private_key(f.read(), None).public_key()
        try:
            pub.verify(bytes.fromhex(argv[4]), h(argv[3]), padding.PSS(mgf=padding.MGF1(hashes.SHA256()), salt_length=32), hashes.SHA256())
            print("true")
        except InvalidSignature:
            print("false")
    elif op == "p256dh":
        # the shared x (hex) of private key D with the peer's share (04 || x || y, hex)
        key = ec.derive_private_key(int(argv[2], 16), ec.SECP256R1())
        peer = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), h(argv[3]))
        print(key.exchange(ec.ECDH(), peer).hex())
    elif op == "x509":
        # a certificate file's subject CN|issuer CN|serial|not before|not
        # after (Unix seconds)|DNS names (comma)|CA (true/false)
        with open(argv[2], "rb") as f:
            cert = x509.load_der_x509_certificate(f.read())
        cn = lambda n: n.get_attributes_for_oid(x509.NameOID.COMMON_NAME)[0].value
        try:
            sans = cert.extensions.get_extension_for_class(x509.SubjectAlternativeName).value.get_values_for_type(x509.DNSName)
        except x509.ExtensionNotFound:
            sans = []
        ca = cert.extensions.get_extension_for_class(x509.BasicConstraints).value.ca
        print("|".join([cn(cert.subject), cn(cert.issuer), str(cert.serial_number),
                        str(calendar.timegm(cert.not_valid_before.utctimetuple())), str(calendar.timegm(cert.not_valid_after.utctimetuple())),
                        ",".join(sans), str(ca).lower()]))
    elif op == "hash":
        print(hashlib.new(argv[2], h(argv[3])).hexdigest())
    elif op == "hkdf":
        salt = h(argv[4]) or None
        print(HKDF(alg(argv[2]), int(argv[6]), salt, h(argv[5])).derive(h(argv[3])).hex())
    elif op == "label":
        full = b"tls13 " + argv[4].encode("ascii")
        context = h(argv[5])
        length = int(argv[6])
        info = length.to_bytes(2, "big") + bytes([len(full)]) + full + bytes([len(context)]) + context
        print(HKDFExpand(alg(argv[2]), length, info).derive(h(argv[3])).hex())
    else:
        raise SystemExit("unknown operation " + op)


main(sys.argv)
