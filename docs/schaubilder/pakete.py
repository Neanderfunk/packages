#!/usr/bin/env python3
"""Baut die Schaubilder der Paket-READMEs nach <paket>/docs/bilder. Die der Shoutbox baut neanderfunk-shoutbox/docs/schaubilder.py."""
import os, sys
HIER = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HIER)
sys.dont_write_bytecode = True
from bild import *

def ziel(paket, name): return f'{HIER}/../../neanderfunk-{paket}/docs/bilder/{name}.svg'
def linie(b, x1, y1, x2, y2, farbe=GRAU, breite=2.5): b.t.append(f'<path d="M{x1} {y1}L{x2} {y2}" stroke="{farbe}" stroke-width="{breite}" fill="none"/>')
def flaeche(b, x, y, w, h, farbe, deckung=.14): b.t.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{farbe}" fill-opacity="{deckung}"/>')

# ddhcpd
b = Bild(1120, 500, 'Wer vergibt die IPv4-Adresse?', 'Mit ddhcpd antwortet der Router selbst. Die Router teilen sich dafür den Adressbereich der Domain.')
b.spalte(30, 100, 500, 310, 'Ohne ddhcpd', GRAU); b.spalte(590, 100, 500, 310, 'Mit ddhcpd', GRUEN)
b.box(45, 190, 115, 66, 'Handy', ['fragt'], BLAU); b.box(220, 190, 115, 66, 'Router', ['reicht weiter'], PINK); b.box(395, 190, 120, 66, 'Supernode', ['antwortet'], GRAU)
b.pfeil(163, 223, 217, 223); b.pfeil(338, 223, 392, 223); b.text(190, 180, 'WLAN', 13.5, GRAU, mitte=True); b.text(365, 180, 'VPN', 13.5, GRAU, mitte=True)
b.text(45, 305, 'Jede Anfrage geht durch das VPN zum Supernode.', 14.5, GRAU); b.text(45, 327, 'Ist der Internetanschluss ausgelastet,', 14.5, GRAU); b.text(45, 349, 'kommt die Antwort spät oder gar nicht.', 14.5, GRAU)
b.box(605, 146, 120, 66, 'Handy', ['fragt'], BLAU); b.pfeil(728, 179, 787, 179, '', GRUEN); b.text(757, 168, 'WLAN', 13.5, GRAU, mitte=True)
for i, z in enumerate(('antwortet aus Block 1', 'hat Block 2', 'hat Block 3')):
    b.box(790, 146 + 90 * i, 285, 62, f'Router {i+1}', [z], PINK)
    if i: b.pfeil(932, 121 + 90 * i, 932, 143 + 90 * i, '', TEXT)
b.text(605, 268, 'Die Router sprechen', 14.5, GRAU); b.text(605, 290, 'untereinander ab, wem', 14.5, GRAU); b.text(605, 312, 'welcher Block gehört.', 14.5, GRAU)
b.text(30, 442, 'Nur die Adressvergabe ist lokal, der Weg ins Internet führt weiter über den Supernode.', 14.5)
b.text(30, 466, 'Daneben kann der Supernode weiter Adressen vergeben, aus einem getrennten Bereich. Beim Neanderfunk hat ein Block 16 Adressen.', 14, GRAU)
b.fertig(ziel('ddhcpd', 'adressvergabe'), 'Ohne ddhcpd reicht der Router die Anfrage des Handys durch das VPN an den Supernode weiter. Mit ddhcpd antwortet der Router selbst aus einem eigenen Adressblock. Die Router sprechen untereinander ab, wem welcher Block gehört.')

# domainhelper
b = Bild(1120, 640, 'Drei Lagen, drei Antworten', 'Der Domainhelper sorgt dafür, dass jeder Knoten (Freifunk-Router) in der Domain steht, aus der sein Netz kommt.')
b.spalte(30, 100, 510, 480, 'Die Lage', GRAU); b.spalte(580, 100, 510, 480, 'Was der Domainhelper tut', GRUEN)
R = lambda x, y, n, z, f: b.box(x, y, 165, 66, n, [z], f)
for i, (kopf, tat) in enumerate((('bridge: Kabel zwischen zwei Domains', 'trennt das Mesh am Kabel, bis zum Neustart'), ('follow: Knoten ohne eigenes VPN am fremden Kabel', 'wechselt nach 60 Minuten die Domain'), ('island: kein Gateway in Sicht', 'stellt sich auf ein Mesh in Reichweite ein'))):
    y = 163 + 145 * i; b.text(45, y, kopf, 15, fett=True); b.text(595, y, tat, 15, GRUEN, True)
    if i: linie(b, 30, y - 27, 540, y - 27, '#cbd5e0', 1); linie(b, 580, y - 27, 1090, y - 27, '#cbd5e0', 1)
y = 178; R(45, y, 'Knoten A', 'Domain 1, VPN', BLAU); R(360, y, 'Knoten B', 'Domain 2, VPN', ORANGE); b.pfeil(213, y + 33, 357, y + 33, 'Kabel')
R(595, y, 'Knoten A', 'Domain 1, VPN', BLAU); R(910, y, 'Knoten B', 'Domain 2, VPN', ORANGE); linie(b, 763, y + 33, 907, y + 33); b.kreuz(835, y + 33)
y += 145; R(45, y, 'Knoten A', 'Domain 1, kein VPN', BLAU); R(360, y, 'Knoten B', 'Domain 2, VPN', ORANGE); b.pfeil(213, y + 33, 357, y + 33, 'Kabel')
R(595, y, 'Knoten A', 'jetzt Domain 2', ORANGE); R(910, y, 'Knoten B', 'Domain 2, VPN', ORANGE); b.pfeil(763, y + 33, 907, y + 33, 'Kabel', GRUEN)
y += 145; R(45, y, 'Knoten A', 'kein Gateway', BLAU); R(360, y, 'Mesh-Knoten B', 'anders eingestellt', ORANGE); linie(b, 213, y + 33, 357, y + 33, '#cbd5e0'); b.kreuz(285, y + 33)
R(595, y, 'Knoten A', 'wie Knoten B', ORANGE); R(910, y, 'Mesh-Knoten B', 'im WLAN zu hören', ORANGE); b.pfeil(763, y + 33, 907, y + 33, 'WLAN', GRUEN, True)
b.text(595, y + 90, 'Kanal nach 60 min, Domain erst nach 600 min', 13.5, GRAU)
b.text(30, 612, 'Vereinfacht, Genaues im Text. Der vierte Teil, locate, arbeitet nur in einer eigenen Domain mit Ortung, bei uns „Halteverbot“.', 13.5, GRAU)
b.fertig(ziel('domainhelper', 'drei-lagen'), 'Drei Lagen: Verbindet ein Kabel zwei Knoten mit eigenem VPN aus verschiedenen Domains, trennt bridge das Mesh am Kabel. Hängt ein Knoten ohne eigenes VPN am Kabel einer anderen Domain, wechselt follow ihn nach 60 Minuten dorthin. Sieht ein Knoten kein Gateway, stellt island ihn auf ein Mesh in Reichweite ein.')

# linkcheck
b = Bild(1120, 410, 'Vom fehlenden Nachbarn zum Neustart', 'Beispiel Mesh-Nachbarn: linkcheck greift erst beim dritten Lauf ein, und nur, wo vorher Nachbarn waren.')
b.t.append('<rect x="30" y="100" width="1060" height="46" rx="6" fill="#fff" stroke="#2f855a"/>'); b.text(46, 129, 'Voraussetzung: Das Interface hatte seit dem Start schon einmal mindestens zwei Nachbarn. Wer nie mehr als einen hatte, bleibt in Ruhe.', 14, GRUEN)
for i, (t, z, f) in enumerate((('Lauf 1', ['kein Nachbar mehr:', 'nur melden'], GRAU), ('Lauf 2', ['immer noch keiner:', 'nur melden'], GRAU), ('Lauf 3', ['nach etwa 10 Minuten:', 'WLAN neu starten'], ORANGE), ('Lauf 4', ['nach etwa 15 Minuten:', 'Knoten neu starten'], ROT))):
    x = 30 + 285 * i; b.box(x, 185, 205, 88, t, z, f)
    if i: b.pfeil(x - 77, 229, x - 3, 229, '5 min', beide=False)
b.text(30, 315, 'Kommt ein Nachbar zurück, beginnt die Zählung von vorn.', 15, GRUEN, True)
b.text(30, 342, 'In den ersten 60 Minuten nach dem Start wird nur gemeldet. Nach einem Neustart muss der Knoten (Freifunk-Router) erst wieder', 14, GRAU)
b.text(30, 363, 'Nachbarn sehen, bevor linkcheck noch einmal eingreift. So entsteht keine Schleife aus Neustarts.', 14, GRAU)
b.text(30, 384, 'Für Gateway und IPv6 gelten eigene Zeiten, siehe Text.', 14, GRAU)
b.fertig(ziel('linkcheck', 'strikes'), 'Fehlen auf einem Interface alle Nachbarn, meldet linkcheck das zweimal, startet beim dritten Lauf nach etwa 10 Minuten das WLAN neu und beim vierten nach etwa 15 Minuten den Knoten. Voraussetzung sind vorher mindestens zwei Nachbarn.')

# ssid-changer
b = Bild(1120, 440, 'Wann der Name des WLANs wechselt', 'Weg vom normalen Namen geht es langsam, zurück sofort. So springt er bei kurzen Aussetzern nicht hin und her.')
X = lambda m: 60 + 10 * (m - 20)
flaeche(b, X(20), 150, X(40) - X(20), 40, GRUEN, .3); flaeche(b, X(40), 150, X(105) - X(40), 40, ROT, .22); flaeche(b, X(105), 150, X(120) - X(105), 40, GRUEN, .3)
b.text(X(30), 175, 'Gateway erreichbar', 14, mitte=True); b.text(X(72.5), 175, 'kein Gateway', 14, mitte=True); b.text(X(112.5), 175, 'wieder da', 14, mitte=True)
flaeche(b, X(20), 215, X(60) - X(20), 40, BLAU, .2); flaeche(b, X(60), 215, X(106) - X(60), 40, ORANGE, .35); flaeche(b, X(106), 215, X(120) - X(106), 40, BLAU, .2)
b.text(X(40), 240, 'WLAN heißt „Freifunk“', 14, mitte=True); b.text(X(83), 240, 'WLAN heißt „FF_Offline_…“', 14, mitte=True); b.text(X(113), 240, '„Freifunk“', 14, mitte=True)
linie(b, X(20), 285, X(120), 285, TEXT, 2)
for m in range(20, 121, 10): linie(b, X(m), 280, X(m), 290 if m % 30 else 296, TEXT, 2 if m % 30 else 4); b.text(X(m), 313, str(m), 13.5, TEXT if m % 30 == 0 else GRAU, m % 30 == 0, True)
b.text(X(20), 135, 'Beispiel, Minuten seit dem Start des Knotens', 14, GRAU)
for m in (60, 90): b.t.append(f'<path d="M{X(m)} 145V280" stroke="{GRAU}" stroke-width="1.2" stroke-dasharray="4 4"/>')
b.text(30, 350, 'Hin: nur alle 30 Minuten (dicke Striche), und nur, wenn der Knoten in mindestens der Hälfte dieser Zeit offline war.', 14.5)
b.text(30, 374, 'Offline zählt erst nach 3 Minuten am Stück. Vom Ausfall bis zum neuen Namen dauert es so etwa 20 bis 50 Minuten.', 14.5)
b.text(30, 398, 'Zurück: bei der nächsten Prüfung, also binnen einer Minute.', 14.5, GRUEN, True)
b.text(30, 421, 'Mit den Vorgaben und tq_limit_enabled = false. In den ersten 5 Minuten nach dem Start darf der Name jede Minute wechseln.', 13.5, GRAU)
b.fertig(ziel('ssid-changer', 'zeitlicher-ablauf'), 'Beispiel: Ab Minute 40 ist kein Gateway erreichbar. An der nächsten 30-Minuten-Grenze, Minute 60, war der Knoten mehr als die Hälfte des Fensters offline, das WLAN heißt nun FF_Offline. In Minute 105 ist das Gateway wieder da, binnen einer Minute heißt das WLAN wieder Freifunk.')

# nodeplacer
b = Bild(1120, 500, 'Wie ein Knoten umzieht', 'Der Knoten (Freifunk-Router) holt sich den Auftrag selbst ab. Ohne gültige Signaturen der Community passiert nichts.')
b.spalte(30, 100, 260, 330, 'Community', GRAU); b.spalte(330, 100, 220, 330, 'Webserver', GRAU); b.spalte(590, 100, 500, 330, 'Knoten', PINK)
b.box(45, 160, 230, 84, 'Manifest schreiben', ['welcher Knoten soll', 'in welche Domain'], BLAU); b.box(45, 300, 230, 84, 'Signieren', ['mit den Schlüsseln', 'des Autoupdaters'], BLAU); b.pfeil(160, 247, 160, 297, beide=False)
b.box(345, 300, 190, 84, 'Mirror', ['nodeplacer.manifest'], GRAU); b.pfeil(278, 342, 342, 342, beide=False)
for i, (t, z) in enumerate((('Signaturen gültig?', 'genug davon, nicht abgelaufen'), ('Bin ich gemeint?', 'Node-ID, und noch nicht dort'), ('Versuch noch frei?', 'höchstens 3 in 7 Tagen'))):
    b.box(622, 146 + 82 * i, 258, 62, t, [z], PINK)
    if i: b.pfeil(750, 209 + 82 * (i - 1), 750, 227 + 82 * (i - 1), '', GRUEN, beide=False)
b.t.append(f'<path d="M538 342H571V177H619" stroke="{TEXT}" stroke-width="2.5" fill="none" marker-end="url(#p{TEXT[1:]})"/>'); b.etikett(571, 260, 'stündlich')
b.text(622, 398, 'Ein Nein: nichts tun, in einer', 13.5, GRAU); b.text(622, 416, 'Stunde wieder nachsehen.', 13.5, GRAU)
b.box(918, 200, 162, 84, 'domain', ['umschalten und', 'neu starten'], GRUEN); b.box(918, 310, 162, 84, 'firmware', ['Image der Ziel-', 'Domain laden'], GRUEN)
b.pfeil(883, 335, 915, 255, '', GRUEN, beide=False); b.pfeil(883, 345, 915, 350, '', GRUEN, beide=False)
b.text(30, 462, 'Welche der beiden Methoden gilt, steht in der Zeile des Knotens im Manifest.', 14.5)
b.text(30, 484, 'Wer den Knoten betreibt, kann das abschalten: nodeplacer.settings.disable=1', 14, GRAU)
b.fertig(ziel('nodeplacer', 'ablauf'), 'Die Community schreibt ein Manifest und signiert es, es liegt auf einem Webserver. Der Knoten holt es stündlich, prüft Signaturen, seine Node-ID und die Zahl der Versuche. Erst dann schaltet er die Domain um oder installiert die Firmware der Ziel-Domain.')

# setup-mode
b = Bild(1120, 486, 'Was passiert, wenn im Setup-Mode ein Kabel am LAN steckt?', 'Der Knoten (Freifunk-Router) vergibt nur dann selbst Adressen, wenn es im Netz niemand anders tut.')
b.box(30, 230, 190, 104, 'Kabel gesteckt', ['15 s DHCP-Server', 'suchen (vergibt im', 'Netz die Adressen)'], PINK)
for i, (f, z, t, zt, c) in enumerate((('Kein DHCP-Server da', 'zum Beispiel nur ein Laptop', 'Knoten vergibt Adressen', 'Seite unter 192.168.1.1', GRUEN), ('Heimrouter oder Firmennetz', 'ein fremder DHCP-Server', 'Knoten lässt sich eine Adresse geben', 'Seite unter dieser IP. Im Heimrouter: „gluon-setup-…“', BLAU), ('Weiterer Knoten im Setup', 'mehrere Neue an einem Switch', 'Knoten ordnet sich unter', 'einer nach dem anderen bekommt die 192.168.1.1', ORANGE), ('LAN eines Freifunk-Routers', 'Port mit Client-Netz', 'Knoten hält sich zurück', 'Seite am Kabel nicht erreichbar', GRAU))):
    y = 105 + 90 * i; b.box(300, y, 305, 66, f, [z], c); b.box(665, y, 425, 66, t, [zt], c); b.pfeil(223, 282 + 6 * (i - 1.5), 297, y + 33, '', TEXT, beide=False); b.pfeil(608, y + 33, 662, y + 33, '', TEXT, beide=False)
b.text(30, 468, 'Danach sucht der Knoten alle 30 bis 46 Sekunden wieder. Das Setup-WLAN gibt es nur mit dem Paket neanderfunk-setup-wifi, es ist davon unabhängig.', 13.5, GRAU)
b.fertig(ziel('setup-mode', 'lan-seite'), 'Steckt ein Kabel, sucht der Knoten 15 Sekunden nach einem DHCP-Server. Ist keiner da, vergibt er selbst Adressen, die Seite steht unter 192.168.1.1. Am Heimrouter lässt er sich eine Adresse geben. Bei einem anderen Knoten im Setup-Mode ordnet er sich unter. Im Client-Netz eines Freifunk-Routers hält er sich zurück.')

# port-roles
b = Bild(1120, 470, 'Was eine Rolle bedeutet', 'Jeder Port am Knoten (Freifunk-Router) bekommt genau eine Aufgabe. Sie entscheidet, was an das Kabel gehört.')
b.spalte(30, 100, 300, 330, 'Dein Knoten', PINK); b.spalte(500, 100, 590, 330, 'Am anderen Ende des Kabels', GRAU)
for i, (p, r, t, z, c) in enumerate((('WAN', 'Uplink', 'Heimrouter', 'der Weg ins Internet, darüber läuft das VPN', BLAU), ('LAN 1', 'Mesh', 'Ein weiterer Freifunk-Knoten', 'beide Knoten bilden ein gemeinsames Netz', ORANGE), ('LAN 2', 'Client', 'PC, Drucker, Access Point', 'wie im WLAN „Freifunk“', GRUEN), ('LAN 3', 'keine Rolle', 'Nichts', 'der Port wird nicht verwendet', GRAU))):
    y = 146 + 71 * i; b.box(45, y, 270, 60, f'Port {p}', [], c); b.box(515, y, 560, 60, t, [z], c)
    if i < 3: b.pfeil(318, y + 30, 512, y + 30, r, c if c != BLAU else TEXT)
    else: linie(b, 318, y + 30, 512, y + 30, '#cbd5e0'); b.etikett(415, y + 30, r, GRAU)
b.text(30, 457, 'Beispiel. Uplink und Mesh auf demselben Port bietet die Seite bewusst nicht an.', 14, GRAU)
b.fertig(ziel('port-roles', 'rollen'), 'Beispiel mit vier Ports: Uplink führt zum Heimrouter und ins Internet, Mesh zu einem weiteren Freifunk-Knoten, Client zu PC, Drucker oder Access Point. Ein Port ohne Rolle wird nicht verwendet.')
b = Bild(1120, 440, 'Zwei Mesh-Knoten an einem Knoten', 'Der Mesh-Modus entscheidet, ob Knoten B und C sich über den Switch von Knoten A direkt sehen.')
for i, (n, z1, z2, f) in enumerate((('isolate (Vorgabe)', 'eine Bridge, Ports getrennt', 'braucht Hilfe vom Switch', GRUEN), ('separate', 'je Port eine eigene Bridge', 'geht mit jedem Switch', GRUEN), ('bridge', 'eine Bridge, nichts getrennt', 'B und C sehen sich direkt', ORANGE))):
    x = 30 + 365 * i; b.spalte(x, 100, 330, 260, n, f)
    b.box(x + 15, 150, 300, 84, 'Knoten A', [z1, z2], PINK); b.box(x + 15, 290, 120, 44, 'Knoten B', [], BLAU); b.box(x + 195, 290, 120, 44, 'Knoten C', [], BLAU)
    b.pfeil(x + 75, 237, x + 75, 287, 'Mesh'); b.pfeil(x + 255, 237, x + 255, 287, 'Mesh')
    if i < 2: b.kreuz(x + 165, 312); b.text(x + 165, 350, 'nicht direkt', 13, ROT, mitte=True)
    else: b.pfeil(x + 138, 312, x + 192, 312, '', ORANGE)
b.text(30, 394, 'Getrennt heißt: B und C erreichen sich weiter, aber über das Mesh von A. Der Switch leitet nichts an A vorbei.', 14.5)
b.text(30, 418, 'Der Modus auto nimmt isolate, wenn der Switch es kann, sonst separate.', 14.5, GRAU)
b.fertig(ziel('port-roles', 'mesh-modus'), 'Zwei Mesh-Knoten B und C hängen an zwei Ports von Knoten A. Bei isolate und separate sehen sie sich nicht direkt, sondern nur über das Mesh von A. Bei bridge sehen sie sich direkt.')

# wifi-blackout
b = Bild(1120, 370, 'Wenn niemand mehr das WLAN nutzt', 'Eine einzige Station irgendwo am Knoten reicht, und die Uhr beginnt von vorn.')
b.box(30, 120, 265, 104, 'Keine Station', ['kein Client, kein Mesh-', 'Nachbar, auf keinem Radio'], GRAU); b.box(430, 120, 265, 104, 'WLAN neu starten', ['wenn die Radios zugleich', 'seit 281 Minuten laufen'], ORANGE); b.box(830, 120, 260, 104, 'Knoten neu starten', ['wenn immer noch', 'keine Station da ist'], ROT)
b.pfeil(298, 172, 427, 172, '171 min', beide=False); b.pfeil(698, 172, 827, 172, '281 min', beide=False)
b.text(30, 268, 'Station heißt: ein verbundenes Handy, ein Laptop oder ein Nachbarknoten im WLAN-Mesh.', 14.5)
b.text(30, 292, 'Ein Knoten (Freifunk-Router) ganz ohne Nutzung und Mesh-Nachbarn startet deshalb nach gut neun Stunden neu. Das ist gewollt:', 14.5)
b.text(30, 314, 'Von innen lässt sich das nicht von einem Radio unterscheiden, das seit dem Start nichts mehr empfängt.', 14.5)
b.text(30, 345, 'Mit den Vorgaben. Abschalten je Knoten: wifi_blackout.settings.disabled=1', 14, GRAU)
b.fertig(ziel('wifi-blackout', 'ablauf'), 'Ist 171 Minuten lang keine Station verbunden und laufen die Radios seit mindestens 281 Minuten, startet das Paket das WLAN neu. Ist 281 Minuten später immer noch keine da, startet es den Knoten neu.')

# hotfix
b = Bild(1120, 440, 'Wer passt worauf auf?', 'Vier Pakete halten einen Knoten (Freifunk-Router) am Laufen. Jedes stellt eine andere Frage.')
for i, (n, fr, zeilen, tat, f) in enumerate((('hotfix', 'Ist dieses Gerät gesund?', ['Speicher und /tmp', 'WLAN-Treiber, hostapd', 'Ethernet, VPN-Dienst', 'respondd, dropbear'], ['WLAN-Neustart', 'oder Reboot'], PINK), ('linkcheck', 'Geht das Netz drumherum?', ['Mesh-Nachbarn', 'Bridges und Ports', 'Gateway', 'IPv6 im Freifunk-Netz'], ['WLAN-Neustart', 'oder Reboot'], BLAU), ('wifi-blackout', 'Ist überhaupt jemand da?', ['Clients und', 'Mesh-Nachbarn an', 'allen Radios zusammen'], ['nach Stunden: WLAN-', 'Neustart, dann Reboot'], ORANGE), ('weeklyreboot', 'fragt nichts', ['räumt weg, was von', 'innen nicht zu', 'erkennen ist'], ['Reboot donnerstags', 'ab 3:15 Uhr'], GRAU))):
    x = 30 + 270 * i; b.spalte(x, 100, 250, 280, n, f); b.text(x + 15, 162, fr, 14.5, fett=True)
    for k, z in enumerate(zeilen): b.text(x + 15, 192 + 22 * k, z, 14.5, GRAU)
    linie(b, x, 300, x + 250, 300, '#cbd5e0', 1)
    for k, z in enumerate(tat): b.text(x + 15, 328 + 22 * k, z, 14.5, f if f != GRAU else TEXT, True)
b.text(30, 412, 'Läuft gerade ein Firmware-Update, startet keines davon den Knoten neu.', 14.5, GRAU)
b.fertig(ziel('hotfix', 'wer-prueft-was'), 'hotfix prüft das Gerät selbst, linkcheck das Netz drumherum, wifi-blackout, ob überhaupt eine Station verbunden ist. weeklyreboot startet den Knoten einmal pro Woche neu.')
