#
# Tevorix VNC
# Copyright (c) 2026 Tevorix Labs
# SPDX-License-Identifier: GPL-2.0-or-later
#
# See LICENSE for licensing details.
#

import ctypes as C, socket,ssl,threading,subprocess,tempfile,os,hashlib,struct,sys
lib=C.CDLL(os.path.abspath(sys.argv[1]))
lib.way_open.argtypes=[C.c_char_p,C.c_int]+[C.c_char_p]*5
with tempfile.TemporaryDirectory() as d:
 cert=d+'/cert.pem';key=d+'/key.pem'
 subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-days','1','-subj','/CN=test','-keyout',key,'-out',cert],check=True,stderr=subprocess.DEVNULL)
 ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER);ctx.load_cert_chain(cert,key)
 digest=hashlib.sha256(ssl.PEM_cert_to_DER_cert(open(cert).read())).digest().hex(':').upper().encode()
 ver=b'RFB 003.008\n'
 def read(s,n):
  b=b''
  while len(b)<n:
   t=s.recv(n-len(b))
   if not t:break
   b+=t
  return b
 for mode in ['discover','changed','rejected','accepted']:
  listener=socket.socket();listener.bind(('127.0.0.1',0));listener.listen();listener.settimeout(4)
  events=[]
  def peer():
   s,_=listener.accept();s.settimeout(4);s.sendall(ver);assert read(s,12)==ver
   s.sendall(bytes([3,19,129,5]));assert read(s,1)==bytes([19])
   s.sendall(bytes([0,2]));assert read(s,2)==bytes([0,2])
   s.sendall(bytes([0,1])+struct.pack('!I',262));assert read(s,4)==struct.pack('!I',262)
   s.sendall(b'\x01')
   with ctx.wrap_socket(s,server_side=True) as t:
    if mode in ['discover','changed']:assert read(t,1)==b''
    else:
     assert read(t,8)==struct.pack('!II',4,6) and read(t,10)==b'usersecret'
     t.sendall(struct.pack('!I',int(mode=='rejected')))
     if mode=='accepted':
      assert read(t,1)==b'\1';t.sendall(b'screen');assert read(t,3)==b'key'
   events.append(True)
  th=threading.Thread(target=peer);th.start()
  f=C.create_string_buffer(96);e=C.create_string_buffer(256)
  pin={'discover':b'','changed':b'AB:CD'}.get(mode,digest)
  fd=lib.way_open(b'127.0.0.1',listener.getsockname()[1],b'user',b'secret',pin,f,e)
  assert f.value==digest
  if mode=='accepted':
   assert fd>=0,e.value
   with socket.socket(fileno=fd) as s:
    assert read(s,12)==ver;s.sendall(ver);assert read(s,2)==b'\1\1';s.sendall(b'\1');assert read(s,4)==bytes(4)
    s.sendall(b'\1');assert read(s,6)==b'screen';s.sendall(b'key')
  else:assert fd<0 and e.value
  th.join(5);listener.close();assert events;print('PASS',mode)
