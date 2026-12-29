neanderfunk-domainhelper
========================

Hält Knoten in der Domain, aus der ihr Netz kommt, und holt sie aus dem
Halteverbot (`25_hvb`). Nötig, weil wir ohne VXLAN fahren
(`mesh.vxlan = false`): Am Kabel verschmelzen sonst die batman-Wolken zweier
Domains, und Knoten ohne eigenes VPN hingen dauerhaft im Netz einer fremden
Domain. Vier Teile, alle in Shell:

| Teil | Wofür | Wann | Was es tut |
| --- | --- | --- | --- |
| [bridge](#bridge) | Domain-Brücke am Kabel (LAN-Mesh zu einer anderen Domain) | alle 91 s, in jeder Domain | trennt bis zum Reboot, nur mit eigenem VPN |
| [follow](#follow) | Knoten ohne eigenes VPN hängt am Netz einer anderen Domain | alle 91 s, nach 60 min am Stück | wechselt in diese Domain, WLAN-Kanäle bleiben |
| [island](#island) | Insel: kein Gateway in Sicht | alle 91 s, Scan höchstens alle 5 min | nach 60 min Kanal, nach 600 min Domain eines WLAN-Mesh in Reichweite (in `25_hvb` nach 5 min) |
| [locate](#locate) | Ortung im Halteverbot | nach dem Start, dann täglich; nur in `25_hvb` | meldet WLANs und Nachbarn an den Locator; am Kabel einer anderen Domain wechselt es selbst (`lan_switch`) |

![Drei Lagen: Verbindet ein Kabel zwei Knoten mit eigenem VPN aus verschiedenen Domains, trennt bridge das Mesh am Kabel. Hängt ein Knoten ohne eigenes VPN am Kabel einer anderen Domain, wechselt follow ihn nach 60 Minuten dorthin. Sieht ein Knoten kein Gateway, stellt island ihn auf ein Mesh in Reichweite ein.](docs/bilder/drei-lagen.svg)

Weiterlesen:

- Wann welcher Teil Domain oder Kanal wechselt, je Fall (mit oder ohne
  VPN, Kabel oder WLAN, Insel): [docs/matrix-domainwechsel.md](../docs/matrix-domainwechsel.md)
- Was der Locator mit einer Meldung macht: [docs/konzept-hvb-ortung.md](../docs/konzept-hvb-ortung.md)
- Was wann geprüft wurde: [docs/domainhelper-testprotokoll.md](../docs/domainhelper-testprotokoll.md)

Zusammenspiel mit anderen Paketen:

| Paket | Rolle |
| --- | --- |
| neanderfunk-nodeplacer | stündlich Domain aus dem Manifest des Locators (Wechsel nach einer Ortung) |
| neanderfunk-preserve-wifichannel (ab 3) | behält bei `follow` die WLAN-Kanäle |
| neanderfunk-banner (ab 5) | Befehl `channel`, mit dem `island` den Kanal speichert; Login-Banner |
| neanderfunk-respondd | meldet den Zustand an die Karte (`statistics.neanderfunk.domainhelper`) |
| neanderfunk-linkcheck | startet eine Wolke ohne Gateway neu (`no_gateway`) |

Bedienung
---------

### Befehle

`domainhelper` ist ein Kurzname für `neanderfunk-domainhelper`. Mit `-n`
ändert kein Teil etwas, Wartezeiten werden übergangen:

```sh
domainhelper bridge -n   # Brücken am Kabel, was getrennt würde
domainhelper follow -n   # Gateways, fremde Nachbarn am Kabel, ob gewechselt würde
domainhelper island -n   # scannen, je Mesh-Punkt: Kandidat oder warum nicht
domainhelper locate -n   # scannen, Meldung als JSON ausgeben, nichts senden
```

Nur für `locate`:

```sh
domainhelper locate                 # jetzt scannen und melden
domainhelper locate -u URL          # an diese URL melden, auch ohne Ortung in der Domain (schaltet nie um)
domainhelper locate -n -a 25_hvb    # Trockenlauf, als stünde der Knoten mit Ortung in 25_hvb
```

### Was gerade läuft

- **Syslog:** `logread | grep neanderfunk-domainhelper`, jede Entscheidung
  mit Grund.
- **Login-Banner** (`nodestatus`): eine Zeile je laufendem Teil aus
  `/tmp/neanderfunk-domainhelper.banner*`, dazu der letzte Domainwechsel
  („gewechselt …“).
- **Statusseite:** eine Zeile „Domain-Helfer“ (englisch „Domain helper“), nur
  solange etwas läuft.
- **respondd/Karte:** `statistics.neanderfunk.domainhelper` mit `bridge`,
  `follow`, `island` und `last_switch`; Felder in
  [neanderfunk-respondd/README.md](../neanderfunk-respondd/README.md).
- **Letzter Wechsel:**
  `/lib/gluon/core/sysconfig/neanderfunk_domainhelper_last_switch` (von,
  nach, wie, Unix-Zeit, Schnittstelle). Übersteht Reboot und sysupgrade.
  Eine falsche Zeit (vor NTP) heißt: beim Wechsel keine Verbindung zum
  Supernode; bei `island` ist das der Normalfall.

### Abschalten

```sh
uci set neanderfunk-domainhelper.bridge.cut=0 ; uci commit neanderfunk-domainhelper       # bridge: nur noch melden
uci set neanderfunk-domainhelper.follow.enabled=0 ; uci commit neanderfunk-domainhelper   # follow aus
uci set neanderfunk-domainhelper.island.enabled=0 ; uci commit neanderfunk-domainhelper   # island aus
```

`locate` schaltet die Domain-Datei ein und aus, siehe [locate](#locate).

### Testhilfe

`uci set neanderfunk-domainhelper.bridge.test_domain=<d>` (ohne commit)
lässt `bridge` so tun, als stünde der Knoten in `<d>`. So lässt sich das
Trennen gegen Nachbarn der eigenen Domain prüfen, ohne eine fremde Domain
anzuschließen. Zurück mit `uci revert neanderfunk-domainhelper`.

Ablauf
------

`/etc/init.d/neanderfunk-domainhelper` startet zwei procd-Instanzen:

- **Schleife** `bridge-loop.sh`: 30 s nach dem Start der erste Durchgang,
  dann alle 91 s nacheinander `bridge`, `follow`, `island`. 91 s statt
  einer vollen Minute aus micron.d, damit die Läufe nicht immer auf
  denselben Sekundenpunkt fallen und zwei Knoten an derselben Brücke nicht
  im Gleichschritt prüfen. procd startet die Schleife neu, falls sie endet.
- **Startmeldung** `locate.sh boot`, siehe [locate](#locate).

Dazu stündlich zur Minute 9 `locate.sh cron` aus micron.d. Ohne Ortung in
der Domain endet es nach einem `jsonfilter`.

`follow` und `island` Fall b verwerfen vor dem Domainwechsel alle
Laufzeit-Deltas: Sonst schriebe das pauschale `uci commit` beim Wechsel
etwa die Offline-SSID in den Flash.

bridge
------

Steckt am LAN-Mesh ein Knoten einer
anderen Domain, verschmelzen beide batman-Wolken sofort (Domain-Brücke).
`bridge` erkennt das und trennt, wo es niemanden vom Netz abschneidet.
Fall A aus [docs/entwurf-automesh.md](../docs/entwurf-automesh.md).

**Erkennen.** Die Nachbarn an allen batman-Interfaces außer `mesh-vpn`
und `meshN` werden per respondd nach ihrer Domain gefragt, neue sofort,
bekannte alle 15 min. Fremd ist ein Nachbar nur auf positiven Beleg: Er
nennt eine Domain, die in dieser Firmware steht und nicht die eigene ist
(wie die Domain erkannt wird: [LAN-Nachbarn](#lan-nachbarn-und-ihre-domain)).
Unbekannte Codes, etwa von Nachbar-Communities, lösen nichts aus. Wer per
respondd antwortet, aber kein batman-Nachbar ist, zählt nicht: Den hat die
Gegenseite schon getrennt, es gibt nichts mehr zu trennen. Ohne
LAN-Mesh-Nachbarn endet der Lauf nach `batctl n`.

**Trennen** im nächsten Durchgang, nach frischer Nachfrage, nur wenn alles
zutrifft:

1. Trennen ist nicht abgeschaltet (`bridge.cut`).
2. Der Knoten hat eigenes VPN und behält damit seinen Uplink. Ohne VPN
   trennt er nie, dafür wechselt er per [follow](#follow).
3. Die Gegenseite hat einen eigenen Uplink: Der fremde Nachbar erreicht
   sein Gateway direkt (`gateway_nexthop` gleich `gateway` in seiner
   statistics, das geht nur über einen eigenen Tunnel), oder in
   `batctl gwl` steht ein Gateway seiner Domain (Originator
   `02:ca:ff:ee:<NN>:..`) über dieses Kabel. Mit DSA zählt nur, was hinter
   demselben Port steht, denn getrennt wird der Port auch von den anderen.
4. Nur ohne Bridge (swconfig, etwa Archer C7, TL-WR1043ND): 2 min später,
   damit eine Gegenseite mit DSA zuerst ihren Port trennt, und nur, wenn
   am LAN kein Nachbar der eigenen Domain hängt. Der Switch leitet in
   Hardware weiter; Trennen kappte nur unsere eigenen Links, die fremden
   Knoten blieben über unseren Switch mit den eigenen verbunden.
5. Mit Bridge (DSA): Hinter demselben Port hängt kein Nachbar der eigenen
   Domain ohne eigenes VPN (etwa an einem einfachen Switch). Trennen nähme
   ihm das Netz. Antwortet er nicht auf die Frage nach seiner statistics,
   gilt er als ohne VPN: im Zweifel wird nicht getrennt. Die Gegenseite trennt ihren Port trotzdem, wenn bei ihr
   nichts dagegen spricht.

Sonst bleibt die Brücke stehen und wird gemeldet. Ohne Bridge nennt die
Meldung den Switch-Port aus `swconfig … get arl_table`, sofern der Switch die
MAC kennt.

**Wie getrennt wird**, nur zur Laufzeit, kein uci commit:

| Hardif | Trennung | Wirkung |
| --- | --- | --- |
| Bridge (`br-mesh_other`, `br-wan` bei Mesh-on-WAN; mit DSA ist jeder Port ein Gerät) | ebtables verwirft batman-Frames (0x4305) an genau dem Port des fremden Nachbarn (`/sys/class/net/<bridge>/brforward`), für uns (`INPUT -i`, `OUTPUT -o`) und für die Weiterleitung (`FORWARD -i`/`-o`) | Nachbarn der eigenen Domain an anderen Ports bleiben dran. Port nicht zu finden: die ganze Bridge für uns, sofern kein eigener Nachbar ohne VPN daran hängt (`--logical-in`/`--logical-out`) |
| einzelnes Gerät (etwa `eth1.1`) | `ifdown mesh_other_mesh` (nur die batman-Schnittstelle) | Gerät und link-local-Adresse bleiben, der Nachbar ist weiter per respondd erreichbar; unser respondd hört dort nicht mehr |

Die Nachbarn fallen nach etwa 200 s aus `batctl n`. Jeder Lauf prüft, ob
die Trennung noch greift (ein Neuladen der Firewall löscht die Regeln),
und setzt sie neu.

**Getrennt bis zum Reboot.** Wieder verbunden wird nur in zwei Fällen: Der
getrennte Nachbar steht inzwischen selbst in unserer Domain (per `follow`
herübergewechselt), oder, nur mit Bridge, hinter der Trennung taucht ein
Nachbar der eigenen Domain ohne eigenes VPN auf. Gefragt wird alle 270 s über
das getrennte Kabel.
Ohne Bridge legt `ifup mesh_other` die Schnittstelle neu an. Fällt nach
dem Trennen ein VPN weg und steht die Wolke ohne Gateway da, startet
linkcheck (`no_gateway`) den Knoten neu, dann beginnt die Prüfung von
vorn. Nach jedem Reboot hängen die Domains etwa 2 bis 3 min zusammen,
bis wieder getrennt ist.

**Mehrere Brücken:** Jeder fremde Nachbar wird für sich bewertet. Hängen an
zwei Ports fremde Knoten, kommt später einer dazu oder wird ein getrennter
Knoten auf einen anderen Port umgesteckt, wird jeder dieser Ports getrennt.
Bleibt eine Brücke stehen, etwa weil die Gegenseite dort keinen Uplink hat,
hält das die anderen nicht auf. Das Login-Banner zeigt eine Zeile je Brücke
oder Trennung, respondd nur eine: die erste noch offene Brücke, sonst die
jüngste Trennung. Der Zustand liegt unter
`/tmp/neanderfunk-domainhelper.bridge/` in `seen` (offen), `cuts` (getrennt)
und `state` (die Zeile für respondd).

**Beide Seiten** trennen, wenn beide die Bedingungen erfüllen, ohne
Absprache: Eine Seite allein reicht, beide schaden nicht. Läuft auf der
Gegenseite eine Firmware ohne `bridge`, trennt nur unsere.

**Domain mit Ortung** (`25_hvb`): Dort trennt `bridge` nicht, sondern
startet einmal `locate`, das in die Domain des Nachbarn umschaltet.
Umgekehrt zählt ein Nachbar aus `25_hvb` nicht als fremd: Er kommt per
`lan_switch` von selbst herüber, eine Trennung hielte ihn bis zum
Reboot ab.

follow
------

Knoten **ohne eigenes VPN** folgen der Domain, aus der ihr Netz kommt.
Ohne VXLAN nutzt ein solcher Knoten am Kabel einer anderen Domain deren
Gateways und Präfix und bliebe sonst dauerhaft im Mischbetrieb. Läuft
außerhalb von `25_hvb` (dort schaltet `locate`). Zwei Regeln, beide erst
nach **60 min** am Stück:

- **R1 Kabel:** Ein Nachbar am Kabel steht in einer fremden Domain D und
  hat dort eigenes VPN (in seiner statistics ist das Gateway sein eigener
  Nexthop), und ein Gateway der eigenen Domain kommt höchstens über WLAN.
  Dann nach D, auch wenn über WLAN ein eigenes Gateway da ist: LAN-Mesh
  schlägt WLAN-Mesh.
  - *Wie gefragt wird:* per respondd direkt an jedem Kabel. Trennt der
    Nachbar per `bridge`, verwirft das nur batman, IPv6 geht durch. Direkt
    vor dem Wechsel wird noch einmal gefragt, damit der Knoten sich nicht
    selbst auf eine Insel schiebt.
  - *Ausnahme, Nachbar ohne Bridge:* Trennt er per `ifdown`, hört sein
    respondd am Kabel nicht mehr, R1 greift nicht.
  - *Ausnahme, auch ein eigener Nachbar mit VPN am Kabel:* Kommt aus D kein
    Gateway über ein Kabel, haben beide Seiten getrennt. Nach dem Wechsel
    sähe es umgekehrt genauso aus, der Knoten wechselte stündlich hin und
    her. Er bleibt, sein eigener Nachbar hebt die Trennung auf (siehe
    [bridge](#bridge)). Hat der eigene Nachbar ohne Bridge getrennt
    (`ifdown`), ist er am Kabel nicht zu sehen; dann gilt R1, und der Knoten
    wechselt nach D. Dort nimmt ihn der Nachbar aus D wieder auf.
- **R2 nur fremde Gateways:** In `batctl gwl` stehen nur Gateways einer
  fremden Domain D. Das betrifft Knoten, die per WLAN hinter einem
  R1-Knoten hängen. Gegenprobe vor dem Wechsel: Der Supernode hinter dem
  gewählten Gateway muss per respondd selbst D nennen, sonst kein
  Wechsel.

**Wechsel:** Marke
`/lib/gluon/core/sysconfig/neanderfunk_preserve_wifichannel_keep`, dann
`gluon-switch-domain D` mit Reboot. Die WLAN-Kanäle bleiben, soweit
`preserve_channels` oder `preserve_channels_<band>` gesetzt ist: Die
WLAN-Nachbarn wechseln mit und finden sich auf denselben Kanälen wieder.

**Nichts tut follow**

- mit eigenem VPN (dort trennt `bridge`);
- wenn ein Gateway der eigenen Domain über ein Kabel kommt (LAN gegen
  LAN);
- in eine Domain mit Ortung, in eine Domain außerhalb dieser Firmware oder
  wenn mehrere fremde Domains in Frage kommen;
- wenn auch der Nachbar kein VPN hat und wir ein eigenes Gateway sehen:
  Beide sind versorgt, das wird nur gemeldet.

**Nachfolgen über island:** Ist zwischendurch gar kein Gateway zu sehen,
etwa weil der Kabel-Knoten vor uns gewechselt hat und neu startet, bleibt
der Zeitpunkt stehen, seit dem die Lage gilt. Ist er älter als 60 min,
wechselt `island` Fall b ohne Wartezeit und ohne 6-h-Sperre in genau diese
Domain. Zurückgesetzt wird er nur durch ein Gateway der eigenen Domain,
eigenes VPN oder eine andere Zieldomain.

island
------

Steht längere Zeit kein Gateway in `batctl gwl`, sucht der Knoten per
Scan ein WLAN-Mesh einer Domain dieser Firmware (Mesh-IDs aus
`/lib/gluon/domains/*.json`) und stellt sich darauf ein.

| Fall | Gefunden | Was passiert | Wartezeit | in `25_hvb` |
| --- | --- | --- | --- | --- |
| a | Mesh der eigenen Domain auf einem anderen Kanal (auch wenn das eigene Radio auf `auto` steht) | Radio dieses Bands auf diesen Kanal | 60 min + Versatz | 5 min |
| b | Mesh einer anderen Domain | `gluon-switch-domain --no-reboot`, dann der Kanal, dann Reboot | 600 min + Versatz | 5 min |

- **Versatz:** je Knoten 0 bis 15 min aus der MAC. Fällt eine Wolke
  gemeinsam aus, wechselt einer zuerst; die anderen sehen danach über das
  LAN-Mesh wieder ein Gateway. In `25_hvb` ohne Versatz.
- **Sperre:** nach einem Wechsel frühestens nach 6 h der nächste (in
  `25_hvb` nach 15 min), damit ein Mesh, das nicht ans Netz führt, nicht
  stündlich den Kanal kippt.
- **Wahl:** Eigene Domain geht vor fremder, dann das stärkste Signal.
  Ein Band reicht.
- **Wartezeit:** beginnt beim ersten Lauf ohne Gateway und von vorn,
  sobald in einem Lauf wieder ein Gateway zu sehen ist. Ein aktives
  LAN-Mesh oder weitere Knoten in der Wolke halten nichts auf, maßgeblich
  ist nur: kein Gateway.

**Nicht gewechselt wird**

- zu Mesh-Punkten unter -80 dBm;
- zu einem Mesh-Punkt, dessen Knoten selbst offline ist: Ein AP auf
  derselben Frequenz mit verwandter BSSID sendet die Offline-SSID
  (`ssid_changer.prefix`, bei uns `FF_Offline_`). Verwandt heißt: bis auf
  die unteren 3 Bit des letzten Bytes oder die Bits 0x0e des ersten Bytes
  gleich (beides kommt vor, je nach Treiber). Fällt das Internet für alle
  aus, bleibt so jeder, wo er ist;
- auf einem Band ohne Mesh-Rolle (`gluon.band_<band>.role`): Dort ist das
  Mesh bewusst aus;
- auf 5 GHz im Outdoor-Modus (dort wählt Gluon den Kanal);
- in eine Domain mit Ortung (`25_hvb`).

**Kanal dauerhaft:** über den Befehl `channel` (neanderfunk-banner), der
ohne das uci-Delta speichert und nur das Radio neu startet
(`wifi up <radio>`). Ist der neue Kanal der Standardkanal der (neuen)
Domain, mit `--no-keep` (`preserve_channels_<band>=0`, das Band folgt
wieder der Domain), sonst mit `preserve_channels_<band>=1`, damit ein
Update ihn nicht zurücksetzt. Der Kanal hält auch über den Weekly Reboot;
zurückstellen, wenn der eigentliche Uplink wieder steht, muss man von
Hand. In Fall b kommt der Kanal nach dem Domainwechsel, weil
neanderfunk-preserve-wifichannel beim Wechsel einmal die Kanäle der neuen
Domain einträgt.

**Mit linkcheck:** Fällt der Uplink zur Laufzeit weg, startet linkcheck
den Knoten nach etwa 20 bis 30 min einmal neu. Danach hat er seit dem Boot
weder Nachbarn verloren noch ein Gateway gesehen, linkcheck hält still,
und die Wartezeit von `island` zählt praktisch ab dem Boot.

locate
------

Locator und Abschleppdienst für die Halteverbots-Domain `25_hvb`: Der
Knoten meldet, was er an WLANs und Nachbarn sieht, an den Locator
(`locator.ffnef.de`). Der ordnet ihn einer Domain zu und trägt ihn ins
Manifest ein, das neanderfunk-nodeplacer abholt. Hängt der Knoten am Kabel
an genau einer anderen Domain, schaltet er ohne Locator selbst dorthin um.

### Einschalten

Nur über die Domain-Datei, nicht über die site.conf (`check_site.lua`
erlaubt den Schlüssel nur `in_domain`):

```lua
neanderfunk_domainhelper = {
  locator = {
    urls = {
      'https://locator.ffnef.de/hvb/locate',
      'http://locator.ffnef.de/hvb/locate',
    },
  },
},
```

Bei uns steht das nur in `25_hvb`. In jeder anderen Domain fehlt der
Schlüssel, dann tut `locate` nichts. Nach einer Verschiebung ist die Ortung
damit von selbst aus. Im Code steht keine Domain.

### Wann

- **Nach dem Start:** `locate.sh boot` wartet 60 s, dann bis batman einen
  Nachbarn hat, höchstens bis 600 s Uptime, und meldet einmal. Die
  LAN-Mesh-Prüfung braucht kein Internet.
- **Täglich:** `locate.sh cron` meldet, wenn die letzte Meldung 24 h her
  ist (nach einem Fehlschlag 6 h), gemessen in Uptime
  (`/tmp/neanderfunk-domainhelper-locate.stamp`). Je Knoten fest 0 bis
  49 min nach Minute 9 (letztes Byte der primären MAC).
- Nicht im Setup-Mode, nie zwei Läufe gleichzeitig (Sperre in `/tmp`).

### Was gemeldet wird

| Feld | Inhalt |
| --- | --- |
| WLANs | höchstens 50, die stärksten zuerst; je BSSID einmal mit dem stärksten Pegel; eigene Interfaces und SSIDs auf `_nomap` fallen weg. Mesh-Punkte (802.11s) mit `mesh_id`, daran erkennt der Locator die Domain |
| `uplink` | eigenes VPN (batman-Nachbar auf `mesh-vpn`), über welches Interface das Gateway läuft (`batctl gwl`), batman-Nachbarn je Art. Ohne eigenes VPN wird ein Knoten nicht verschoben |
| `lan_mesh` | Nachbarn am Kabel mit Domain; wer nicht antwortet, nur mit MAC. Gefragt wird wiederholt, höchstens 60 s |
| Exit-IPv4 | von `ipv4.icanhazip.com` bzw. `checkip.amazonaws.com`, wie `nodestatus`; fehlt ohne IPv4-Uplink |
| Koordinaten | aus `gluon-node-info`, falls eingetragen, auch unveröffentlicht |

Format und Auswertung: [docs/konzept-hvb-ortung.md](../docs/konzept-hvb-ortung.md),
Abschnitte 4.2 und 4.3.

### Umschalten (`lan_switch`)

Hängen am Kabel Nachbarn genau einer anderen Domain, die im Image steht,
meldet `locate` das als `lan_switch` und ruft danach
`gluon-switch-domain` auf (Reboot), auch wenn die Meldung nicht ankam.
Mehrere fremde Domains oder eine, die das Image nicht kennt: kein
Umschalten. Das gilt mit und ohne VPN. Mit `-n` schaltet `locate` nie um.

### Senden

Zuerst `https`, wenn `libustream-ssl` da ist, sonst `http`. User-Agent
`neanderfunk-domainhelper/<version>`. Angenommen wird jede 2xx-Antwort
(`uclient-fetch` zählt nur 200 als Erfolg und meldet etwa 202 als Fehler
mit rc 8); den Inhalt wertet das Skript nicht aus.

Technik
-------

### WLAN-Scan

`island` und `locate` scannen gleich (`dh_scan` in `lib.sh`), ebenso
`offlinescan` und `channel` aus neanderfunk-banner (`neanderfunk.wifiscan`).

- **Je Band ein Interface:** zuerst ein Mesh-Punkt, dann eine Station,
  zuletzt ein AP (nur der mit `ap-force`). Interfaces ohne Kanal (ein
  Mesh-Punkt kann etwa einem DFS-Kanal nicht beitreten) zählen nicht mit. Bis
  zum 27.12.2026 galten sie als 2.4 GHz, und der Scan fand dann gar nichts
  (FRITZ!Box 4040: 0 statt 60 Netze). Test: `sh tests/scan_targets.sh`.
- **Passiv** (`iw dev <if> scan passive`): ath11k verlässt bei einem
  aktiven Scan seinen Kanal nicht, solange auf dem Radio ein AP läuft
  (MR80X v2, AX3600), passiv sieht er alle Kanäle. Mesh-Punkte und APs
  senden Beacons, passiv fehlt also nichts, was hier gesucht wird.
  `lowpri` lehnt ath11k ab (-95), deshalb ohne. MT7986 meldet zeitweise
  -105, dann einmal nach 3 s wiederholen. Kommt passiv gar nichts, zuletzt
  aktiv.
- **Drei Durchgänge je Interface** (`DH_SCAN_ROUNDS`), zusammengefasst, je
  BSSID der stärkste Pegel. Anteil der Mesh-Punkte je Scan, im Mittel /
  im schlechtesten Fall (5 Scans auf 2.4 GHz, 25.11.2026):

  | Gerät (Chip) | 1 Scan | 2 Scans | 3 Scans |
  | --- | --- | --- | --- |
  | WR1043ND v2 (ath9k) | 64 / 44 % | 83 / 67 % | 96 / 89 % |
  | M60 (mt7981) | 83 / 67 % | 92 / 67 % | 100 % |
  | MR80X v2 (ath11k) | 98 / 88 % | 100 % | 100 % |
  | Xiaomi 4A Gigabit (mt76) | 100 % | 100 % | 100 % |

  Kosten: `island -n` dauert damit am WR1043ND v2 etwa 14 s, am MR80X v2
  (zwei Bänder) etwa 40 s.

### LAN-Nachbarn und ihre Domain

`dh_lan_mesh` in `lib.sh` fragt die direkten batman-Nachbarn an jedem
Interface außer `mesh-vpn` und `meshN` per respondd
(`gluon-neighbour-info … -r nodeinfo`). `dh_domain_of` macht aus der
Antwort eine Domain dieser Firmware:

- `system.domain_code`, bei älteren Images der `site_code` hinter dem
  Bindestrich;
- das Suffix `_EOL` der Sackgasse 2021.1 fällt weg (`nef-21_dias_EOL`
  ist `21_dias`);
- ältere Codes aus der Git-Historie: `<NN>_<name>` mit oder ohne Präfix
  (auch umbenannte wie `18_dusuk`, `13_dus`, `bgl-43_bglgl`, `48_rdv`),
  `ffnefd<NN>`/`FFNEFd<NN>` der Supernodes, die Namen vor den
  Domainnummern (`ffnef-vel`, `ffnef_lvr`, `ffbar`, `wip`, `ffgl-bgl` …)
  und die Tippfehler `nef-01_erk` (= `07_erk`) und `nef-mon_05`;
- mehrdeutige Codes bleiben unbekannt: `ffnef` ohne `domain_code`,
  `ffdus` (bis 2020 eine Domain, daraus 12_dusuk und 13_dusfl), Siegerland
  vor 2020, Kürten, Overath, Köln-rrh, Langenfeld der GL-Gruppe, ebenso
  Nachbar-Communities.

Test auf dem Rechner: `sh tests/domain_of.sh
files/lib/gluon/neanderfunk-domainhelper/lib.sh <domains-verzeichnis>`.

### Dateien

| Datei | Inhalt |
| --- | --- |
| `/usr/sbin/neanderfunk-domainhelper` | verteilt auf `cmd_<unterbefehl>.sh` |
| `/lib/gluon/neanderfunk-domainhelper/lib.sh` | gemeinsame Funktionen (Nachbarn, Domain, Scan, Wechsel), zum Sourcen für weitere Teile |
| `/lib/gluon/neanderfunk-domainhelper/bridge-loop.sh` | Schleife alle 91 s |
| `/lib/gluon/neanderfunk-domainhelper/locate.sh` | Zeitsteuerung von `locate` (boot, cron) |
| `/etc/config/neanderfunk-domainhelper` | Schalter (`bridge.cut`, `follow.enabled`, `island.enabled`) |
| `/tmp/neanderfunk-domainhelper.{bridge,follow,island}/` | Zustand zur Laufzeit |

### Warum Shell

Teile des Pakets sollen später im Minutentakt laufen (automesh,
[docs/entwurf-automesh.md](../docs/entwurf-automesh.md)). Ein Lua-Lauf
zieht `liblua`, `jsonc`, `uci` und die gluon-Module vom Flash in den
Speicher; auf 64-MB-Geräten werden solche selten genutzten Seiten unter
Speicherdruck verdrängt und immer wieder neu gelesen. Die Shell-Fassung
nutzt busybox, `jsonfilter` und `jshn`, die ohnehin ständig gebraucht
werden. Am M60 je Lauf: eigener Speicher (`RssAnon`) etwa gleich (0,8 bis
1,3 MB mit Lua, 0,75 bis 0,9 MB mit Shell), der Unterschied liegt in den
Datei-Seiten.

**Falle busybox `sort`:** kennt nur `-n -r -u -s -z`; `-t`, `-k` und `-o`
werden ohne Fehlermeldung ignoriert. Deshalb steht der Sortierschlüssel
vorn in der Zeile. Weitere Fallen:
[docs/gluon-laufzeit-fallen.md](../docs/gluon-laufzeit-fallen.md).

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 13 KB im squashfs (xz).
- **RAM dauerhaft:** etwa 0,1 MB: die Schleife (40 bis 52 KB eigener
  Speicher) und ihr `sleep` (40 bis 50 KB), dazu 20 bis 40 KB Zustand
  unter `/tmp`.
- **RAM kurzzeitig:** alle 91 s für wenige Sekunden `bridge`, `follow` und
  `island` (je bis 136 KB eigener Speicher, dazu kurze Hilfsprozesse und
  respondd-Abfragen), höchstens alle 5 min ein WLAN-Scan; stündlich
  `locate.sh`, das außerhalb von `25_hvb` sofort endet.

Änderungen
----------

| Version | Datum | Änderung |
| --- | --- | --- |
| 0.18 | 22.12.2026 | `bridge` behandelt mehrere Brücken: je fremdem Nachbarn eine Bewertung und Trennung, auch nach der ersten Trennung und nach dem Umstecken; Uplink der Gegenseite mit DSA je Port |
| 0.17 | 18.12.2026 | -r3 (22.12.): `bridge` trennt mit DSA nicht, wenn hinter demselben Port ein Nachbar der eigenen Domain ohne VPN hängt, und verbindet wieder, wenn einer auftaucht; wer nur per respondd antwortet, zählt nicht als Brücke; `follow` bleibt, wenn am Kabel auch ein eigener Nachbar mit VPN steht und aus der fremden Domain kein Gateway über ein Kabel kommt; -r2 (20.12.): Nachbarn nur mit `node_id` aus 12 Hex-Zeichen, Domain-Codes nur aus `[A-Za-z0-9_-]`; letzter Wechsel mit Schnittstelle (`via`); `bridge` bewertet eigenes VPN und Uplink der Gegenseite immer und legt beides im Zustand ab (respondd `own_vpn`, `peer_uplink`, ab neanderfunk-respondd 3) |
| 0.16 | 25.11.2026 | drei Scans je Interface, zusammengefasst; `scan.list` je BSSID eine Zeile |
| 0.15 | 25.11.2026 | alle Scans passiv, das kurze Abschalten der APs aus 0.14 entfällt (`-k` wird still angenommen) |
| 0.14 | 25.11.2026 | `island` schaltet für den 2.4-GHz-Scan kurz die APs ab (ath11k); Kurzbefehl `domainhelper` (0.13-r3) |
| 0.13 | 23.11.2026 | ältere Domain-Codes werden erkannt; ein Nachbar mit alter Firmware einer anderen Domain ist damit fremd |
| 0.12 | 22.11.2026 | Nachbarn aus der Sackgasse 2021.1 (`_EOL`) zählen als ihre Domain, auch für `lan_switch` |
| 0.11 | 22.11.2026 | neu `follow`; `bridge` trennt mit DSA nur den Port, ohne Bridge später und nicht gegen eigene Nachbarn, und verbindet wieder, wenn der Nachbar herübergewechselt ist |
| 0.10 | 22.11.2026 | `island` in `25_hvb` nach 5 min ohne Versatz; Standardkanal setzt `preserve_channels_<band>=0` |
| 0.9 | 21.11.2026 | `bridge` trennt nicht gegen Nachbarn aus `25_hvb` |
| 0.8 | 21.11.2026 | `island` Fall b verwirft vor dem Wechsel alle Laufzeit-Deltas |
| 0.7 | 21.11.2026 | neu `island` |
| 0.6 | 21.11.2026 | `bridge` trennt bis zum Reboot, Takt 91 s als procd-Schleife |
| 0.5 | 21.11.2026 | neu `bridge` |
| 0.4 | 21.11.2026 | ganz in Shell, Unterbefehle in `cmd_<name>.sh`, Meldeformat wie 0.3 |
| 0.3 | 20.11.2026 | Umbenennung in neanderfunk-domainhelper, Befehl `locate` (letzte Lua-Fassung) |
| bis 0.2 | 20.11.2026 | `neanderfunk-hvblocator`, davor Prototyp `neanderfunk-locate` |

Lizenz
------

BSD-3-Clause, siehe [LICENSE](LICENSE).
