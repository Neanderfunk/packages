"""Zeichenklasse fuer die Schaubilder der Paket-Doku: SVG ohne weitere Pakete.
Grundsaetze: Spalten nach Ort, je Bild eine Aussage, Titel und ein Kernsatz, gleiche Farben fuer gleiche Dinge."""
import os
from xml.sax.saxutils import escape as e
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
        os.makedirs(os.path.dirname(datei) or '.', exist_ok=True)
        open(datei, 'w', encoding='utf-8').write(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {s.w} {s.h}" width="{s.w}" height="{s.h}" role="img" font-family="DejaVu Sans, Verdana, Arial, sans-serif">\n<title>{e(alt)}</title>\n<defs>{spitzen}</defs>\n<rect width="{s.w}" height="{s.h}" rx="10" fill="#f1f5f9"/>\n' + '\n'.join(s.t) + '\n</svg>\n')
