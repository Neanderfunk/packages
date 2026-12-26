Testprotokoll neanderfunk-domainhelper
======================================

Was an neanderfunk-domainhelper wann und wie geprüft wurde, aus dem
README des Pakets ausgelagert. Das Paket selbst beschreibt
[neanderfunk-domainhelper/README.md](../neanderfunk-domainhelper/README.md).

Welche Fälle der Wechsel-Matrix geprüft oder im Feld beobachtet sind, steht
gesammelt in [matrix-domainwechsel.md](matrix-domainwechsel.md) (Spalten
„getestet“ und „im Feld“, Abschnitt „Im Feld beobachtet“). Hier stehen die
Einzelheiten der Läufe.

Übersicht
---------

| Datum | Version | Teil | Gerät | Ergebnis |
| --- | --- | --- | --- | --- |
| 20.11.2026 | hvblocator 0.2 | locate | x86-VM | Startlauf meldet, Cron-Lauf danach still |
| 21.11.2026 | 0.3 | locate, nodeplacer | 2 x86-VMs, D-Link M60 | Meldung, `lan_switch`, E11 über den Locator |
| 21.11.2026 | 0.4 | locate (Shell) | M60, TL-WR1043ND v2 | gleiche Meldung wie 0.3 |
| 21.11.2026 | 0.5 | bridge | M60, TL-WR1043ND v2 | erkannt, getrennt; ohne VPN nur gemeldet |
| 21.11.2026 | 0.6 | bridge (procd) | M60 | getrennt bis Reboot |
| 21.11.2026 | 0.7 | island Fall a | M60 | Kanal nach 63 min umgestellt |
| 21.11.2026 | 0.8/0.9 | island Fall b, A1, B1 | WS-AP3825i, NWA50AX Pro | Domainwechsel, `lan_switch`, Mischbetrieb |
| 22.11.2026 | 0.11 | follow R1, bridge je Port | NWA50AX Pro, M60, TL-WR1043ND v2 | R1 mit Kanälen, Port-Trennung und Aufheben |
| 25.11.2026 | 0.14 bis 0.16 | WLAN-Scan | MR80X v2, TL-WR1043ND v2, M60, 4A Gigabit | passiv, drei Durchgänge (Tabelle im README) |
| 22.12.2026 | 0.17-3 | bridge, follow | Simulation, M60 (Trockenlauf) | kein Pendeln mehr, keine echte Trennung getestet |
| 22.12.2026 | 0.18 | bridge, mehrere Brücken | Simulation, M60 (Trockenlauf) | jeder Port für sich, keine echte Trennung getestet |
| 23.12.2026 | 0.18 | bridge, mehrere Brücken | 3 x86-VMs | zwei Ports einzeln getrennt und wieder verbunden |

Nicht getestet (Stand 23.12.2026, Feldbeobachtungen in der Matrix):

- eine Brücke zwischen zwei VPN-Knoten, die wirklich in verschiedenen Domains
  stehen (am 23.12.2026 war nur die gemeldete Domain eine andere);
- B1h (Gegenseite ohne `bridge`), B1w (eigenes Gateway über WLAN, R1
  trotzdem);
- R2 und das Nachfolgen über `island` im Labor (R2 kam im Feld vor);
- Trennen und Aufheben ohne Bridge (swconfig) im echten Lauf;
- ohne Bridge (swconfig) die Regel „nicht gegen eigene Nachbarn am LAN“.

20.11.2026: locate als hvblocator 0.2
-------------------------------------

Gluon-x86-VM (26111816bro, Multi-Key) in `25_hvb`:

- ohne Schlüssel kein Lauf und keine Ausgabe;
- mit Schlüssel in der Domain-Datei liest `gluon.site` die URLs, der
  Startlauf meldete nach dem ersten batman-Nachbarn (VPN) an
  `https://locator.ffnef.de/hvb/locate`;
- ein `run.sh cron` direkt danach tat nichts.

Den Paketbau selbst prüfte erst der Testbau. 0.3 benennt nur um (Paket,
Befehl `locate`, Schlüssel `neanderfunk_domainhelper.locator`), ohne neuen
Lauf auf einem Knoten.

21.11.2026: 0.3 in der Testfirmware 26112017sta
-----------------------------------------------

Multi, mit und ohne Key, zusammen mit nodeplacer 0.1-r2.

- **Zwei Gluon-x86-VMs in `25_hvb`** (Key-Image; Nonkey-Image mit dem
  Wizard per uci nachgespielt), Mesh-VPN an, kein WLAN: Der Startlauf
  meldete jeweils nach etwa 75 s Laufzeit (`gemeldet: 0 Netze an
  https://locator.ffnef.de/hvb/locate`). Mit einem Handeintrag im
  HVB-Manifest zogen beide per nodeplacer nach `21_dias` um. Dort läuft
  `locate` nicht mehr (keine URLs in der Domain).
- **D-Link M60 (Testgerät in `21_dias`), am Kabel an zwei Knoten in `21_dias`:** Nach
  `gluon-switch-domain 25_hvb` meldete der Startlauf bei 85 s Laufzeit
  50 Netze mit `lan_switch` und schaltete selbst nach `21_dias` zurück,
  ohne Mapserver.
- **Derselbe M60 ohne LAN-Mesh** (LAN-Ports zur Laufzeit abgeschaltet;
  `batctl if del` allein reicht nicht, netifd hängt die Bridge wieder an):
  Meldung mit 50 Netzen, ohne `lan_switch`. Der Locator ermittelte
  `21_dias` aus den Mesh-Punkten der Nachbarn (E11) und nahm den Knoten
  von selbst ins Manifest auf. Der planmäßige nodeplacer-Lauf schaltete ihn
  nach `21_dias`, etwa 50 min nach dem Wechsel nach `25_hvb`: etwa 15 min,
  bis die Karte ihn in `25_hvb` führte und der Manifest-Lauf ihn aufnahm,
  dann noch 37 min bis zum stündlichen nodeplacer-Lauf.

21.11.2026: 0.4 (Shell), live eingespielt ohne Build
----------------------------------------------------

- **M60 (mediatek-filogic), 26112017sta:** Trockenlauf `-n -a 25_hvb`
  neben 0.3: gleiche Felder und Werte (Uplink, Mesh-MACs, Nachbarzahlen,
  LAN-Nachbarn mit Domain, `lan_switch`, Exit-IP), je 50 Netze, davon
  13 Mesh-Punkte `dias-mesh` und 2 `hvb-mesh` in beiden, 47 von 50 BSSIDs
  gleich (Rest: Schwankung zwischen zwei Scans). Dann mit 0.4 nach
  `25_hvb` gesetzt: Der Startlauf meldete 50 Netze, erkannte die
  LAN-Nachbarn und schaltete nach `21_dias` zurück, wie 0.3. Der Locator
  nahm die Meldung an (User-Agent `neanderfunk-domainhelper/0.4`);
  Schlüssel und Typen aller Felder gleich wie bei 0.3, E11 ergab wie vorher
  `21_dias`.
- **TL-WR1043ND v2 (ath79, 64 MB), 26111912bro:** Trockenlauf aus `/tmp`:
  rc 0 nach 9 s, 43 Netze nach Pegel, kein VPN, Gateway über `mesh0`,
  LAN-Nachbar mit Domain erkannt.

21.11.2026: 0.5 und 0.6 (bridge)
--------------------------------

Live auf dem M60 und dem TL-WR1043ND v2, ohne Build. Eine fremde Domain
wurde mit `test_domain=13_dusfl` vorgetäuscht, die Nachbarn standen
wirklich in `21_dias`.

- **M60** (eigenes VPN, Bridge `br-mesh_other`, Nachbarn ERX mit VPN und
  1043v2 ohne): Brücke um 05:24:05 erkannt und gemeldet (Syslog, Banner),
  um 05:26:11 getrennt (ebtables, zwei Regeln). Von Hand gelöschte Regeln
  setzte der nächste Lauf neu. In 0.5 nach 10 min frei, gleich wieder
  erkannt und nach der Frist erneut getrennt, jetzt für 20 min. Vorher von
  Hand geprüft: Mit den Regeln fallen die LAN-Nachbarn nach gut 200 s aus
  `batctl n`, ohne Regeln sind sie nach 20 s zurück.
- **TL-WR1043ND v2** (kein eigenes VPN, `eth1.1` ohne Bridge): Der
  Trockenlauf meldet die Brücke und lässt sie stehen („kein eigenes VPN“);
  das Ziel wäre `ifdown mesh_other`.
- **0.6 auf dem M60**, gekürzt wie aus dem Bau (`strip-shell-comments`):
  Schleife als procd-Instanz, Brücke um 06:38:09 erkannt, um 06:39:51
  getrennt (ein Durchgang später, nicht auf der vollen Minute), keine
  Freigabe mehr.

21.11.2026: 0.7 (island Fall a)
-------------------------------

Live auf dem M60. Als Insel hergerichtet: Mesh-VPN mit `ifdown`, LAN-Mesh
per ebtables getrennt, Kanäle 1 und 36 statt 9 und 44, alle
linkcheck-Prüfungen als uci-Delta aus. Die Nachbarn in `21_dias` blieben
auf 9 und 44.

- Gateway ab 09:03 weg. Um 10:07:31, also nach 63 min (60 min plus 3 min
  Versatz aus der MAC), meldete der Knoten: „Insel: Mesh der eigenen
  Domain 21_dias auf 2g Kanal 9 (-14 dBm, …), stelle Kanal von 1 auf 9
  (Standardkanal, ohne Festschreiben)“. Eine Minute später war das Gateway
  wieder da. 5 GHz blieb auf 36: Ein Band reicht.
- Ein erster Lauf ohne abgeschaltetes linkcheck endete nach 13 min mit
  einem Reboot („lost neighbours 4th: batinterfaces.mesh-vpn“). Auf einer
  echten Insel ist das der erwartete eine Reboot: linkcheck greift nur,
  wenn seit dem Boot Nachbarn oder ein Gateway gesehen wurden. Danach läuft
  die Wartezeit ab dem Boot ungestört.
- Fall b nur als Trockenlauf.

21.11.2026: 0.8/0.9 (island Fall b, LAN-Fälle der Matrix)
---------------------------------------------------------

- **Fall b auf einem WS-AP3825i** (26111912bro, 0.8 eingespielt) in
  `21_dias`, in Reichweite eines WLAN-Mesh von `10_wlf` (Kanal 9, starkes Signal).
  Wartezeiten nur auf dem Gerät auf 5/10 min gekürzt, VPN per `ifdown` aus,
  linkcheck als uci-Delta aus. VPN um 19:14 aus, Reboot nach 11 min, um
  19:29 in `10_wlf` mit je 2 Mesh-Nachbarn auf beiden Bändern und VPN.
  Kanäle 9/44 sind dort Standard, also nicht festgeschrieben. Im Flash
  keine Offline-SSID und kein abgeschaltetes linkcheck: Das Verwerfen der
  Deltas vor dem Wechsel greift. Der Mitschnitt des Syslogs blieb leer
  (busybox-`grep` ohne `--line-buffered`); belegt sind Zeiten und
  Endzustand.
- **A1 ohne VPN auf einem NWA50AX Pro** (26112107bro, 0.9 eingespielt) am
  LAN-Mesh eines Knotens in 18_nefuk: Nach `gluon-switch-domain 25_hvb` über das
  verschmolzene Mesh erreichbar, bei 90 s Laufzeit per `lan_switch` zurück
  nach 18_nefuk.
- **B1 ohne VPN, derselbe Knoten in `21_dias`** am Kabel von 18_nefuk:
  `bridge` meldet die Brücke und lässt sie stehen; der Knoten nutzt das
  Gateway und das öffentliche Präfix von 18_nefuk (Mischbetrieb).
- Beim Domainwechsel nahm der Knoten die Kanäle der neuen Domain, auch mit
  `preserve_channels=1` (8/auto wurde 9/48). Seit domainhelper 0.11 setzt
  `follow` dafür eine Marke, die neanderfunk-preserve-wifichannel ab Version 3
  auswertet; dann bleiben die Kanäle (siehe 22.11.).

22.11.2026: 0.11 (follow, bridge je Port)
-----------------------------------------

- **`follow` R1 auf dem NWA50AX Pro** (26112107bro, 0.11 und
  neanderfunk-preserve-wifichannel 3 eingespielt): per
  `gluon-switch-domain 21_dias` aus 18_nefuk geholt, dort Kanäle 8/auto per
  `channel` gesetzt (Band-Schlüssel 1). Kein eigenes VPN, am Kabel zwei
  Knoten mit VPN in 18_nefuk. `follow` meldet
  R1 bei 59 s Laufzeit; Wartezeit nur auf dem Gerät auf 5 min gekürzt. Nach
  dem Wechsel in 18_nefuk, Gateway da, **Kanäle 8/auto geblieben**, die
  Marke in sysconfig danach gelöscht. Vorher in 21_dias kurz Mischbetrieb: per
  SSH über das Präfix von 18_nefuk zeitweise nicht erreichbar.
- **`bridge` je Port auf dem M60** (DSA, `br-mesh_other` mit lan1 bis
  lan4, eigenes VPN), fremde Domain mit `test_domain=10_wlf` vorgetäuscht:
  Port `lan3` aus `brctl showmacs`, vier Regeln (`INPUT -i`, `OUTPUT -o`,
  `FORWARD -i`/`-o`), der Nachbar fiel aus `batctl n`, respondd über das
  getrennte Kabel antwortete weiter. Nach `uci revert` von `test_domain`
  stand der Nachbar in der eigenen Domain: Trennung nach 4 min 36 s
  aufgehoben, Nachbar wieder in `batctl n`.
- **Ohne Bridge auf dem TL-WR1043ND v2** (swconfig, AR8327) nur von Hand:
  `ifdown mesh_other_mesh` nimmt batman vom LAN, `eth1.1` behält die
  link-local-Adresse, die respondd-Abfrage über das Kabel geht, `ifup
  mesh_other` legt die Schnittstelle neu an; `swconfig dev switch0 get
  arl_table` nennt den Port des Nachbarn.

25.11.2026: WLAN-Scan (0.14 bis 0.16)
-------------------------------------

- **ath11k sieht aktiv nur den eigenen Kanal:** Mercusys MR80X v2
  (IPQ5018, Firmware `WLAN.HK.2.7.0.1-01744`) auf 2.4 GHz über `mesh0` wie
  über `client0`, auch mit `scan freq …` und `ap-force`: nur Netze des
  eigenen Kanals, solange auf dem Radio ein AP läuft. Auf einem Xiaomi
  AX3600 (ipq807x) nachgestellt. 0.14 schaltete dafür kurz die APs ab.
- **Passiv sieht derselbe Knoten alle Kanäle**, samt Mesh-Punkten auf
  anderen Kanälen. Daraus wurde 0.15 (alle Scans passiv, kein Abschalten
  mehr).
- **Ein Scan verpasst viel:** auf Testgeräten in 21_dias je 5 Scans auf 2.4 GHz,
  Anteil der Mesh-Punkte je Scan; die Tabelle steht im README des Pakets
  (Abschnitt „WLAN-Scan“). Daraus wurde 0.16 (drei Durchgänge).
- Auf MR90X und COVR-X1860 (26111912bro) ging der `locate`-Scan auf
  `mesh0`/`mesh1` ohne `ap-force` und dauerte etwa 5 s für beide Bänder.

22.12.2026: 0.17-3 (zwei Domains an einem Kabel)
------------------------------------------------

- **Simulation**, je 8 h: an einem Switch ein Knoten mit VPN aus jeder von
  zwei Domains und ein Knoten ohne VPN. Mit 0.17-2 wechselte der Knoten ohne
  VPN siebenmal die Domain, mit 0.17-3 nie, in drei Startreihenfolgen, bei
  spät dazugekommenem Knoten und nach einem Neustart des eigenen Nachbarn.
  Läuft auf dem eigenen Nachbarn noch 0.17-2, bleibt der Knoten ohne VPN ohne
  Netz, bis dieser neu startet; er pendelt aber nicht.
- **Trockenlauf auf einem D-Link M60** (DSA, fremde Domain mit `test_domain`
  vorgetäuscht): Getrennt würde nur der Port des fremden Nachbarn, die
  Nachbarn an den übrigen Ports werden richtig zugeordnet.
- Nicht getestet: eine echte Trennung und ein echter Wechsel in dieser Lage.

22.12.2026: 0.18 (mehrere Brücken)
----------------------------------

- **Simulation** mit dem echten Skript, ein Knoten mit VPN und vier DSA-Ports.
  Zwei fremde Nachbarn an zwei Ports: beide getrennt, der eigene an einem
  dritten Port bleibt. Ein zweiter kommt später dazu oder der getrennte wird
  umgesteckt: der neue Port wird im Lauf danach getrennt. Der erste ohne Uplink:
  bleibt, der zweite wird trotzdem getrennt. Zwei hinter demselben Port: eine
  Trennung. Wechselt einer der beiden Getrennten zu uns: nur seine Trennung
  fällt. Eigener Nachbar ohne VPN am selben Port, kein eigenes VPN, Trennen
  abgeschaltet: wie bisher keine Trennung.
- **Drei Knoten an einem Switch** (die Lage von 0.17-3), 8 h, zwei
  Reihenfolgen: weiterhin kein Domainwechsel.
- **Trockenlauf auf einem D-Link M60** mit zwei Nachbarn an zwei Ports und
  vorgetäuschter Domain: Der Port des Nachbarn mit VPN würde getrennt, der ohne
  bleibt. Ist einer der Ports als getrennt eingetragen, wird nur der andere
  bewertet.
- Nicht getestet: eine echte Trennung an zwei Ports.

23.12.2026: 0.18 im gebauten Image, echte Trennung
--------------------------------------------------

Drei x86-VMs mit 26122216bro, alle im Netz von 21_dias: A mit VPN und zwei
Mesh-Ports in einer Bridge (`eth0`, `eth2`), B und C mit VPN an je einem
davon. Die fremde Domain war vorgetäuscht: B und C meldeten per respondd eine
andere (`uci set gluon.core.domain=…` ohne commit, dann `gluon-respondd` neu
starten; auf B und C `micrond` und `neanderfunk-domainhelper` gestoppt). So
verbindet der Test keine zwei Produktivnetze, getrennt wird trotzdem echt.

- **Zwei fremde Nachbarn an zwei Ports** (18_nefuk und 22_dusukn): im selben
  Lauf beide erkannt, einen Durchgang später beide getrennt, je Port vier
  ebtables-Regeln. Alle drei behielten ihr Gateway über das eigene VPN, die
  Nachbarn fielen aus `batctl n`. Die Regeln überstanden `firewall reload`.
- **C steht wieder in 21_dias:** nach 288 s nur die Trennung an `eth2`
  aufgehoben, `eth0` blieb getrennt.
- **C in 21_dias ohne VPN, umgesteckt an das Kabel von B:** Trennung an
  `eth0` aufgehoben, C bekam wieder ein Gateway. Die Brücke zu B bleibt danach
  offen, Grund `eigene_am_lan`.
- **C fremd und ohne VPN, wieder allein an `eth2`:** B an `eth0` bei der
  nächsten Bewertung (alle 600 s) erneut getrennt. C bleibt verbunden, Grund
  `gegenseite_ohne_uplink`, und behielt sein Gateway über A.
- Nicht getestet: dasselbe auf einem DSA-Gerät.

26.12.2026: 0.18 auf Gluon 2026.1 (26122603bro)
-----------------------------------------------

x86-VMs mit je einem Mesh-Port (`enp0s3`). A läuft mit 2025.1, B und C mit
2026.1.

- **`bridge`, ein Port:** A und B mit VPN in 21_dias, A täuschte 18_nefuk vor
  (wie am 23.12.). B erkannte die Brücke und trennte 5 min 3 s später, mit
  eigenem Gateway über VPN. Als A wieder 21_dias meldete, hob B die Trennung
  von selbst auf.
- **`lan_switch`:** C ohne WAN in 25_hvb, am Kabel von A und B. C stand keine
  zwei Minuten nach dem Start in 21_dias, mit Gateway über das Kabel und den
  Präfixen der Domain.
- **`follow` R1:** C ohne VPN in 18_nefuk, am Kabel von A und B aus 21_dias.
  Beide Nachbarn erkannt, Regel R1 mit Ziel 21_dias. Vor Ablauf der Frist kein
  Wechsel, danach Neustart in 21_dias mit Gateway. Der Beginn der Lage war
  dafür zurückdatiert, die 60 min sind nicht in Echtzeit abgewartet.
- **HVB-Umzug über Locator und nodeplacer:** Ein vierter Knoten mit VPN in
  25_hvb, das Ziel 21_dias von Hand beim Locator eingetragen (VMs haben kein
  WLAN zur Ortung). Der stündliche Lauf nahm das signierte Manifest an, der
  Knoten startete neu und stand in 21_dias.
- **nodeplacer, eigenes Manifest auf B:** Abgewiesen wurden falsche Signatur,
  nachträglich geänderter Inhalt, abgelaufen, unbekannte Zieldomain und
  Tippfehler im Schlüsselwort. Ziel gleich eigener Domain: keine Aktion. Mit
  gültigem Manifest meldete der Trockenlauf den Wechsel.
- Nicht getestet auf 2026.1: `bridge` mit mehreren Ports, `follow` R2,
  `island`.
