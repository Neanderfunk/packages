#!/usr/bin/env python3
"""Nachgebildeter MeshCore-Companion fuer die Test-VM.

Spricht das serielle Protokoll der Firmware (examples/companion_radio) ueber
einen Unix-Socket, an dem in QEMU ein usb-serial haengt. Steuerung ueber
stdin-FIFO: "rx <Knoten: Text>" legt eine Nachricht in den ersten Kanal, "rx2" in den zweiten, "rxhex <hex>"
rohe Bytes, "boot" schickt Starttext, "stumm"/"laut" stellt Antworten ab und an,
"repeat" schaltet das Weiterleiten ein, "roh <hex>" meldet ein empfangenes Funkpaket, "modell ..." gibt sich als anderes Board aus.
"""
import hashlib, os, select, socket, struct, sys, time

sock_path, fifo, name = sys.argv[1], sys.argv[2], (sys.argv[3] if len(sys.argv) > 3 else 'WIR-Test')
# LEER=1: frisch geflashtes Modul, in dem Repeat eingeschaltet ist. PROTO: Protokollversion der Firmware
leer, proto = os.environ.get('LEER') == '1', int(os.environ.get('PROTO', 14))
c_ = dict(name=name.encode(), freq=869525 if leer else 869618, bw=250000 if leer else 62500, sf=11 if leer else 8, cr=5 if leer else 8,
    tx=10, rx=0, af=1000, mode=0, region=b'' if leer else b'de', rep=1 if leer else 0, cad=b'on' if leer else b'off')
# Fuer tests/verstaerker.sh umstellbar: Modell und ob es radio.fem.txgain kennt
model, fem = b'Heltec V4 TFT', False
chans = {0: (b'Public', bytes.fromhex('8b3387e9c5cdea6ac9e5edbaa115cd72'))}
pos = (0, 0)
queue, clock, mute, buf, rx = [], int(time.time()) - 5000, False, b'', b''
t0 = time.time()
s = socket.socket(socket.AF_UNIX); s.connect(sock_path)
if not os.path.exists(fifo): os.mkfifo(fifo)
ctl = os.open(fifo, os.O_RDWR | os.O_NONBLOCK)

def log(*a): print(f'{time.time()-t0:7.1f}', *a, flush=True)
def tx(f):
    if not mute: s.sendall(b'>' + struct.pack('<H', len(f)) + f)
def put(text, idx=1, hops=2, snr=-14):
    queue.append(bytes([17, snr & 255, 0, 0, idx, hops, 0]) + struct.pack('<I', int(time.time())) + text)
    tx(b'\x83')

def handle(f):
    global clock, pos
    c = f[0]
    if c != 10: log('cmd', c, len(f))
    if c == 1:
        tx(bytes([5, 1, c_['tx'] & 255, 22]) + bytes(32) + struct.pack('<ii', *pos) + bytes([0, 1, 0, 1]) + struct.pack('<II', c_['freq'], c_['bw']) + bytes([c_['sf'], c_['cr']]) + c_['name'])
    elif c == 22: tx(bytes([13, proto, 175, 40]) + bytes(4) + b'28 Dec 2026\0' + model.ljust(40, b'\0') + b'v1.19.0'.ljust(20, b'\0') + bytes([c_['rep'], c_['mode']]))
    elif c == 5: tx(b'\x09' + struct.pack('<I', clock))
    elif c == 6:
        t = struct.unpack('<I', f[1:5])[0]
        if t >= clock: clock = t; log('zeit gestellt', t); tx(b'\0')
        else: tx(b'\x01\x06')
    elif c == 14: pos = struct.unpack('<ii', f[1:9]); log('FLASH position gesetzt', *pos); tx(b'\0')
    elif c == 54: log('scope', f[2:18].hex()); tx(b'\0')
    elif c == 64: tx(b'\x1c' + (c_['region'].ljust(31, b'\0') + hashlib.sha256(b'#' + c_['region']).digest()[:16] if c_['region'] else b''))
    elif c == 43: tx(bytes([23]) + struct.pack('<II', c_['rx'], c_['af']))
    elif c == 8: c_['name'] = f[1:32]; log('FLASH name', c_['name'].decode()); tx(b'\0')
    elif c == 11:
        c_['freq'], c_['bw'], c_['sf'], c_['cr'] = struct.unpack('<IIBB', f[1:11]); c_['rep'] = f[11] if len(f) > 11 else 0; log('FLASH funk', c_['freq'], c_['bw'], c_['sf'], c_['cr'], 'repeat', c_['rep']); tx(b'\0')
    elif c == 12: c_['tx'] = struct.unpack('b', f[1:2])[0]; log('FLASH tx', c_['tx']); tx(b'\0')
    elif c == 21: c_['rx'], c_['af'] = struct.unpack('<II', f[1:9]); log('FLASH tuning', c_['rx'], c_['af']); tx(b'\0')
    elif c == 61: c_['mode'] = f[2]; log('FLASH hashmode', c_['mode']); tx(b'\0')
    elif c == 63:
        ok = len(f) == 48 and f[32:48] == hashlib.sha256(b'#' + f[1:32].rstrip(b'\0')).digest()[:16]
        c_['region'] = f[1:32].rstrip(b'\0'); log('FLASH region', c_['region'].decode(), 'schluessel ok' if ok else 'SCHLUESSEL FALSCH'); tx(b'\0')
    elif c == 66 and fem and f[1:] == b'get radio.fem.txgain': tx(b'\x1d> on')
    elif c == 66 and proto >= 14 and f[1:] == b'get cad': tx(b'\x1d> ' + c_['cad'])
    elif c == 66 and proto >= 14 and f[1:9] == b'set cad ': c_['cad'] = f[9:]; log('FLASH cad', c_['cad'].decode()); tx(b'\x1dOK')
    elif c == 66 and f[1:] != b'get radio.fem.rxgain': tx(b'\x1dUnknown command')
    elif c == 59: tx(bytes([25, 1, 0]))
    elif c == 20: tx(bytes([12]) + struct.pack('<HII', 4120, 120, 1400))
    elif c == 4: tx(bytes([2]) + struct.pack('<I', 17)); tx(bytes([4]) + bytes(4))
    elif c == 56 and f[1] == 0: tx(bytes([24, 0]) + struct.pack('<HIHB', 4120, int(time.time() - t0) + 90061, 2, 1))
    elif c == 56 and f[1] == 1: tx(bytes([24, 1]) + struct.pack('<hbbII', -112, -97, -14, 321, 4567))
    elif c == 56 and f[1] == 2: tx(bytes([24, 2]) + struct.pack('<7I', 1234, 56, 50, 6, 1200, 34, 7))
    elif c == 66: tx(b'\x1d> on')
    elif c == 31:
        n, k = chans.get(f[1], (b'', bytes(16)))
        tx(bytes([18, f[1]]) + n.ljust(32, b'\0') + k)
    elif c == 32:
        n, k = f[2:34].rstrip(b'\0'), f[34:50]
        chans[f[1]] = (n, k); log('FLASH kanal gesetzt', f[1], n, 'schluessel ok' if k == hashlib.sha256(n).digest()[:16] else 'SCHLUESSEL FALSCH'); tx(b'\0')
    elif c == 10: tx(queue.pop(0) if queue else b'\x0a')
    elif c == 3: log('FUNK', f[2], struct.unpack('<I', f[3:7])[0], f[7:].decode(errors='replace')); tx(b'\0')
    else: tx(b'\x01\x01')

log('bereit')
while True:
    r, _, _ = select.select([s, ctl], [], [])
    if s in r:
        d = s.recv(4096)
        if not d: log('ende'); break
        buf += d
        while True:
            i = buf.find(b'<')
            if i < 0: buf = b''; break
            buf = buf[i:]
            if len(buf) < 3: break
            l = struct.unpack('<H', buf[1:3])[0]
            if len(buf) < 3 + l: break
            f, buf = buf[3:3+l], buf[3+l:]
            if f: handle(f)
    if ctl in r:
        rx += os.read(ctl, 65536)
        while b'\n' in rx:
            line, rx = rx.split(b'\n', 1)
            w, _, a = line.partition(b' ')
            if w == b'rx': put(a)
            elif w == b'rx2': put(a, idx=2)
            elif w == b'roh': tx(b'\x88' + struct.pack('bb', -14, -97) + bytes.fromhex(a.decode()))
            elif w == b'rxhex': put(bytes.fromhex(a.decode()))
            elif w == b'fremd': put(a, idx=0)
            elif w == b'fremd5': put(a, idx=5)
            elif w == b'dm': queue.append(bytes([16, 242, 0, 0]) + bytes(6) + bytes([2, 0]) + struct.pack('<I', int(time.time())) + a); tx(b'\x83')
            elif w == b'boot': s.sendall(b'ESP-ROM:esp32s3 > boot> \xff\xff>>\r\n')
            elif w == b'modell':
                # modell <TX im Modul> <FEM 0|1> <Protokoll> <Name>
                t, m, v, model = a.split(b' ', 3); c_['tx'], fem, proto = int(t), m == b'1', int(v); log('modell', model.decode())
            elif w == b'repeat': c_['rep'] = 1
            elif w == b'stumm': mute = True
            elif w == b'laut': mute = False
