Domainwechsel: Testmatrix
=========================

Übersicht, wann ein Knoten mit der Multi-Domain-Firmware von selbst Domain
oder Kanal wechselt, wer das auslöst und was davon getestet ist.

Stand: neanderfunk-domainhelper 0.18 (2026-12-22), nodeplacer 0.1-r3,
neanderfunk-preserve-wifichannel 4; Feldbeobachtung bis 2026-12-18, also vor
0.17-3. Die Testvermerke stammen von 0.11 (2026-11-22). Seitdem geändert:
Erkennung, Gegenprobe und Scan (0.12 bis 0.16, siehe
[Regeln](#regeln-die-für-alle-fälle-gelten)) und das Verhalten, wenn an einem
Kabel auch ein Nachbar der eigenen Domain hängt (0.17-3, siehe [B1](#b1)). Was seitdem im Feld wirklich
gewechselt hat, steht unter [Im Feld beobachtet](#im-feld-beobachtet). Die
Insel-Fälle B2 und B3 hängen vom Scan ab und sind mit 0.16 weder nachgetestet
noch im Feld vorgekommen (siehe [Zum Überdenken](#zum-überdenken)).

Hintergrund: [entwurf-automesh.md](entwurf-automesh.md) (Abschnitt 0 und
[Feature-Stand, Abschnitt 17](entwurf-automesh.md#17-feature-stand)),
[konzept-hvb-ortung.md](konzept-hvb-ortung.md). Nummern wie „#9“ sind
Zeilen der Feature-Tabelle in Abschnitt 17, keine GitHub-Issues.

Achsen
------

- **Ausgang:** A = Knoten steht in `25_hvb` (Domain mit Ortung,
  „Halteverbot“), B = Knoten steht in einer anderen Domain (Orts-, LVR-
  oder `21_dias`).
- **Attraktor:** wohin es ihn zieht. LAN-Mesh = Nachbar am Kabel
  (batman über `mesh_other`/`gluon_wired`), WLAN-Mesh = 802.11s-Mesh-Punkt
  einer Domain dieser Firmware (Mesh-ID aus `/lib/gluon/domains/*.json`).
- **Uplink:** Spalte „mit eigenem VPN“ = eigener VPN-Uplink, sieht ein
  Gateway. Spalte „ohne eigenes VPN“ = kein eigenes VPN; ob der Knoten
  dabei eine Insel ist (auch über Nachbarn kein Gateway, `batctl gwl`
  leer), steht in der Zelle.

Begriffe
--------

- **`island` Fall a:** Mesh-Punkt der eigenen Domain auf einem anderen
  Kanal (auch wenn das eigene Radio auf `auto` steht). Nur der Kanal
  wechselt, kein Reboot (A3, B3).
- **`island` Fall b:** Mesh-Punkt einer anderen Domain dieser Firmware.
  Domain und Kanal wechseln, dann Reboot (A2, B2).
- **E10, E11, E12:** Entscheidungen zur Ortung in
  [konzept-hvb-ortung.md](konzept-hvb-ortung.md), Abschnitt 6
  („Entscheidungen“). E10 = Grenze für den Genauigkeitsradius (5000 m, nur
  an der Außengrenze zu `21_dias`), E11 = wie viele Mesh-Partner einer
  Domain reichen (ein Mesh-Punkt ab -75 dBm oder zwei), E12 = „Wer darf
  gehen?“ (Abschnitt 4.4: nur Knoten mit eigenem VPN, keinen Knoten ohne
  VPN abschneiden).
- **Trockenlauf:** Ablauf mit `-n` durchgespielt, ohne echten Wechsel
  (etwa mit nachgestellter Scanliste).
- **DSA / swconfig:** Geräte mit DSA haben je LAN-Port ein eigenes Gerät in
  einer Bridge, `bridge` kann einen einzelnen Port trennen. Geräte mit
  swconfig (etwa Archer C7, TL-WR1043ND) haben alle LAN-Ports als ein
  Gerät, der Switch leitet in Hardware weiter; getrennt wird dort die ganze
  batman-Schnittstelle.

Matrix
------

Kurzfassung; Einzelheiten und Testvermerke unter
[Fälle im Einzelnen](#fälle-im-einzelnen).

| # | Ausgang | Attraktor | mit eigenem VPN | ohne eigenes VPN | Test (0.11) | im Feld bis 18.12. |
|---|---|---|---|---|---|---|
| [A1](#a1) | 25_hvb | LAN-Mesh einer anderen Domain | `locate` meldet, `lan_switch` sofort | keine Insel; `lan_switch` wie links | beide getestet | 2× `lan_switch` |
| [A2](#a2) | 25_hvb | WLAN-Mesh einer anderen Domain | `locate` → Mapserver (E11/E12) → nodeplacer, stündlich | Insel: `island` b nach 5 min | mit VPN getestet; Insel im Labor | 4× nodeplacer, 2× `island` |
| [A3](#a3) | 25_hvb | WLAN-Mesh von 25_hvb, anderer Kanal | nichts | Insel: `island` a nach 5 min | nicht eigens getestet (Ablauf wie B3) | – |
| [A4](#a4) | 25_hvb | keiner | `locate` → Mapserver oder Handeintrag | linkcheck, dann Offline-SSID | nicht getestet | – |
| [B1](#b1) | andere | LAN-Mesh einer anderen Domain | `bridge` trennt nach 80 s (swconfig: 200 s), wenn die Gegenseite einen Uplink hat | keine Insel; `follow` R1/R2 nach 60 min | mit VPN getestet; R1 getestet, R2 nicht | 9× `follow` R1, 2× R2 |
| [B1w](#b1w) | andere | LAN-Mesh einer anderen Domain mit VPN, eigenes Gateway nur über WLAN | – | keine Insel; `follow` R1 nach 60 min | nicht getestet | – |
| [B1x](#b1x) | andere | LAN-Mesh einer anderen Domain, Gegenseite auch ohne VPN, beide versorgt | – | nur Meldung | nicht getestet | – |
| [B1h](#b1h) | andere | LAN-Mesh zu einem Knoten in 25_hvb | `bridge` trennt nicht, HVB-Knoten kommt per `lan_switch` (A1) | wie links | nicht getestet | – |
| [B2](#b2) | andere | WLAN-Mesh einer anderen Domain | nichts | Insel: `island` b nach 600 min (+Versatz) | getestet (Wartezeiten verkürzt) | – |
| [B3](#b3) | andere | WLAN-Mesh der eigenen Domain, anderer Kanal (auch `auto`) | nichts | Insel: `island` a nach 60 min (+Versatz) | getestet | – |
| [B4](#b4) | andere | keiner | nichts | linkcheck, dann Offline-SSID | nicht getestet | – |
| [X](#x) | beide | Attraktor sendet selbst die Offline-SSID | – | kein Wechsel | Trockenlauf | – |

Fälle im Einzelnen
------------------

### A1

25_hvb, LAN-Mesh einer anderen Domain.

- **Mit eigenem VPN:** `bridge` erkennt den Nachbarn und startet `locate`,
  das meldet und schaltet per `lan_switch` sofort um (Reboot). Beim Boot
  meldet `locate` ohnehin. **Getestet** (M60, 85 s nach Boot).
- **Ohne eigenes VPN:** Ohne VXLAN verschmelzen die Wolken am Kabel, der
  Knoten sieht das Gateway der anderen Domain, ist also keine Insel.
  `lan_switch` wie oben, auch wenn die Meldung nicht ankommt.
  **Getestet** (NWA50AX Pro am Kabel von 18_nefuk: schaltete bei 90 s
  Laufzeit per `lan_switch` zurück nach 18_nefuk).

### A2

25_hvb, WLAN-Mesh einer anderen Domain.

- **Mit eigenem VPN:** `locate` meldet (Boot, dann täglich), der
  Mapserver entscheidet über E11 und E12, das Ergebnis kommt ins Manifest, nodeplacer
  schaltet beim stündlichen Lauf (Minute je Knoten verschieden). **Getestet** (M60, etwa
  50 min).
- **Ohne eigenes VPN (Insel):** Keine Meldung möglich. `island` Fall b nach
  5 min ohne Gateway (in 25_hvb ohne Versatz): Domain und Kanal, Reboot.
  Kanal wie bei [B2](#b2). *Getestet* als Trockenlauf und im Labor zweimal echt
  gewechselt (nach `21_dias`); im Feld zweimal vorgekommen (nach
  `48_rdvw`, siehe [Im Feld beobachtet](#im-feld-beobachtet)).

### A3

25_hvb, WLAN-Mesh von 25_hvb, anderer Kanal.

- **Mit eigenem VPN:** nichts (braucht kein Mesh).
- **Ohne eigenes VPN (Insel):** `island` Fall a nach 5 min: Kanal. Danach
  hängt er am HVB-Knoten mit VPN; zieht der um, folgt er über A2-Insel
  (nächster Wechsel frühestens nach 15 min). *Nicht eigens getestet,*
  derselbe Ablauf wie [B3](#b3) mit kürzerer Wartezeit.

### A4

25_hvb, kein Attraktor.

- **Mit eigenem VPN:** `locate` meldet, der Mapserver ortet über die
  WLAN-Umgebung (Genauigkeitsradius nach E10) oder per Handeintrag, sonst
  bleibt er. *Nicht getestet.*
- **Ohne eigenes VPN:** nichts; linkcheck startet einmal neu, danach
  Offline-SSID.

### B1

Andere Domain, LAN-Mesh einer anderen Domain.

- **Mit eigenem VPN:** `bridge` trennt im Lauf nach dem Erkennen (Frist
  80 s, bei 91 s Takt also im nächsten Durchgang),
  wenn die Gegenseite selbst einen Uplink hat (eigenes VPN oder ein Gateway
  ihrer Domain in `batctl gwl`); sonst nur Meldung (Banner, Syslog).
  - Mit DSA: nur den Port des fremden Nachbarn (ebtables verwirft dort
    batman-Frames), auch für die Weiterleitung zu den anderen Ports. Nicht,
    wenn hinter demselben Port (einfacher Switch) ein Nachbar der eigenen
    Domain ohne VPN hängt; taucht er erst später auf, wird wieder verbunden.
  - Mit swconfig: 2 min später (200 s) und nur, wenn am LAN kein Nachbar
    der eigenen Domain hängt, sonst nur Meldung mit Switch-Port. Getrennt
    wird per `ifdown` die ganze batman-Schnittstelle.
  - Mehrere fremde Nachbarn (seit 0.18): jeder für sich, auch wenn schon ein
    anderer Port getrennt ist oder der getrennte Knoten umgesteckt wird. Mit
    DSA muss der Uplink der Gegenseite hinter demselben Port liegen.
  - Wechselt der getrennte Nachbar per `follow` zu uns, wird wieder
    verbunden. Selbst kein Domainwechsel.

  **Getestet** mit vorgetäuschter Domain (`test_domain`) auf dem M60: nur
  `lan3` getrennt, nach Rücknahme wieder verbunden; swconfig nur von Hand.
  Zwei fremde Nachbarn an zwei Ports: mit drei VMs getrennt und wieder
  verbunden (23.12.2026).
- **Ohne eigenes VPN:** keine Insel, über das Kabel kommt das Gateway der
  anderen Domain. `follow` R1/R2 nach 60 min: Wechsel in die Domain, aus
  der das Netz über das Kabel kommt, WLAN-Kanäle bleiben (soweit
  `preserve_channels` steht). Kein Wechsel, solange am Kabel auch ein
  Nachbar der eigenen Domain mit VPN antwortet und aus der anderen Domain
  kein Gateway über ein Kabel kommt (seit 0.17-3; simuliert, nicht am Gerät
  getestet). Knoten, die nur per WLAN dahinter hängen,
  folgen (R2, oder `island` b ohne Wartezeit, wenn der Vordermann schon
  neu startet). **Getestet** (R1, NWA50AX Pro 21_dias am Kabel von
  18_nefuk, Wartezeit auf dem Gerät auf 5 min verkürzt: nach 18_nefuk,
  Kanäle 8/auto geblieben). R2 ist nicht eigens getestet, im Feld aber
  zweimal vorgekommen, jeweils mit Gegenprobe; Nachfolgen über WLAN ist
  *weder getestet noch beobachtet*.

### B1w

Andere Domain, ohne eigenes VPN; LAN-Mesh einer anderen Domain mit VPN,
eigenes Gateway nur über WLAN.

- **Ohne eigenes VPN:** keine Insel, aber LAN schlägt WLAN: `follow` R1
  nach 60 min wie B1. Die Gegenseite trennt das Kabel nach 80 s (B1):
  Für sie hat dieser Knoten einen Uplink, ein Gateway seiner Domain über
  WLAN. `follow` fragt trotzdem weiter per respondd (IPv6 geht durch,
  ebtables verwirft nur batman), nach dem Wechsel verbindet die Gegenseite
  wieder. Ist die Gegenseite ein swconfig-Gerät, hört ihr respondd an der
  per `ifdown` getrennten Schnittstelle nicht mehr; dann bleibt es beim
  Trennen (siehe [Zum Überdenken](#zum-überdenken)). *Nicht getestet.*

### B1x

Andere Domain, ohne eigenes VPN; LAN-Mesh einer anderen Domain, die
Gegenseite auch ohne VPN, beide sehen ein Gateway der eigenen Domain.

- **Ohne eigenes VPN:** Beide versorgt, niemand trennt, niemand wechselt:
  nur Meldung (`follow`, Syslog). *Nicht getestet.*

### B1h

Andere Domain, LAN-Mesh zu einem Knoten in 25_hvb.

- **Mit eigenem VPN:** `bridge` trennt nicht (0.9), der HVB-Knoten kommt
  per `lan_switch` herüber (A1). *Nicht getestet.*
- **Ohne eigenes VPN:** wie oben, der HVB-Knoten kommt herüber.

### B2

Andere Domain, WLAN-Mesh einer anderen Domain.

- **Mit eigenem VPN:** nichts: Verschiedene Mesh-IDs verbinden sich nie,
  gewollt.
- **Ohne eigenes VPN (Insel):** `island` Fall b nach 600 min (+Versatz):
  Laufzeit-Deltas verwerfen, `gluon-switch-domain --no-reboot`, Kanal,
  Reboot. Kanal: der des gefundenen Mesh-Punkts. Ist er der Standardkanal
  der neuen Domain, wird `preserve_channels_<band>=0` gesetzt (der Knoten
  folgt weiter der Domain), sonst `=1` (ein Update setzt ihn nicht
  zurück); der vorherige Wert spielt keine Rolle. **Getestet**
  (WS-AP3825i, 21_dias nach 10_wlf, Wartezeiten auf dem Gerät auf 5/10 min
  verkürzt: nach 11 min Reboot, danach je Band 2 Mesh-Nachbarn in
  10_wlf; keine Offline-SSID im Flash).

### B3

Andere Domain, WLAN-Mesh der eigenen Domain, anderer Kanal (auch `auto`).

- **Mit eigenem VPN:** nichts: Getrennte Kanäle sind gewollt.
- **Ohne eigenes VPN (Insel):** `island` Fall a nach 60 min (+Versatz):
  nur der Kanal, fest nur, wenn er nicht der Standardkanal ist.
  **Getestet** (M60, nach 63 min Kanal 1 auf 9, Gateway 1 min später).

### B4

Andere Domain, kein Attraktor.

- **Mit eigenem VPN:** nichts.
- **Ohne eigenes VPN:** nichts; linkcheck startet einmal neu, danach
  Offline-SSID.

### X

Beide Ausgänge; der Attraktor sendet selbst die Offline-SSID.

- **Ohne eigenes VPN:** kein Wechsel: Fällt das Internet für eine ganze
  Wolke aus, bleibt jeder, wo er ist. *Trockenlauf mit nachgestellter
  Scanliste.*

Regeln, die für alle Fälle gelten
---------------------------------

- **Nur Domains dieser Firmware.** Nachbar-Communities sind kein Ziel
  (Sperrliste vertagt, #16/#17).
- **Nie nach 25_hvb.** Weder `island` noch `bridge` ziehen einen Knoten in
  eine Domain mit Ortung.
- **Vorrang bei `island`:** eigene Domain vor fremder, dann das stärkste
  Signal; unter -80 dBm nie. Nur Bänder mit Mesh-Rolle, 5 GHz nicht im
  Outdoor-Modus. Die Zahl der Knoten einer Domain zählt bewusst nicht:
  Eine Insel braucht eine gute Verbindung, viele schwache helfen ihr
  nicht.[^b2]
- **Takt und Versatz:** `bridge`, `follow` und `island` laufen alle 91 s;
  `island` scannt höchstens alle 5 min; 0 bis 15 min Versatz je Knoten aus
  der MAC (nicht in 25_hvb).
- **Wartezeiten:** außerhalb von 25_hvb lang (60 min Kanal, 600 min
  Domain), keine hastigen Wechsel. In 25_hvb so bald wie möglich: 5 min
  ohne Gateway, ohne Versatz (Entscheidung 2026-11-22).
- **Nach einem Wechsel** durch `island` frühestens 6 h später der nächste,
  in 25_hvb nach 15 min.
- **Nachfolgen:** Hat `follow` seit mindestens 60 min eine Zieldomain,
  gelten für genau diese Domain weder die Wartezeit von Fall b noch die
  6-h-Sperre. So kommen Knoten, die nur per WLAN hinter einem
  Kabel-Knoten hängen, gleich hinterher.
- **Beginn der Wartezeit von `island`:** ab dem ersten Lauf ohne Gateway.
  Sie beginnt von vorn, sobald in einem Lauf wieder ein Gateway zu sehen
  ist, und mit jedem Reboot (die Marke liegt in `/tmp`).
- **Zusammen mit linkcheck:** Verliert ein Knoten den Uplink zur Laufzeit,
  startet linkcheck ihn einmal neu (etwa 20 bis 30 min); danach zählt die
  Wartezeit von `island` praktisch ab dem Boot.
- **autoupdater-wifi-fallback** (gut 3 h nach dem Boot ohne Gateway, dann
  stündlich) stört kaum: In 25_hvb und bei Fall a kommt `island` vorher,
  bei `follow` sieht der Knoten ein Gateway. Nur vor Fall b (600 min)
  läuft der Fallback zuerst (#22,
  [autoupdater-wifi-fallback.md](autoupdater-wifi-fallback.md)). Findet er
  nichts zu flashen, läuft die Wartezeit weiter; flasht er und startet neu,
  beginnt sie von vorn. Das geschieht höchstens einmal je neuer Firmware.
- **Scan (ab 0.15/0.16):** passiv, drei Runden je Radio, je BSSID der
  stärkste Pegel.[^scan]
- **Domain eines Nachbarn** (`bridge`, `follow`, `locate`): `domain_code`,
  sonst `site_code` ohne Präfix. Sackgassen-Knoten (`..._EOL`, 2021.1)
  zählen als ihre Domain (0.12). Ältere Codes aus der Git-Historie werden
  ihrer Domain zugeordnet (0.13); mehrdeutige wie `ffnef` ohne
  `domain_code` oder das alte `ffdus` (heute 12 und 13) bleiben unbekannt,
  und unbekannt löst nie etwas aus.
- **`follow` fragt** die Nachbarn an jedem Kabel per respondd (je 3 s),
  nur ohne eigenes VPN und außerhalb von 25_hvb.
- **Gegenprobe bei `follow` R2:** Vor dem Wechsel nennt der Supernode
  hinter dem gewählten Gateway per respondd seine Domain. Keine oder eine
  andere Antwort: kein Wechsel. Geprüft auf einem M60; Wechsel per R2 sind
  seitdem im Feld zweimal vorgekommen.
- **Letzter Wechsel** steht in sysconfig
  (`neanderfunk_domainhelper_last_switch`, auch bei nodeplacer) und geht
  per respondd nach außen; am Knoten zeigt ihn das Login (`nodestatus`). Die
  Statusseite zeigt ihn bewusst nicht, dort steht nur, was gerade läuft
  (anstehender `follow`, Domain-Brücke getrennt oder nicht, ohne Gateway
  seit … min). Format `<von> <nach> <wie>
  <Unix-Zeit> [<über>]`, etwa `21_dias 18_nefuk follow-R1 1795356000 br-mesh_other`
  (`<über>` seit 0.17; nodeplacer schreibt nur die ersten vier Felder).
- **Kein Hindernis:** Aktives LAN-Mesh oder weitere Knoten in der Wolke
  verhindern `island` nicht; maßgeblich ist nur „kein Gateway“.
- **WAN-Link sperrt nicht (#39 verworfen):** Auch ein VPN-Knoten mit
  WAN-Link und Adresse wechselt, wenn er kein Gateway sieht (gekündigter
  Anschluss, Router läuft weiter).
- **64-MB-Geräte:** `bridge`, `follow` und `island` laufen auch dort (#24).
- **Flash:** Domainwechsel schreiben in den Flash, als Ausnahme vom
  Grundsatz „Nur zur Laufzeit, kein `uci commit`“
  ([entwurf-automesh.md](entwurf-automesh.md), Abschnitt 3). Kanalwechsel
  über `channel` ebenfalls, aber nur die Kanaleinträge.

[^b2]: B2-Test: 10_wlf mit -17 dBm vor 18_nefuk mit zwölf Mesh-Punkten,
    der beste bei -43 dBm.

[^scan]: Aktiv sah ath11k (MR80X v2) bei laufendem AP nur den eigenen
    Kanal; ein einzelner passiver Scan verpasst je nach Chip bis zur Hälfte
    der Mesh-Punkte. Der Scan mit kurz abgeschaltetem AP (0.14) ist wieder
    weg.

Zum Überdenken
--------------

- **Nach Rückkehr des Uplinks** bleibt ein festgeschriebener Kanal stehen;
  zurückstellen nur von Hand.
- **B1w mit swconfig-Gegenseite:** Ihr respondd hört an der getrennten
  Schnittstelle nicht mehr, `follow` bekommt keine Antwort und wechselt
  nie. Die Trennung hält bis zum nächsten Reboot der Gegenseite; danach
  trennt sie nach etwa 280 s wieder (Frist 200 s bei swconfig, Trennung im
  dritten 91-s-Durchgang), und die 60 min von `follow` beginnen
  jedes Mal von vorn (über WLAN ist ein eigenes Gateway zu sehen). Das
  Kabel bleibt damit faktisch dauerhaft tot.
- **Beide Domains mit einem Knoten ohne VPN am selben Switch-Port:** Seit
  0.17-3 trennt dann keine Seite, beide Domains bleiben verbunden, und es
  wird gemeldet. Vorher trennten beide, und die Knoten ohne VPN waren
  offline. Abhilfe: die beiden Domains an getrennte Ports oder Switches.
- **Nachtest mit 0.16:** Die Insel-Fälle A2, A3, B2 und B3 hängen vom Scan
  ab, der seit 0.15/0.16 passiv läuft; die Testvermerke stammen von 0.11.
  A2 ist im Feld vorgekommen (nodeplacer und `island`), A3, B2 und B3
  nicht.
- **Zeit des letzten Wechsels vor NTP:** `dh_last_switch` schreibt
  `date +%s`. Wechselt ein Knoten, bevor seine Uhr gestellt ist, steht dort
  die Ersatzzeit des Systems, bei den MR80X und M60 der 2024-03-20 (etwa
  `1710947605`). Das betrifft alle vier `island`-Wechsel (zwei im Labor,
  zwei im Feld; `island` wechselt nur ohne Gateway, also ohne NTP) und
  einen `lan_switch` im Feld etwa 90 s nach dem Boot, bevor NTP die Uhr
  gestellt hatte. Von- und Nach-Domain stimmen, nur der Zeitstempel nicht. Die
  falsche Zeit zeigt also: beim Wechsel keine Verbindung zum Supernode. Bei `follow` und nodeplacer kam
  sie nicht vor.

Im Feld beobachtet
------------------

Letzter Wechsel je Knoten, wie ihn respondd meldet
(`statistics.neanderfunk.domainhelper.last_switch`), Stand 2026-12-18.
Ein Knoten, der mehrmals gewechselt hat, zählt nur mit seinem letzten
Wechsel. 21 Knoten haben einen Eintrag, 2 davon sind Laborgeräte. Die
drei Wechsel nach `48_rdvw` stammen aus einem Feldtest; sie zählen als Feld.

| Auslöser | Fall | von → nach | Feld | Labor |
|---|---|---|---|---|
| `follow` R1 | B1 ohne VPN | `12_dusuk`, `06_han`, `13_dusfl` → `22_dusukn` | 8 | |
| `follow` R1 | B1 ohne VPN | `21_dias` → `18_nefuk` | 1 | |
| `follow` R2 | B1 ohne VPN | `21_dias` → `23_dusuks`, `13_dusfl` → `21_dias` | 2 | |
| nodeplacer | A2 mit VPN | `25_hvb` → `42_siwil`, `05_mon`, `01_vel` | 4 | |
| `lan_switch` | A1 | `25_hvb` → `01_vel`, `48_rdvw` | 2 | |
| `island` | A2 ohne VPN | `25_hvb` → `48_rdvw` (Feld), `21_dias` (Labor) | 2 | 2 |

Nicht vorgekommen sind `island` außerhalb von 25_hvb
(B2, B3) und das Trennen per `bridge` mit anschließendem Wechsel der
Gegenseite (B1 mit VPN); `bridge` hinterlässt keinen Eintrag, weil es
selbst nicht wechselt.

Entschieden am 2026-11-22
-------------------------

- **#9 (`follow`):** Knoten ohne VPN folgen der Domain, aus der ihr Netz
  über das Kabel kommt, nach 60 min. LAN-Mesh schlägt WLAN-Mesh (B1w). Keine
  Grenze „einmal je Tag“: Nach dem Wechsel sieht der Knoten ein Gateway der
  eigenen Domain.
  **Ergänzt am 2026-12-22:** Pendeln war doch möglich, wenn an einem Kabel zwei
  Knoten mit VPN aus verschiedenen Domains und einer ohne hängen: Beide
  trennten, der dritte wechselte in der Simulation stündlich. Seit 0.17-3
  trennt der Knoten seiner eigenen Domain nicht mehr, und `follow` wechselt in
  dieser Lage nicht.
- **B1 mit VPN, Gegenseite ohne Uplink:** Die Brücke bleibt stehen, die
  Gegenseite wechselt per `follow` herüber.
- **Kanäle beim Domainwechsel:** Über das LAN-Mesh (`follow`) bleiben die
  WLAN-Kanäle, soweit `preserve_channels` oder `preserve_channels_<band>`
  steht (neanderfunk-preserve-wifichannel 3, Marke in sysconfig). Seit
  Version 4 zählt auch der Umstieg von Single- auf Multi-Domain-Firmware in
  dieselbe Domain nicht als Wechsel: Geplante Kanäle bleiben. Über
  WLAN-Mesh (`island` b, auch aus 25_hvb) wie in B2. Aus 25_hvb per
  `lan_switch` oder nodeplacer die Standardkanäle der neuen Domain.
- **Ohne Port-Isolation** (swconfig): siehe B1, länger warten, nicht gegen
  eigene Nachbarn trennen.
- **B1x:** nur melden, alle sind versorgt.
