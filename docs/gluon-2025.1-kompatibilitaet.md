# Neanderfunk-Pakete gegen Gluon 2025.1.x

Statische Prüfung vom 2026-09-08, Quellenstand `v2023.2.6` (unser Betrieb) gegen
`v2025.1.3`. Verglichen wurde ein Gluon-Checkout,
dazu die beiden gepinnten OpenWrt-Stände
und die Feed-Pins für `autoupdater` und `batctl`. Damals gab es noch keine
Hardware mit 2025.1; wo eine Aussage nur aus dem Quelltext stammt, steht das
dabei. Inzwischen läuft 2025.1 im Feld. Was seither am Gerät geklärt oder im
Code erledigt ist, steht bei den einzelnen Punkten (Stand 20.12.2026).

Grundlage: **OpenWrt 23.05 → 24.10**, Kernel 5.15 → 6.6, 265 geänderte Dateien
im Gluon-Baum.

## Kurzfassung

- Nichts von uns bricht hart.
- Radio-Zählung (1.1, 1.2): hält auf heutiger Hardware, nicht auf
  Wi-Fi-7-Hardware mit mehreren Radios je phy.
- tunneldigger ist aus Gluon raus; wir nutzen `ff-mesh-vpn-tunneldigger` aus
  den community-packages (1.4).
- mt7915: eigener Patch-Stand statt Gluons `0012`, Feldauswertung U1 offen
  (1.5).

## 1. Was sich ändert und uns betrifft

### 1.1 `radioN` ist nicht mehr dasselbe wie `phyN`

In OpenWrt 24.10 erzeugt nicht mehr die Shell die `wifi-device`-Sektionen,
sondern ucode (`/usr/share/hostap/wifi-detect.uc` und `/lib/wifi/mac80211.uc`).
Die Sektionen heißen weiterhin `radio0`, `radio1`, …, aber der Zähler läuft
jetzt über **Radios**, nicht über phys:

```ucode
let radios = length(info.radios) > 0 ? info.radios : [{ bands: info.bands }];
for (let radio in radios) {
    while (config[`radio${idx}`]) idx++;
    let name = "radio" + idx;
```

Ein einzelner wiphy kann mehrere Radios melden (nl80211 `radios`, gedacht für
MLO/Wi-Fi-7-Chips). Dann belegt phy0 zum Beispiel `radio0` **und** `radio1`, und
phy1 wird `radio2`. Die Sektion referenziert das Gerät über `path=` plus
`option radio '<index>'`, nicht über den phy-Namen.

Betroffen war bei uns: **`neanderfunk-hotfix/check_hostapd.sh`**, damals die
einzige Stelle mit echter Index-Arithmetik:

```sh
radio="radio"${phy:3:1}
client="client"${phy:3:1}
```

Das leitet Radio- und Client-Index aus dem phy-Namen ab. Auf unserer Hardware
(ath9k, ath10k, mt7915, filogic) meldet jeder phy genau ein Radio, die Annahme
hält also weiter. Auf Wi-Fi-7-Hardware hielte sie nicht mehr.

**Erledigt mit `57e3161` (08.09.2026):** `check_hostapd.sh` nimmt Sektion,
ifname und Radio jetzt aus der wireless-Config und leitet nichts mehr aus
Indizes ab (siehe Abschnitt 4).

### 1.2 Unsere Iteratoren hören bei Radio 2 auf

Die Release Notes zu 2025.1 sagen ausdrücklich: *„This change also enables
support for devices with more than 2 radios in total."* Zwei Stellen bei uns
zählen fest bis 2:

| Datei | Stelle |
| --- | --- |
| `neanderfunk-ssid-changer/…/ssid-changer.lua` | `for i = 0, 2` an zwei Stellen (`client_radio`, `owe_radio`) |
| `neanderfunk-linkcheck/…/linkcheck.sh:197` | feste Liste `wireless.{mesh,batmesh,client}_radio{0,1,2}` |

Drei Radios sind damit abgedeckt, vier nicht. Das bricht nichts. Ein viertes
Radio wird nur unsichtbar: Der ssid-changer würde es nicht auf die
Offline-SSID schalten, linkcheck würde es nicht scannen. Beide Schleifen
überspringen fehlende Sektionen sauber (`if [ ! -z "${linkname}" ]` bzw.
`if client_ssid then`), es gibt also keine Fehlerkaskade.

Die dynamische Schleife in `linkcheck.sh:395`
(`uci show wireless | grep -oE '(ibss|mesh)_radio[0-9]+'`) hat das Problem
nicht.

### 1.3 `wifi-iface`-Sektionen werden bei jedem Reconfigure neu erzeugt

Aus den Release Notes (`#3563`):

> All ``wifi-iface`` sections in ``/etc/config/wireless`` are regenerated on
> upgrades and config changes now. The ``gluon_preserve`` option can be used for
> custom interface sections.

Für den **ssid-changer** heißt das: die Offline-SSID überlebt ein `wifi reconf`
(das wendet nur an), aber kein `gluon-reconfigure`. Das ist heute schon so, wird
in 2025.1 aber verbindlich und vollständig. Kein Handlungsbedarf, solange wir
keine eigenen `wifi-iface`-Sektionen anlegen. Täten wir das, bräuchten sie
`gluon_preserve`.

Für **txpowerfix** (`215-`) ist es unkritisch: es schreibt in
`wifi-device`-Sektionen (`country`, `htmode`), nicht in `wifi-iface`, und läuft
nach `200-wireless`. Regeneriert werden nur die `wifi-iface`-Sektionen.
(`ch13to9` stand hier ebenfalls; das Paket ist seit 2026-09-10 entfernt.)

### 1.4 tunneldigger ist aus Gluon entfernt

`e0d649c3 gluon-mesh-vpn-tunneldigger: drop package (#3109)`, verschoben nach
`community-packages/ff-mesh-vpn-tunneldigger`. In 2025.1 bleiben nur `fastd` und
`wireguard`.

Folgen für uns:

* Nachtrag 2026-09-30: Wir bleiben bei tunneldigger und bauen
  `ff-mesh-vpn-tunneldigger` aus den community-packages ein. Das bringt
  `/usr/bin/tunneldigger-watchdog` unverändert mit (alle 5 min: kein
  Originator über `mesh-vpn` in `batctl o` -> tunneldigger neu starten).
  `hotfix.tunneldigger` bleibt damit gültig. Tot wären beide erst auf einem
  Knoten mit WireGuard.
* `mesh-vpn` als Interface-Name bleibt, den legt auch WireGuard an. Unsere
  linkcheck-Prüfungen darauf bleiben gültig.

### 1.5 mt7915

#### Stand (06.10.2026, beim Build geprüft)

gluon-patches-hardware `kernel/mt7915-ps-aql`
(`adb6e5377cff0c198750ab96849febf54a82ff29`, aktiv seit Pin `a50d4b3`) löscht
Gluons `0012` und legt stattdessen die sechs Power-Save/AQL-Patches aus Gluon
main (#3673) ein. Einen einzelnen Fix in mt76 oder OpenWrt 24.10, der
`neanderfunk-mt7915-backlog` überflüssig macht, gibt es nicht. 2025.1 bringt
mt7915-Recovery-Fixes und mt76 `e5fef138` (inactivity polling) mit. Dass das
zusammen mit PS/AQL das Backlog-Bild verhindert, ist abgeleitet, nicht
gemessen; die Feldauswertung (U1) ist offen. Die Commit-Nachricht von
`038debe` ("der Fix steckt in 2025.1 im Treiber") ist in diesem Punkt falsch.

`neanderfunk-mt7915-backlog` bleibt auf diesem Branch entfernt.

#### Basis für die Feldauswertung U1

28.09. bis 03.10.2026, aus dem zentralen Remote-Syslog: MR90X, WR3000S, COVR,
zwei M60 und M30 hatten je Tag `eth_tx_stall` 0, `wifi_firmware` 0,
`mcu-timeout` 0-1 (MR90X und ein M60 je 1 am 02.10.) und hostapd-Restarts
0-14 (an Update-Tagen mehr). Der 03.10. zählt komplett als Update-Tag. Die
Zähler ab 04.10. werden gegen diese Basis verglichen.

#### Neubewertung 2026-09-27

Gluon v2025.1.x `0ad3ad5`, OpenWrt-Pin `a1ea57bd`:

| | |
| --- | --- |
| mt76 in 2025.1 | `2025-11-06 eb567bc7`, dazu Gluons `0012` (PLE-Queues leeren) |
| Power-Save-Strang (`9a46d8d2`, `9e613fb0`, `f8b59ca3`, Mai/Juni 2026) | **nicht** enthalten, jünger als der mt76-Stand von 24.10 |
| Puffer-Deckel `8f38662f` | in v2025.1.x enthalten (staffelt nur bis 128 MB RAM) |
| `rf_regval` in debugfs (mt7915, mt7615) | weiterhin vorhanden, unverändert; am MT7915 unter 2025.1 bestätigt (20.12.2026) |

Folgen:

* `neanderfunk-hotfix` `wifi_firmware` (Reboot bei abgestürzter mt76-Firmware,
  MCU-Timeout, openwrt/mt76#690 weiter offen) bleibt unverändert. Der
  debugfs-Pfad, den er liest, existiert im neuen Treiber noch.
* `CONFLICTS:=ffac-mt7915-hotfix` in hotfix bleibt richtig; das Paket gibt es
  in den community-packages weiter. `ffac-mt7915-maxinactivity` gibt es unter
  2025.1 nicht mehr, der Feed nimmt darauf keinen Bezug.

#### Ursprüngliche Annahme (08.09.2026, überholt)

Angenommen war, dass `patches/openwrt/0012-mt7915-detect-and-purge-stuck-PLE-queues.patch`
(David Bauer) Teil von 2025.1 ist: Der Treiber pollt die Queue-Zustände und
leert festhängende Queues selbst. Das ist ein treiberseitiger Fix für genau
die Symptomklasse, gegen die **`neanderfunk-mt7915-backlog`** als Notbehelf
gebaut wurde (`gluon#3154`). Unser Paket maß den mac80211-txq-Backlog über
`iw phy … get txq` und startete bei >50 das WLAN neu; unter 2025.1 hätte es im
Zweifel grundlos Clients abgeworfen. Berichtigt 06.10.2026: `0012` ist ein
Gluon-Patch (`cbcbda747d3c`), nicht Teil von OpenWrt 24.10, und in unseren
Images ersetzt (siehe Stand oben).

## 2. Was unverändert bleibt

Geprüft, nicht vermutet:

| Punkt | Ergebnis |
| --- | --- |
| Netzwerk-Sektionen `client`, `wan`, `mesh_other` | unverändert → `br-client`, `br-wan`, `br-mesh_other` heißen weiter so |
| `local-node`, `local-port`, `bat0`, `primary0`, `mesh-vpn` | alle in beiden Versionen vorhanden |
| WLAN-ifnames `clientN`, `meshN`, `oweN` | Erzeugung in beiden Versionen `'client' .. suffix` mit `suffix = radio_name:match('^radio(%d+)$')` |
| `wifi`-Unterkommandos | `up down detect config status reload reconf` in 23.05 und 24.10 identisch |
| hostapd-Konfigdatei | `/var/run/hostapd-$phy.conf` → `hostapd-$phy$vif_phy_suffix.conf`; unser Glob `hostapd-*.conf` passt weiter, und der ssid-changer prüft ohnehin nur „mehr als null" |
| `batctl o`, `n`, `if`, `gwl -H` | in batctl 2024.3 alle vorhanden (COMMAND-Makros in `originators.c`, `neighbors.c`, `interface.c`, `gateways.c` geprüft); 2023.1 → 2024.3 |
| Autoupdater-Hooks `download.d`/`upgrade.d`/`abort.d` | Verzeichnisse und `gluon-autoupdater`-Dateiliste identisch |
| `/var/lock/autoupdater.lock` | unverändert, inklusive `fcntl(lock_fd, F_SETFD, 0)` vor `execl(sysupgrade)`; unser `autoupdater_busy()` trägt weiter |
| micrond, `/usr/lib/micron.d/` | unverändert |
| Upgrade-Konvention `001-reset-uci` / `998-commit` | unverändert, 59 → 61 Skripte |
| `gluon.util.readfile`, `.glob` | vorhanden |
| `gluon.wireless.device_uses_wlan` | vorhanden (`device_uses_11a` ist weg, das nutzen wir nicht) |
| `gluon.site`, `simple-uci`, `iwinfo`-Lua | vorhanden |
| `/lib/gluon/site.json` | unverändert |
| Firewall | Gluon 2025.1 wählt in `targets/generic` weiterhin `-nftables` und `-firewall4` ab und `+firewall` an. Es bleibt bei **fw3/iptables**. Kein nftables-Umstieg. |

**Die phy-Namen bleiben `phyN`** (am MT7915 unter 2025.1 bestätigt, 20.12.2026). OpenWrt 24.10 würde
wiphys umbenennen, Gluon schaltet das per
`patches/openwrt/0010-base-files-disable-wiphy-renaming.patch` ab
(`ucidef_add_wlan() { return 0; …`). Damit bleiben unsere Globs auf
`/sys/class/ieee80211/phy*` und `/sys/kernel/debug/ieee80211/phy*/mt76/rf_regval`
gültig.

Der Patch trägt allerdings seine eigene Ablauffrist im Kommentar:

> Only needed for openwrt-24.10 branch as later releases will be able to handle
> renaming early enough.

Für ein künftiges Gluon auf OpenWrt 25.x ist die phy-Benennung also wieder offen.
Das betrifft `check_wifi_firmware.sh`.

## 3. Am Gerät noch offen

* Das Ausgabeformat von `batctl n` / `batctl o` in 2024.3: Die Kommandos
  existieren, das Format hat sich zwischen batman-adv-Versionen aber schon
  geändert. `linkcheck.sh` zählt dort Zeilen; das ist robust gegen
  Spaltenverschiebungen, aber nicht gegen einen geänderten Kopfzeilen-Aufbau.

Erledigt sind die beiden übrigen Punkte von damals: `rf_regval` existiert
unter 2025.1 (siehe 1.5), und `check_hostapd.sh` liest `wifi status` heute
per `jsonfilter` statt mit `grep -A 6` (siehe 4).

## 4. Was schon vor 2025.1 tot war (erledigt)

Beim Prüfen aufgefallen, unabhängig von 2025.1: Der Check **`hostapd_pids`**
lief nicht. Er wurde so aufgerufen:

```sh
ps | grep hostapd | grep .pid | xargs -r -n 10 /lib/gluon/neanderfunk-hotfix/check_hostapd.sh
```

Auf einem Knoten mit 2023.2.6 gemessen: `ps | grep hostapd | grep -c "\.pid"`
lieferte **0**. Seit OpenWrt 21.02 läuft ein einziger globaler hostapd
(`/usr/sbin/hostapd -s -g /var/run/hostapd/global`), ohne `-B` und ohne `-P`.
`check_hostapd.sh` wurde also nie aufgerufen, und damit liefen auch die beiden
anderen Prüfungen darin (`wifi status` auf `up: false`/`pending: true`, und
`iwinfo … Channel: unknown`) nicht.

Ebenfalls tot war `rm -f /var/run/wifi-*.pid` in `restart_wifi()`; die
Dateien gibt es nicht (am Knoten geprüft).

**Erledigt mit `57e3161` (08.09.2026):** `healthcheck.sh` ruft
`check_hostapd.sh` direkt auf (`check_disabled hostapd_pids || …`). Das Skript
zählt die AP-Interfaces aus der wireless-Config auf und fragt den globalen
hostapd über ubus nach jedem BSS. Die PID-Datei-Zeile in `restart_wifi()` ist
weg.

## 5. Was 2025.1 uns später an Arbeit abnimmt

Nur als Notiz, nichts davon ist jetzt zu tun. In 2025.1 ist deklariert, was wir
heute detektieren:

* `gluon.band_2g` / `gluon.band_5g` mit einer `role`-Liste (`client`, `mesh`,
  `private`), neu über `022-wireless-roles`
* `wireless.<radioN>.band` steht explizit auf `2g` oder `5g`
* `gluon.wireless.outdoor` als Schalter, der 5-GHz-Mesh abschaltet
* `gluon.wireless.private_ssid` / `_key` / `_encryption` / `_mfp`
* `gluon_preserve` für eigene `wifi-iface`-Sektionen

Damit ließen sich unsere Band-Erkennungen (`radio_is_wifi6`, die 2.4-/5-GHz-Logik
in txpowerfix) später auf eine Abfrage statt auf Heuristik
umstellen. Nicht dringend, solange die Heuristik hält.

## 6. Nebenbefund: Ethernet-Namen auf x86

Release Notes, interne Änderungen: zwischen 23.05 und 24.10 hat sich die
Ladereihenfolge von `igc` und `r8169` geändert, wodurch Ethernet-Interfaces die
Namen tauschen können. Gluon migriert das für den Zwei-Interface-Fall, „does not
cover setups with more than two Ethernet interfaces". Betrifft unseren
x86-Testknoten und ggf. Server-Hardware, nicht unsere Pakete. Aber
`linkcheck`s Bridge-Port-Marker (`bridgeport.br-wan,eth1`) würden sich nach so
einem Tausch neu scharfschalten. Da die Marker in `/tmp` liegen, kostet das
nichts.

## 7. Nachtrag: batman-adv-Stand (04.10.2026)

Gluon main bringt batman-adv 2025.4 (+94 Patches), Gluon 2025.1 batman-adv
2024.3 (+101 Patches). Eine Messung auf den Supernodes zu batman-adv 2026.3
zeigte keinen messbaren Effekt, und im Log v2026.2..v2026.3 steht kein
Performance-Commit.
batman-adv-Backports nach 2025.1 deshalb nur für Sicherheit/Stabilität oder mit
einer Messung am Knoten begründen.
