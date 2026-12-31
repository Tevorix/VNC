#
# Tevorix VNC
# Copyright (c) 2026 Tevorix Labs
# SPDX-License-Identifier: GPL-2.0-or-later
#
# See LICENSE for licensing details.
#

"""Run on the VNC host over trusted SSH. Reads only the local server's public key."""
import hashlib
import socket
import struct
import sys

def der(tag, data):
    n = len(data)
    size = bytes([n]) if n < 128 else (bytes([0x81, n]) if n < 256 else b'\x82' + struct.pack('!H', n))
    return bytes([tag]) + size + data

def positive(data):
    data = data.lstrip(b'\0') or b'\0'
    return der(2, (b'\0' if data[0] >= 128 else b'') + data)

def fingerprint(modulus, exponent):
    rsa = der(48, positive(modulus) + positive(exponent))
    algorithm = bytes.fromhex('300d06092a864886f70d0101010500')
    spki = der(48, algorithm + der(3, b'\0' + rsa))
    return hashlib.sha256(spki).hexdigest().upper()

def main():
    port = int(sys.argv[1]) if len(sys.argv)>1 else 5900
    with socket.create_connection(('127.0.0.1', port), timeout=6) as s:
        def take(n):
            buf = bytearray()
            while len(buf)<n:
                chunk = s.recv(n-len(buf))
                if not chunk:
                    raise SystemExit('Local server closed the connection.')
                buf.extend(chunk)
            return bytes(buf)
        if not take(12).startswith(b'RFB '):
            raise SystemExit('Local service is not VNC.')
        s.sendall(b'RFB 003.008\n')
        choices = take(take(1)[0])
        chosen = next((i for i in (129,133,5,13) if i in choices),None)
        if not chosen:
            raise SystemExit('No encrypted RSA-AES option on loopback. Check the VNC server and port.')
        s.sendall(bytes([chosen]))
        bits = int.from_bytes(take(4),'big')
        if not 2048 <= bits <= 8192:
            raise SystemExit('Unsupported RSA key length.')
        n = (bits+7)//8
        value = fingerprint(take(n),take(n))
        print('Server RSA key SHA-256 (SPKI)')
        print(':'.join(value[i:i+2] for i in range(0,64,2)))

if __name__ == '__main__':
    main()
