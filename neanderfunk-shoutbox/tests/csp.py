#!/usr/bin/env python3
"""Traegt in jede Seite die Pruefsumme ihres Skripts ein. Der Browser fuehrt dann
nur dieses eine Skript aus, eingeschleuste nicht. Nach jeder Aenderung an einem
Skript aufrufen; mit --check nur pruefen."""
import base64, glob, hashlib, os, re, sys
ok = True
for p in sorted(glob.glob(os.path.dirname(os.path.abspath(__file__)) + '/../files/lib/shoutbox/www/*.html')):
    t = open(p, encoding='utf-8').read()
    s = re.findall(r'<script>(.*?)</script>', t, re.S)
    assert len(s) == 1, p
    h = base64.b64encode(hashlib.sha256(s[0].encode()).digest()).decode()
    m = f'''<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'sha256-{h}'; style-src 'unsafe-inline'; connect-src 'self'; img-src data:; base-uri 'none'; form-action 'none'">\n'''
    n = re.sub(r'<meta http-equiv="Content-Security-Policy"[^\n]*\n', '', t).replace('<meta charset="utf-8">\n', '<meta charset="utf-8">\n' + m, 1)
    if n != t:
        ok = False
        if '--check' not in sys.argv: open(p, 'w', encoding='utf-8').write(n)
        print('veraltet:' if '--check' in sys.argv else 'erneuert:', os.path.basename(p))
sys.exit(0 if ok or '--check' not in sys.argv else 1)
