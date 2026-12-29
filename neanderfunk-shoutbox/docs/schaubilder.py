#!/usr/bin/env python3
"""Baut die Schaubilder der Doku als SVG nach docs/bilder. Ohne weitere Pakete.
Spalten nach Ort, je Bild eine Aussage. Durchgezogen: Nachricht geht diesen Weg. Gestrichelt: Funk."""
import os
from xml.sax.saxutils import escape as e
# Erst auf True setzen, wenn die Regel auf allen Supernodes liegt
SPERRE_AKTIV = True
STAND = '29.12.2026'
OUT = os.path.dirname(os.path.abspath(__file__)) + '/bilder/'
BLAU, PINK, ORANGE, GRUEN, ROT, TEXT, GRAU = '#2b6cb0', '#c2185b', '#c05621', '#2f855a', '#c53030', '#1a202c', '#4a5568'

class Bild:
    def __init__(s, w, h, titel, kern):
        s.w, s.h, s.titel, s.kern, s.t = w, h, titel, kern, []
        s.text(30, 44, titel, 25, fett=True); s.text(30, 74, kern, 17, GRAU)
    def text(s, x, y, t, gr=15, farbe=TEXT, fett=False, mitte=False):
        s.t.append(f'<text x="{x}" y="{y}" font-size="{gr}" fill="{farbe}"{" font-weight=\"700\"" if fett else ""}{" text-anchor=\"middle\"" if mitte else ""}>{e(t)}</text>')
    def spalte(s, x, y, w, h, name, farbe):
        s.t.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8" fill="#fff" fill-opacity=".55" stroke="#cbd5e0"/><path d="M{x} {y+34}v-26a8 8 0 0 1 8-8h{w-16}a8 8 0 0 1 8 8v26z" fill="{farbe}"/>')
        s.text(x + w / 2, y + 23, name, 16, '#fff', True, True)
    def box(s, x, y, w, h, name, zeilen, farbe):
        s.t.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="5" fill="#fff" stroke="#a0aec0"/><rect x="{x}" y="{y}" width="6" height="{h}" fill="{farbe}"/>')
        s.text(x + 16, y + 24, name, 16, fett=True)
        for i, z in enumerate(zeilen): s.text(x + 16, y + 45 + 18 * i, z, 14, GRAU)
    def pfeil(s, x1, y1, x2, y2, etikett='', farbe=TEXT, funk=False, beide=True, dy=0):
        s.t.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{farbe}" stroke-width="2.5"{" stroke-dasharray=\"7 5\"" if funk else ""} marker-end="url(#p{farbe[1:]})"{f" marker-start=\"url(#p{farbe[1:]})\"" if beide else ""}/>')
        if etikett: s.etikett((x1 + x2) / 2, (y1 + y2) / 2 + dy, etikett, farbe)
    def etikett(s, x, y, t, farbe=TEXT):
        b = len(t) * 7.6 + 12
        s.t.append(f'<rect x="{x-b/2}" y="{y-12}" width="{b}" height="23" rx="4" fill="#fff" stroke="{farbe}" stroke-width=".8"/>')
        s.text(x, y + 4.5, t, 13.5, farbe, mitte=True)
    def kreuz(s, x, y):
        s.t.append(f'<circle cx="{x}" cy="{y}" r="15" fill="#fff" stroke="{ROT}" stroke-width="2.5"/><path d="M{x-7} {y-7}l14 14m0-14l-14 14" stroke="{ROT}" stroke-width="3"/>')
    def fertig(s, datei, alt):
        spitzen = ''.join(f'<marker id="p{f[1:]}" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6.5" markerHeight="6.5" orient="auto-start-reverse"><path d="M0 0L10 5L0 10z" fill="{f}"/></marker>' for f in (TEXT, PINK, ORANGE, GRUEN, ROT))
        open(OUT + datei, 'w', encoding='utf-8').write(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {s.w} {s.h}" width="{s.w}" height="{s.h}" role="img" font-family="DejaVu Sans, Verdana, Arial, sans-serif">\n<title>{e(alt)}</title>\n<defs>{spitzen}</defs>\n<rect width="{s.w}" height="{s.h}" rx="10" fill="#f1f5f9"/>\n' + '\n'.join(s.t) + '\n</svg>\n')

b = Bild(1120, 470, 'Was mit einer Nachricht passiert', 'Freifunk ist nur der Weg vom Handy zum Router. Nach MeshCore geht nur, was jemand in einen MeshCore-Kanal schreibt.')
for x, w, n, f in ((30, 210, 'Bei dir', BLAU), (320, 280, 'Dein Freifunk-Router', PINK), (680, 410, 'Wohin die Nachricht geht', GRAU)): b.spalte(x, 100, w, 300, n, f)
b.box(45, 205, 180, 104, 'Handy, Laptop', ['im WLAN „Freifunk“,', 'nur mit dem Browser,', 'ohne App und Konto'], BLAU)
b.box(335, 146, 250, 66, '@lokal', ['für alle auf dieser Seite'], PINK)
b.box(335, 226, 250, 66, '@domainfunk', ['für die ganze Domain'], GRUEN)
b.box(335, 306, 250, 66, '@meshcore', ['ein Bereich je Kanal'], ORANGE)
b.text(700, 184, 'nirgendwohin, sie bleibt auf dem Router', 15, GRAU)
b.box(695, 226, 380, 66, 'Shoutboxen anderer Router', ['in derselben Domain, ohne Chat-Server'], GRUEN)
b.box(695, 306, 178, 84, 'MeshCore-Modul', ['ein normaler', 'USB-Companion'], ORANGE)
b.box(945, 306, 130, 84, 'MeshCore', ['Geräte in der', 'Umgebung'], ORANGE)
b.pfeil(228, 257, 332, 257, 'WLAN')
b.pfeil(588, 259, 692, 259, 'Netz', GRUEN); b.pfeil(588, 339, 692, 339, 'USB', ORANGE); b.pfeil(876, 348, 942, 348, '', ORANGE, True); b.etikett(909, 325, 'Funk', ORANGE)
b.text(30, 437, 'Durchgezogen: WLAN, Kabel, Freifunk-Netz.  Gestrichelt: MeshCore-Funk.  Ohne Modul gibt es nur die beiden oberen Bereiche.', 14, GRAU)
b.fertig('weg-einer-nachricht.svg', 'Weg einer Nachricht: Das Handy erreicht im Freifunk-WLAN den Router. @lokal bleibt dort, @domainfunk geht zu Shoutboxen anderer Freifunk-Router, @meshcore geht über USB an ein MeshCore-Modul und von dort per Funk ins MeshCore-Netz.')

b = Bild(1120, 480, 'Warum das keine MeshCore-Brücke ist', 'Zwei Module an zwei Routern hören sich nur per Funk. Durch das Freifunk-Netz läuft davon nichts.')
b.spalte(30, 100, 320, 250, 'Router A', PINK); b.spalte(770, 100, 320, 250, 'Router B', PINK)
for x in (45, 785):
    b.box(x, 146, 290, 66, 'Shoutbox', ['zeigt, was ihr eigenes Modul hört'], PINK)
    b.box(x, 262, 290, 66, 'MeshCore-Modul', ['sendet und empfängt nur per Funk'], ORANGE)
    b.pfeil(x + 145, 215, x + 145, 259, 'USB', ORANGE)
b.pfeil(338, 162, 782, 162, 'Freifunk-Netz: nur der Bereich @domainfunk', GRUEN)
b.pfeil(338, 199, 782, 199, '', ROT); b.kreuz(500, 199); b.etikett(648, 199, 'keine MeshCore-Nachrichten', ROT)
b.pfeil(338, 296, 782, 296, 'MeshCore-Funk, direkt oder über Repeater', ORANGE, True)
b.t.append('<rect x="30" y="372" width="1060" height="52" rx="6" fill="#fff" stroke="#cbd5e0"/>'); b.kreuz(58, 398)
b.text(86, 403, 'Gibt es nicht: MQTT, einen zentralen Server, eine Verbindung zur MeshCore-App oder ins Internet, Weiterleiten als Repeater.', 15)
b.text(30, 455, 'Erreichen sich A und B nicht per Funk, auch nicht über Repeater, sieht B die MeshCore-Nachrichten von A nicht. Das Freifunk-Netz ändert daran nichts.', 14, GRAU)
b.fertig('keine-bruecke.svg', 'Zwei Freifunk-Router mit je einem MeshCore-Modul. Durch das Freifunk-Netz läuft zwischen ihnen nur der Domainfunk, keine MeshCore-Nachricht. Die Module hören sich nur per MeshCore-Funk, direkt oder über Repeater.')

b = Bild(1120, 675, 'Wer erreicht was?', 'Eine Mesh-Wolke sind Router, die sich vor Ort per WLAN oder Kabel erreichen. Für sie ist die Seite gedacht.')
if SPERRE_AKTIV: b.text(30, 98, 'So ist es beim Neanderfunk eingestellt, seit dem 29.12.2026.', 15, GRAU, True); b.text(30, 119, 'Andere Communitys brauchen die Sperre auf ihren eigenen Supernodes. Mit Bastelei lässt sie sich umgehen.', 14, GRAU)
else:
    b.text(30, 98, f'So ist es geplant. Stand {STAND}: Die Sperre an den Supernodes ist noch nicht eingeschaltet.', 15, ROT, True)
    b.text(30, 119, 'Bis dahin kann auch Cem die Seite von Router 1 öffnen und dort in die MeshCore-Kanäle schreiben.', 14, ROT)
b.t.append('<g transform="translate(0 38)">')
b.spalte(30, 100, 470, 330, 'Deine Mesh-Wolke', PINK)
b.spalte(530, 100, 200, 330, 'Supernodes', GRAU); b.spalte(760, 100, 330, 330, 'Andere Wolke, gleiche Domain', BLAU)
b.box(300, 146, 185, 104, 'Router 1', ['mit Shoutbox und', 'MeshCore-Modul', 'Seite auf TCP 8869'], PINK)
b.box(300, 350, 185, 66, 'Router 2', ['ohne Shoutbox'], PINK)
b.box(45, 165, 130, 66, 'Anna', ['an Router 1'], BLAU); b.box(45, 350, 130, 66, 'Ben', ['an Router 2'], BLAU)
b.box(775, 146, 175, 86, 'Router 3', ['mit eigener', 'Shoutbox'], BLAU); b.box(970, 300, 105, 66, 'Cem', ['an Router 3'], BLAU)
b.pfeil(178, 198, 297, 198, 'Seite', GRUEN); b.pfeil(178, 383, 297, 383, '', GRUEN); b.pfeil(392, 347, 392, 253, 'Seite', GRUEN)
b.text(545, 157, 'verbinden die Wolken', 13, GRAU); b.text(545, 174, 'über das Internet', 13, GRAU)
b.pfeil(488, 212, 772, 212, 'Domainfunk, UDP 8080', GRUEN)
b.pfeil(1022, 297, 953, 222, '', GRUEN); b.etikett(1030, 258, 'eigene Seite', GRUEN)
b.pfeil(967, 333, 660, 333, '', ROT, beide=False); b.kreuz(630, 333); b.etikett(815, 333, 'Seite von Router 1', ROT)
b.text(630, 368, 'Seite gesperrt', 14, ROT, True, True); b.text(630, 387, '(TCP 8869)', 13, ROT, mitte=True)
y = 462; X = (45, 330, 560, 830)
b.t.append(f'<rect x="30" y="{y-20}" width="1060" height="172" rx="6" fill="#fff" stroke="#cbd5e0"/>')
for x, t in zip(X, ('Wer', 'Seite von Router 1', 'MeshCore über Router 1', 'Domainfunk')): b.text(x, y + 6, t, 15, fett=True)
for n, z in enumerate((('Anna und Ben, eigene Wolke', 'ja', 'lesen und schreiben', 'ja'), ('Cem, andere Wolke', 'nein', 'nein', 'ja, über Router 3'), ('Andere Freifunk-Domain', 'nein', 'nein', 'nein'), ('Aus dem Internet', 'nein', 'nein', 'nein'))):
    yy = y + 34 + 30 * n; b.t.append(f'<path d="M30 {yy-19}h1060" stroke="#e2e8f0"/>')
    for x, t in zip(X, z): b.text(x, yy + 2, t, 14.5, TEXT if x == 45 else ROT if t == 'nein' else GRUEN, x != 45)
b.t.append('</g>')
b.fertig('reichweite.svg', 'Wer erreicht was: Anna und Ben sind in derselben Mesh-Wolke wie Router 1 und können dessen Seite öffnen, dort auch MeshCore lesen und schreiben. Cem ist in einer anderen Wolke derselben Domain. Die Supernodes lassen den Domainfunk durch und sperren die Seite. Aus anderen Domains und aus dem Internet ist nichts erreichbar.' + ('' if SPERRE_AKTIV else f' Geplant, Stand {STAND} ist die Sperre noch nicht eingeschaltet.'))
