So funktioniert der Node Whisperer
==================================

Wie ein Gluon-Knoten Statusdaten an Handys schickt, die **nicht** mit ihm
assoziiert sind, und wie die App sie aufnimmt. Geprüft gegen den Quelltext
dieses Forks, des Daemons und der App am 13.09.2026, also vor dem Bump des
Daemons auf `c2d410d`.

- Dieses Paket: [`neanderfunk-node-whisperer`](https://github.com/Neanderfunk/packages/tree/v2025.1.x/neanderfunk-node-whisperer)
  (Fork von [`ffda-node-whisperer`](https://github.com/freifunk-gluon/community-packages/tree/v2023.2.x/ffda-node-whisperer)
  aus den Gluon community packages; warum wir geforkt haben, steht im
  [README.md](README.md))
- Quelltext des Daemons: [fnsh/node-whisperer](https://github.com/fnsh/node-whisperer)
  (früher blocktrron/node-whisperer; David Bauer, Matthias Schiffer;
  GPL-2.0-or-later), gepinnt auf `c2d410d` (12.11.2026)
- App: [freifunk-darmstadt/NodeMonitor](https://github.com/freifunk-darmstadt/NodeMonitor)
  (Android, Kotlin)

Sender: der Knoten
------------------

1. **Daten sammeln** alle 30 s (`UPDATE_INTERVAL` in `daemon.c`), das erste
   Mal 5 s nach dem Start. Jede Quelle wird ein Type-Length-Value-Record (TLV):

   | Typ | Quelle |
   |---|---|
   | 0 | Hostname |
   | 1 | node_id |
   | 2 | Uptime |
   | 3 | Site-Code |
   | 4 | Domain (fehlt auf Single-Domain-Firmware, siehe Patch 0001) |
   | 5 | System-Load |
   | 6 | Firmware-Version |
   | 20 | batman-adv, 8 Bytes: Byte 0 = VPN-Uplink ja/nein, Byte 1 = TQ des gewählten Gateways (Patch 0002; vorher stand dort der TQ des VPN-Nachbarn), Bytes 2-3 = Originators (jeder einmal, nicht jede Route; upstream seit `e194120`, vorher unser Patch), Bytes 4-5 = Nachbarn, Bytes 6-7 = Clients (lokale Translation Table von `bat0`, ohne NOPURGE-Einträge, zuletzt gesehen innerhalb von 60 s; dieselbe Zahl wie `clients.total` in respondd). 16-Bit-Werte sind Big Endian |

   Welche Quellen aktiv sind, kommt aus der `site.conf`
   (`node_whisperer.information`) und steht in uci als
   `neanderfunk-node-whisperer.settings.information`.

2. **In ein Vendor Specific Information Element verpacken** (IEEE 802.11
   "Vendor Specific", Element-ID 221 = `0xDD`):

   ```
   DD <len> 00 20 91 04 <type> <len> <data> <type> <len> <data> ...
   │        └──┬───┘ │
   │          OUI   OUI type
   element ID 221
   ```

   Höchstens 255 Bytes insgesamt (ein Element hat ein Längenbyte).

3. **An hostapd übergeben** per ubus `hostapd.<iface> set_vendor_elements`, als
   Hex-String, auf jedem Client-AP; bei uns sind das die
   `client_radio*`-Interfaces aus `/etc/config/wireless`, die das
   Upgrade-Skript des Pakets findet. hostapd hängt Vendor Elements an **jeden
   Beacon und jede Probe Response** dieser SSID an (wie die in
   [hostapd.conf](https://w1.fi/cgit/hostap/plain/hostapd/hostapd.conf)
   dokumentierte Option `vendor_elements`: "into the end of the Beacon and
   Probe Response frames").

Die Luftschnittstelle
---------------------

Beacons sind Management Frames: Der AP sendet sie etwa alle 100 ms,
**unverschlüsselt und an alle** (Broadcast). Jedes Gerät, das nach Netzen
sucht, empfängt sie ohnehin; so erfährt es SSID, Kanal und
Sicherheitsmodus. Eine Assoziation ist nicht nötig, und der Knoten sendet
nichts zusätzlich: Die Daten fahren im Beacon mit. Bei einem aktiven Scan
antwortet der AP mit einer Probe Response, die das Element ebenfalls trägt.

Ansehen ohne App, von einem Linux-Rechner mit WLAN:

```sh
sudo iw dev wlan0 scan | grep -A2 -i "OUI 00:20:91"
```

`iw` zeigt unbekannte Vendor Elements als `Vendor specific: OUI 00:20:91, data:
04 ...`; nach der `04` folgen die Type-Length-Data-Records von oben.

Empfänger: die App (nur Android)
--------------------------------

- Die App startet WLAN-Scans (`WifiManager.startScan()`) und wartet auf
  `SCAN_RESULTS_AVAILABLE_ACTION` (`services/WifiScanService.kt`).
- Seit **Android 11 (API 30)** liefert jedes `ScanResult` die rohen
  Information Elements des Netzes über
  [`getInformationElements()`](https://developer.android.com/reference/android/net/wifi/ScanResult#getInformationElements()).
  Deshalb verlangt NodeMonitor `minSdk = 30`.
- Die App behält Elemente mit `id == 221`, deren erste vier Bytes
  `00 20 91 04` sind, und zerlegt den Rest in Records
  (`models/WifiScanResult.kt`). Mehr als ein solches Element je Netz wird
  verworfen.
- Android verlangt dafür **`ACCESS_FINE_LOCATION`** und eingeschaltete
  Standortdienste, weil WLAN-Scans den Standort verraten. Die App fragt die
  Berechtigung beim Start ab.

Limits und Nebenwirkungen
-------------------------

- **Android drosselt Scans** von Apps (siehe
  [Wi-Fi scanning overview](https://developer.android.com/develop/connectivity/wifi/wifi-scan)).
  Die Anzeige ist nicht live; die Daten des Knotens sind ohnehin bis zu 30 s
  alt. Wie oft NodeMonitor tatsächlich scannt, wurde nicht geprüft.
- **iOS** hat, soweit bekannt, keine öffentliche API für die Information
  Elements von Scan-Ergebnissen; eine iOS-Version der App ginge auf diesem
  Weg also nicht. Nicht geprüft.
- **Öffentlich:** Jeder in Funkreichweite kann Hostname, node_id, Uptime, Load
  und Firmware lesen. Das ist ungefähr das, was die Karte ohnehin zeigt.
- **Airtime:** Jeder Beacon wächst um das Element (einige Dutzend Bytes), je
  SSID und Band etwa zehnmal pro Sekunde. Auf 2.4 GHz mit niedriger Basic
  Rate messbar, aber klein.
- Zwei Daemons (`ffda-node-whisperer` und dieser Fork) auf einem Knoten
  würden beide auf dieselben Interfaces schreiben; das Paket setzt deshalb
  `CONFLICTS`.
