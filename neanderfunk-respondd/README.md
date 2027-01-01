neanderfunk-respondd
====================

respondd-Modul (`/usr/lib/respondd/neanderfunk-respondd.so`) für die Werte,
die die Neanderfunk-Statusseite und `nodestatus` zusätzlich zu Gluons eigenem
respondd zeigen. Alles unter dem Schlüssel `neanderfunk`, damit es an einer
Stelle steht und auch für Karte, Yanic und Meshviewer abfragbar ist (Yanic
ignoriert unbekannte Schlüssel).

In C, weil die Statusseite `statistics` alle 3 s abfragt, solange sie offen
ist; dazu kommen Karte und Yanic. Das Modul liest nur sysfs, `/proc`, nl80211
über libiwinfo und ein ioctl je Ethernet-Port, ohne ubus und ohne Prozessstart
je `statistics`-Abfrage (Ausnahmen: `uci -q get` je nodeinfo-Abfrage und alle
10 min für die Domain, siehe unten).

**Nicht hier hinein:** Adressen aus dem Uplink-/WAN-Netz der Knotenbetreibenden
(etwa das IPv4-Gateway). respondd ist meshweit abfragbar und landet auf
öffentlichen Karten.

Klassen
-------

Wo ein Wert steht und wie oft das Modul ihn wirklich neu liest, hängt davon
ab, wie schnell er sich ändert:

| Klasse | Werte | respondd | im Modul |
| --- | --- | --- | --- |
| statisch nach dem Boot | CPU-Modell, BIOS, Flash-Größe; intern die Port-Liste aus `board.json` | `nodeinfo` | einmal gelesen, danach gehalten (der respondd-Prozess lebt so lange wie der Boot) |
| Konfiguration | `preserve_channels` | `nodeinfo` | bei jeder nodeinfo-Abfrage (die kommt selten) |
| mittel | je Radio Kanal, HT-Modus, SSID, TX-Leistung, Land, Mesh | `statistics` | 10 s gecacht; ändert sich durch ACS, ssid-changer, Eingriffe |
| mittel | Temperaturen: SoC, WLAN-Chips | `statistics` | 10 s gecacht; mt76 fragt dafür bei jedem Lesen die WLAN-Firmware |
| mittel | ddhcpd: Blöcke, Leases, Zähler | `statistics` | 10 s gecacht; der Daemon ist single-threaded und soll DHCP beantworten |
| mittel | IPv4 der lokalen Clients (DAT-Cache, ARP, eigene Leases); der ddhcpd-Bereich der Domain alle 10 min | `statistics` | 10 s gecacht; der DAT-Cache kommt per Netlink-Dump von batman-adv |
| langsam | Speicherdruck: MemAvailable, Refaults, Forks, zram | `statistics` | 60 s gecacht; Zähler für Raten über Minuten, dafür reicht das |
| schnell | je Ethernet-Port Link, Geschwindigkeit, Duplex; ssid-changer-Zähler | `statistics` | bei jeder Abfrage aus sysfs bzw. `/tmp`; das ioctl für `possible` nur, wenn sich die Geschwindigkeit des Ports geändert hat |
| schnell | neanderfunk-domainhelper: Domain-Brücke, `follow`, Insel, letzter Domainwechsel | `statistics` | bei jeder Abfrage aus vier kleinen Dateien (`/tmp`, sysconfig) |
| schnell | Eingriffe der Checks: WLAN-Neustarts, Reboots, die letzten Schritte | `statistics` | bei jeder Abfrage aus drei kleinen Dateien (`/tmp`, `/lib/gluon/neanderfunk`) |

Datenvertrag
------------

In `statistics` sind **alle Felder immer vorhanden**, notfalls `0`, `false`
oder `""` - die Statusseite schreibt Werte per `data-statistics`
unverändert ins Element, ein fehlender Schlüssel käme dort als `undefined`
an. Ausnahmen: `ssid_changer` fehlt ganz, wenn eine seiner Dateien
fehlt (Paket nicht installiert), `temperature` fehlt ganz, wenn die
Hardware keinen Sensor hat bzw. keiner einen gültigen Wert liefert, und
`ddhcpd` fehlt ohne das Paket; läuft der Daemon nicht, enthält es nur
`running`. `domainhelper` fehlt ganz, solange nichts läuft und nie die
Domain gewechselt wurde, und enthält nur die Teile, die gerade gelten. Auch
innerhalb von `temperature` kann ein Sensor von Abfrage zu Abfrage fehlen.

### nodeinfo

```json
"neanderfunk": {
  "hardware": {
    "cpu_model": "MIPS 1004Kc V2.15",
    "flash": 16777216,
    "bios": { "vendor": "", "version": "" }
  },
  "wireless": { "preserve_channels": false }
}
```

- `cpu_model`: `/proc/cpuinfo` „model name“ (x86, manche ARM), sonst
  „cpu model“ (MIPS). Die aarch64-Targets (MT7981 u. a.) haben keines von
  beiden: `""`.
- `flash` in Bytes - die **Hardware im Gerät**, nicht was das OS davon
  nutzt (Grundlage für die Frage, was ein Gerät kann):
  1. die Größe der Flash-Chips laut Probe-Meldung des Treibers
     (`spi-nor … (16384 Kbytes)`, `spi-nand … 128 MiB`, `nand: 128 MiB`),
     einmal beim Laden des Moduls aus dem Kernel-Puffer gelesen und in
     `/tmp/neanderfunk-respondd-flash` gemerkt - startet respondd Tage
     später neu, kann die Meldung aus dem Puffer verschwunden sein. Sysfs kennt
     die Chipgröße nicht, und die Partitionen decken den Chip nicht immer ab:
     der Cudy WR3000S hat 128 MiB, partitioniert sind knapp 70;
  2. sonst MTD: das größte Partitionsende (`offset + size`), nicht die Summe,
     denn Verkettungen wie „ubi“ enthalten bereits gezählte Bereiche;
  3. ohne MTD (x86, eMMC) die Platte, von der gebootet wurde (das Blockgerät
     hinter `/rom`, bei einer Partition deren Platte); Rückfall das größte
     Blockgerät aus `/proc/partitions` außer `loop*`/`ram*`.
  Unbekannt: `0`.
  Auf x86 ist das die Größe der Platte bzw. virtuellen Disk, **nicht des
  Images**: eine 1-GiB-Disk mit 126-MB-Image ergibt 1 GiB. `nodestatus`
  zeigt unter „Flash“ dagegen belegt/gesamt des Overlays - ein anderer Wert.
- `bios`: DMI, nur x86; sonst leere Strings.

### statistics

```json
"neanderfunk": {
  "wireless": {
    "radio0": { "channel": 5, "htmode": "HE20", "ssid": "Freifunk",
                "owe_ssid": "Freifunk verschluesselt", "private": false,
                "txpower": 20, "country": "DE", "mesh": true }
  },
  "ssid_changer": { "offline": 0, "switches": 0, "gateway_losses": 0 },
  "ethernet": {
    "internet": { "carrier": true,  "speed": 1000, "duplex": "full", "possible": 0 },
    "ethernet": { "carrier": false, "speed": 0,    "duplex": "",     "possible": 0 }
  },
  "system": { "mem_available": 2412, "refault_file": 540, "forks": 18969,
              "zram": { "size": 27648, "data": 1712, "ram": 744 } },
  "temperature": { "soc": 56.4, "mt7915_phy0": 48.0, "mt7915_phy1": 48.0 }
}
```

#### wireless

Was tatsächlich läuft, nicht die Konfiguration. Gluon benennt
die Interfaces nach dem Radio: `client<N>`, `mesh<N>`, `owe<N>` und
`wl-wan<N>` gehören zu `radio<N>`. Ein Radio erscheint, sobald eines davon
existiert (OWE und privates nur, wenn sie laufen).
- `channel`, `htmode` (`HT20`, `VHT80`, `HE80` …), `txpower` (dBm),
  `country`: vom Client-AP, sonst vom Mesh-, OWE- oder privaten Interface.
- `ssid`: die gerade ausgestrahlte Client-SSID - während der Offline-Phase
  also die Offline-SSID. Ohne Client-AP (etwa vom ap-timer abgeschaltet):
  `""`.
- `owe_ssid`: SSID des OWE-BSS, `""`, wenn es aus ist (auch durch ap-timer
  oder ssid-changer) oder fehlt; per nl80211 vom laufenden Interface.
- `private`: ob das private WLAN (`wl-wan<N>`) gerade läuft. Bewusst ohne
  SSID: die respondd-Daten gehen an Karte und Kollektoren, und die SSID
  eines privaten WLANs verrät oft Name oder Adresse. Die
  Statusseite zeigt sie lokal. Die Zugangsdaten liest das Modul nie, auch
  nicht in den Speicher. Aus
  demselben Grund kein libuci mehr: `preserve_channels` kommt per
  `uci -q get` aus einem eigenen Prozess, weil `uci_load("gluon")` auch
  `gluon.wireless.private_key` laden würde.
- `mesh`: das Mesh-Interface ist oben. Bei 5 GHz `channel=auto` indoor ist
  es gewollt aus.

#### ssid_changer

Die Buchführung von `neanderfunk-ssid-changer` in `/tmp`:
`offline` (0/1, galt der Knoten am letzten Fensterwechsel als offline),
`switches` (wie oft die Offline-SSID seit dem Boot geschaltet wurde),
`gateway_losses` (Gateway-Verluste seit dem Boot, entprellt).

#### ethernet

Je Port, an den man ein Kabel steckt, auch ohne Link (dann
hat die Statusseite eine feste Zeile je Port). Aufgenommen wird ein
Interface, das
1. einen `device`-Link hat (keine VLANs wie `eth0.1`, Bridges, veth
   `local-node`/`local-port`),
2. kein WLAN ist (`phy80211/` bzw. `wireless/`),
3. kein DSA-Conduit ist (`dsa/` - eth0 mit 2500 MBit/s auf MT7981, `dsa`
   auf dem ERX),
4. kein swconfig-CPU-Port ist (`board.json` → `switch.*.ports[].device`),
5. in `board.json` unter `network` steht oder administrativ oben ist - das
   lässt eine unbenutzte GMAC ohne Buchse weg (`eth1` auf der COVR-X1860).

Felder:
- `carrier`: Link.
- `speed` in MBit/s, `0` ohne Link oder wenn der Treiber keine meldet
  (virtio).
- `duplex`: `full`, `half` oder `""`. `half` gilt als Fehler.
- `possible`: die höchste Rate, die **beide** Seiten angeboten haben
  (`advertising` ∩ `lp_advertising` aus `ETHTOOL_GLINKSETTINGS`), aber nur,
  wenn sie über der ausgehandelten liegt, sonst `0`. Der Fingerprint eines
  beschädigten Kabels. Ein echtes 100-MBit-Gerät an einem Gigabit-Port
  bietet kein Gigabit an und ergibt `0`.

Auf **swconfig-Geräten** (TL-WDR3600, Archer C7 …) bleibt `ethernet` leer,
die echten Ports kennt nur der Switch. Eine zweite Stufe per libsw wäre
möglich (so wie `nodestatus` `swconfig dev switch0 port N get link` fragt).

#### system

Woran man einen Knoten erkennt, dem der Speicher ausgeht. Beim
Archer C25 (64 MB, 12.09.2026) blieb Gluons `memory` bzw. das Verhältnis
daraus flach, ob er thrashte oder nicht. Höchstens alle 60 s neu gelesen.
- `mem_available`: MemAvailable in kB, absolut - das Verhältnis täuscht
  zwischen 64- und 128-MB-Geräten.
- `refault_file`: `workingset_refault_file` aus `/proc/vmstat`, Zähler seit
  dem Boot (vor Linux 5.9 `workingset_refault`). Seiten, die kurz nach dem
  Verdrängen aus dem Page-Cache wieder gebraucht wurden: jeder Programmstart
  kommt dann aus dem Flash. Der klarste Trenner - C25 gesund 36 pro Stunde,
  beim Thrashen tausende pro Minute.
- `forks`: `processes` aus `/proc/stat`, Prozessstarts seit dem Boot.
  Skript-Stürme (modprobe-Sturm, tunneldigger-Schleife) liegen bei ~1000 pro
  Minute.
- `zram`: `size` (disksize), `data` (unkomprimiert abgelegt), `ram`
  (tatsächlich belegter RAM), alle kB, aus `/sys/block/zram0`. Ohne zram
  alles `0`.

Die Raten rechnet die Auswertung aus den Zählern; nach einem Reboot beginnen
sie bei 0.

#### temperature

Was die Hardware an Temperaturen hergibt, Grad Celsius mit
einer Nachkommastelle (Zahl), Schlüssel = Sensor. Höchstens alle 10 s neu
gelesen.
- `soc`: die Thermal-Zone des SoC (`type` mit „cpu“ oder „soc“,
  `x86_pkg_temp`), auf x86 sonst `coretemp`/`k10temp`/`k8temp` (höchster
  Fühler, bei coretemp also meist das Package). **Fester Schlüssel** für
  Statusseite und `nodestatus`.
- weitere Thermal-Zonen unter ihrem `type`, hwmon-Chips unter ihrem `name`,
  z. B. `mt7915_phy0`/`mt7915_phy1` je Funkchip (der Treiber heißt auch bei
  MT7981/MT7986 und MT7916 so). Doppelte Namen bekommen `_1`, `_2` …
- Ein hwmon, der nur eine Thermal-Zone spiegelt (MT798x: `cpu_thermal` →
  `thermal_zone0`), fällt weg.
- Gültig ist **−40 … +150 °C** (festgelegt 14.09.2026): Außenknoten haben im
  Winter Minusgrade, SoCs in der Sonne werden heiß, bis 150 °C bleibt ein
  Knoten kurz vor der Notabschaltung noch sichtbar. **Genau 0** gilt als
  Fehlerwert. Werte ab 2³¹ werden als vorzeichenbehaftete 32-Bit-Zahl
  gelesen (Treiber, die Minusgrade so ausgeben).

Welche Hardware was liefert (Testknoten, 14.09.2026):

| Familie | Gerät | `temperature` |
| --- | --- | --- |
| MT7981 (filogic) | Cudy WR3000S v1, Cudy WR3000E v1 | `soc` 56–67, `mt7915_phy0/1` 46–52 |
| MT7981 (filogic) | ZyXEL NWA50AX Pro (Testaufbau) | `soc` 77–78; die MT7915 liefert abwechselnd 491000, 0 und ~70 °C - meist verworfen |
| MT7986 (filogic) | MERCUSYS MR90X v1 | `soc` 42, `mt7915_phy0/1` 41/45 |
| MT7621 + MT7915 | D-Link COVR-X1860, ZyXEL NWA55AXE | nur `mt7915_phy0/1` (55); der MT7621 hat keinen Sensor |
| MT7621 + mt7603/mt76x2 | Xiaomi 4A Gigabit | nichts; mit mt76-Patch 900 (Test, 12.10.) gibt es die Zone `mt76x2_phy1`, sie liefert aber keinen Wert (kein externer PA) und fällt weg |
| MT7620A + mt76x0 | TP-Link Archer C20i | mit mt76-Patch 900 (Test, 12.10.): `mt76x0_phy0` 89-93 °C; ohne den Patch nichts |
| ath79 (ath9k, ath10k) | TL-WDR3600, TL-WR1043ND v2, Archer C25 | nichts; ath10k sollte mit `ATH10K_THERMAL` (Test seit 12.10.) `ath10k_hwmon` liefern, noch nicht am Gerät geprüft |
| ipq40xx | FRITZ!Box 4040 | nichts |
| mpc85xx | Extreme WS-AP3825i | nichts |
| x86 | FUTRO S550 (`k8temp`) | nichts: der Sempron meldet 4294918296 = −49 °C, verworfen |
| x86 | QEMU-VM | nichts |

#### domainhelper

Was neanderfunk-domainhelper gerade tut, nur die Teile,
die gelten; im Normalfall fehlt der Block ganz. Zeiten als Alter in
Sekunden (die Zustandsdateien zählen ab dem Boot).

```json
"domainhelper": {
  "bridge": { "state": "cut", "where": "lan3", "domain": "18_nefuk",
              "node": "dceae7aeb483", "note": "getrennt", "age": 100,
              "own_vpn": true, "peer_uplink": true },
  "follow": { "domain": "18_nefuk", "rule": "R1", "age": 600, "wait": 3600 },
  "island": { "age": 300 },
  "last_switch": { "from": "21_dias", "to": "18_nefuk", "how": "follow-R1",
                   "time": 1795300000, "via": "br-mesh_other" }
}
```

- `bridge`: Domain-Brücke am Kabel. `state` `bridge` (gesehen, bleibt;
  der Grund in `note`, etwa `ohne_vpn`, `gegenseite_ohne_uplink`,
  `eigene_am_lan`) oder `cut` (getrennt). `where`: Port bei DSA, sonst
  Bridge oder Gerät. `domain` und `node`: der fremde Nachbar. Bei mehreren
  Brücken (ab domainhelper 0.18) steht hier eine: die erste noch offene, sonst
  die jüngste Trennung.
  `own_vpn` (eigenes VPN) und `peer_uplink` (Gegenseite mit eigenem
  Uplink), beide bool, ab domainhelper 0.17 nach jeder Bewertung, auch bei
  `note` `locate` oder `abgeschaltet`; vor der ersten Bewertung (`neu`)
  fehlen sie. Beide `true` heißt: echte Domain-Brücke, beide Seiten
  versorgt.
- `follow`: Das Netz kommt aus `domain`, Regel `R1` (Kabel) oder `R2` (nur
  fremde Gateways); Wechsel, wenn `age` `wait` erreicht.
- `island`: kein Gateway seit `age` Sekunden.
- `last_switch`: der letzte Domainwechsel durch `follow-R1`, `follow-R2`,
  `island`, `lan_switch` oder `nodeplacer`, mit Unix-Zeit (ohne NTP vor dem
  Wechsel kann sie falsch sein). Steht im Flash, übersteht Reboot und
  sysupgrade. `via` (ab domainhelper 0.17): die Schnittstelle, über die der
  Wechsel kam: bei `follow-R1` der Kabel-Hardif des Nachbarn mit VPN (etwa
  `br-mesh_other`, `br-wan`), bei `follow-R2` die Schnittstelle des
  gewählten Gateways (Kabel oder `mesh0`/`mesh1`), bei `island` das
  Mesh-Interface des Bands, bei `lan_switch` der Hardif der Nachbarn. Fehlt
  bei `nodeplacer` und bei Wechseln älterer Versionen.

**Feste Schnittstelle zur Karte** (seit 22.11.2026): Der yanic-Fork der Karte
liest diesen Block (Grafana: „Domainwechsel“, „Domainhelper gerade aktiv“).
Feldnamen und Typen bleiben deshalb stabil: `last_switch.from`/`to`/`how`
Strings, `time` Zahl, `via` String; `age`, `wait` Zahlen;
`bridge.state`/`where`/`domain`/`node`/`note` Strings, `own_vpn`/`peer_uplink`
bool. Ein falscher Typ lässt dort den betroffenen Teil fallen. Neue Felder sind
unkritisch; Umbenennen oder ein anderer Typ nur nach Absprache mit dem
Kartenbetrieb ([Neanderfunk/mapserver](https://github.com/Neanderfunk/mapserver)).

#### interventions

Was die Checks von neanderfunk-hotfix, -linkcheck und -wifi-blackout
unternommen haben. Ab Version 4, der Block ist immer da, ohne Eingriffe leer
(`{}`). Aufgezeichnet wird in neanderfunk-common (`event.sh`).

```json
"interventions": {
  "wifi_restarts": { "bsses": 2 },
  "reboots": { "ipv6_anycast": 1, "mesh_vpn": 3 },
  "last": [
    { "check": "mesh_vpn", "stage": "reboot", "uptime": 86400, "earlier_boot": true },
    { "check": "mesh_vpn", "stage": "reported", "uptime": 3700 },
    { "check": "mesh_vpn", "stage": "tunneldigger", "uptime": 4000 }
  ]
}
```

- `wifi_restarts`: WLAN-Neustarts je Check seit dem Boot.
- `reboots`: Reboots je Check seit dem letzten Firmware-Update, zusammen
  höchstens 999. Der wöchentliche Neustart zählt nur, wenn er nach 150 s
  erzwungen werden musste, Stromausfälle zählen nie. Mit `neanderfunk.settings.reboot_log_max='0'`
  bleibt der Zähler aus.
- `last`: bis zu 10 Schritte seit dem Boot, der älteste zuerst, `uptime` in
  Sekunden. Davor steht, falls vorhanden, der letzte Reboot durch einen Check,
  mit `"earlier_boot": true`: Seine `uptime` gehört zu einem früheren Boot,
  nicht unbedingt zum direkt vorigen. Sonst fehlt das Feld.
- `stage`: `reported` (nur gemeldet), `wifi_restart`, `tunneldigger`, `wan`,
  `port` (Ethernet-Port zurückgesetzt), `batman` (Interface neu in batman
  eingehängt), `station` (stummer Mesh-Nachbar gelöscht), `reboot`.
  `reported` und `station` stehen je Check nur einmal da, mit der letzten Zeit.
- `check`: der Name aus `uci show hotfix` oder `uci show linkcheck`, dazu
  `wifi_blackout` und `weeklyreboot`; `other`, wenn die Meldung keinen gültigen Namen trug.

**Keine personenbezogenen Daten.** Die Antwort kann jeder abfragen. Es gehen
deshalb nur Check-Namen (a-z, 0-9, `_`, höchstens 32 Zeichen), Stufen aus der
festen Liste und Zahlen hinaus, nie Text aus dem Syslog. Das gilt doppelt:
`event.sh` schreibt nichts anderes auf, und das Modul verwirft beim Lesen alles,
was nicht passt. Getestet mit MAC- und IP-Adressen, SSIDs und Zufallsdaten in
den Dateien.

Größe: leer 14 Byte mehr in der komprimierten Antwort, mit vollem Block rund
240 (gemessen an einem TL-WR1043ND v2: 879 → 1120 Byte).

#### ddhcpd

Der verteilte DHCP-Server (`neanderfunk-ddhcpd`), über seinen
Control-Socket (`ddhcpdctl -m`, Fork Neanderfunk/ddhcpd), höchstens alle 10 s.
**Fehlt ganz**, wenn das Paket nicht installiert ist. Antwortet der Daemon
nicht (aus, Domain ohne ddhcpd), steht nur `"running": false` da, ohne
die übrigen Gruppen und ohne `learning`: keine Nullen, die wie Messwerte
aussehen (Vorgabe der Karte, 06.11.2026).

```json
"ddhcpd": {
  "running": true, "learning": false,
  "blocks":  { "total": 64, "free": 62, "ours": 1, "claiming": 1, "foreign": 0, "releasing": 0 },
  "leases":  { "total": 4, "leased": 2, "offered": 0, "free": 2, "away": 1 },
  "roaming": { "in": 0, "out": 0, "ack_sent": 0, "ack_received": 0, "nak_sent": 0, "nak_received": 0 },
  "dhcp":    { "discover": 2, "offer": 2, "request": 2, "ack": 2, "nak": 0, "release": 0, "inform": 0 },
  "conflicts": { "won": 0, "lost": 0, "handover_ack": 0, "handover_nak": 0 }
}
```
- `blocks`: die Blocktabelle, auf allen Knoten der Domain gleich.
  `total = free + ours + claiming + foreign + releasing`; `claiming` =
  gerade im Claim, `foreign` = von anderen Knoten belegt, `releasing` =
  Blöcke, die der Knoten in einem Konflikt verloren hat und deren Leases
  er noch an den Gewinner übergibt. In der Lernphase (`learning: true`)
  fehlen `free`, `claiming`, `foreign` und `releasing`, weil die Tabelle
  dann noch unvollständig ist.
- Alle Werte sind ganze JSON-Zahlen bzw. Booleans, nie Strings, nie
  Kommazahlen (also auch kein NaN).
- `leases`: nur in den eigenen Blöcken, `total` = eigene Blöcke ×
  Blockgröße. `away` ist eine **Momentaufnahme**: vergebene Leases, deren
  Client gerade nicht lokal hängt (nicht in der Forwarding-Tabelle von
  `br-client` an einem anderen Port als `bat0`). Die Bridge vergisst einen
  stillen Client nach 300 s; der zählt dann auch als `away`.
- `roaming` und `dhcp`: **Zähler** seit dem Start des Daemons (Neustart =
  Reset). `roaming.in`: ein Client mit fremder Adresse ist hierher geroamt,
  der Knoten fragt den Eigner; `roaming.out`: ein anderer Knoten fragt für
  einen Client dieses Knotens; `ack_*`/`nak_*` die Antworten darauf. `dhcp`:
  discover, request, release, inform empfangen, offer, ack, nak gesendet.
- `conflicts`: **Zähler** für Blockkonflikte nach Inselbetrieb (zwei Knoten
  claimen denselben Block, etwa nach einem Supernode-Schwenk): `lost` =
  Blöcke, die dieser Knoten abgeben musste, genau einmal je Block und
  Konflikt; **die Zahl der Konflikte ist die Summe von `lost`**. `won` ist
  nur eine Untergrenze: Gibt der andere Knoten nach, bevor sein Claim hier
  ankommt, erfährt dieser Knoten nichts davon (ab Daemon 300e5ec je Block
  und Konflikt höchstens einmal, vorher je Claim des anderen).
  `handover_ack`/`handover_nak` = Leases eines verlorenen Blocks, die der
  Gewinner übernommen bzw. abgelehnt hat, je Lease einmal. Ein NAK heißt:
  dieselbe Adresse war auf beiden Inseln vergeben; der Gewinner vergibt sie
  dann nicht neu, bevor die Lease des Verlierers abgelaufen ist.

#### clients_ipv4

Lokale Clients mit IPv4, auch ohne ddhcpd.
`{ "total": 14, "ddhcpd": 9 }`. Lokal heißt dasselbe wie bei
`clients.total` von Gluon: Eintrag in der lokalen Übersetzungstabelle von
batman-adv, ohne eigene Adressen, in den letzten 60 s aktiv.
`clients_ipv4.total` ist damit eine Teilmenge von `clients.total`. Die
Bridge-Tabelle (wie bei `leases.away`) wäre großzügiger: sie frischt auch bei
Verkehr nur mit dem Knoten auf (DHCP-Renew an `local-node`, ARP, DNS), der
nie ins Mesh geht; im Labor zählte sie so mehr Clients als
`clients.total`. Die IPv4 dazu kommt aus dem DAT-Cache von batman-adv (bat0
liest die ARP-Pakete der Clients mit, auch die an den Supernode als Router),
aus der ARP-Tabelle des Knotens oder aus einer eigenen ddhcpd-Lease. `ddhcpd`
zählt davon die mit einer Adresse in `ddhcpd.range` der aktiven Domain oder
mit eigener Lease, der Rest kommt vom DHCP-Server des Supernodes; ohne
`ddhcpd.range` und ohne Daemon ist es 0. Die Domain kommt per
`uci -q get gluon.core.domain` aus einem eigenen Prozess (alle 10 Minuten),
aus demselben Grund wie bei `preserve_channels`. 10 s gecacht.
Liegt höchstens bei `clients.total` (bis auf den Zeitpunkt der Abfrage):
Clients ohne IPv4 fehlen, und wer 5 Minuten kein ARP schickt und keine eigene
Lease hat, fällt aus dem DAT-Cache.

Bis 11/2026 zählte `clients_ipv4` nur die ARP-Tabelle an `local-node`. Das
verfehlte Clients, die den next_node nicht ansprechen (im Labor `total` 0
bei zwei Clients), und zählte fremde Einträge mit (an Testknoten ohne
eigene Clients je einer).

Geprüft
-------

Am 11.09.2026 mit einem zweiten respondd auf Port 1101, Modul aus `/tmp`,
Produktiv-respondd unberührt:

| Knoten | Befund |
| --- | --- |
| Xiaomi 4A Gigabit (MT7621, mipsel) | `wan` 1000, `lan2` 100 an einem 100-MBit-Gerät (`possible` 0), `lan1` ohne Link |
| D-Link COVR-X1860 (MT7621, mipsel) | `internet`, `ethernet`; Flash 128 MiB trotz ubi-Verkettung; `eth1` ausgeblendet |
| Cudy WR3000S v1 (MT7981, aarch64) | `wan`, `lan1`–`lan4`; Conduit `eth0` (2500) ausgeblendet; `cpu_model` leer |
| TP-Link TL-WDR3600 (ath79, mips, swconfig) | `ethernet` leer |
| x86-64-VM (QEMU) | `eth0`/`eth1` ohne Geschwindigkeit (virtio), BIOS SeaBIOS |
| FUTRO S550 (echte x86-Hardware) | `flash` 1018773504 = die ~1-GB-Flash-Disk `sda`, nicht das 126-MB-Image; CPU „Mobile AMD Sempron 2100+“, BIOS Phoenix 6.00; `eth1` (r8169) 1000/full, `eth0` (tg3) ohne Link; ioctl liefert echte Masken |

Am 12.09.2026 `system` ebenso: WDR3600 (128 MB, ohne zram, Refaults 0) und
Archer C25 (64 MB, zram 27 MB) - Werte gleich `/proc/meminfo`, `/proc/vmstat`,
`/proc/stat` und `mm_stat`; zweite Abfrage nach 5 s aus dem Cache.

Am 14.09.2026 `temperature` ebenso auf WR3000S (aarch64), MR90X, NWA50AX Pro,
COVR-X1860 (mipsel), WDR3600 (mips), FUTRO und VM (x86_64); Werte siehe
Tabelle oben, Rohwerte gegen sysfs geprüft. Erste Abfrage 10–70 ms (mt76 fragt
die Firmware), die zweite aus dem Cache.

10 statistics-Abfragen samt `gluon-neighbour-info`-Prozessstart brauchten auf
den MIPS-Knoten zusammen unter 0,1 s.

Abfragen:

```sh
gluon-neighbour-info -d ::1 -p 1001 -r statistics | jsonfilter -e '@.neanderfunk'
gluon-neighbour-info -d ::1 -p 1001 -r nodeinfo | jsonfilter -e '@.neanderfunk'
```

Nachtrag: Airtime
-----------------

Airtime liefert nicht dieses Modul, sondern Gluons `respondd-module-airtime`.
Beobachtungen dazu (12.-14.09.2026):

- mesh- und client-Interface desselben Radios liefern identische
  Survey-Zähler (mac80211 `drv_get_survey` ohne vif). Eine feste Wahl des
  Interfaces bringt also nichts.
- Der Reihensprung in der Airtime und extreme busy-Werte an einem NWA50AX Pro
  können von der Aufstellung kommen: Die Testgeräte standen dicht gestapelt auf
  denselben Kanälen. Vor einer Treiber-Ursache erst Feldwerte anderer
  mt76-Knoten vergleichen.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 11 KB (ath79) bis 12 KB (arm64) im squashfs (xz).
- **RAM dauerhaft:** im Prozess `respondd`: etwa 15 KB fester Speicher (`.bss`) und 26 bis 32 KB Code (Datei-Seiten), dazu 4 KB unter `/tmp`.
- **RAM kurzzeitig:** je respondd-Abfrage kurz der Aufbau der Antwort (nicht gemessen).

Lizenz
------

BSD-3-Clause, siehe `LICENSE`.
