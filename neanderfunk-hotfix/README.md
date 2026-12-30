# neanderfunk-hotfix

micrond-Jobs, die Fehlerzustände erkennen, aus denen ein Knoten nicht von
allein herausfindet, und ihn per wifi restart oder Reboot herausholen. Alles
hier betrifft die Gesundheit *dieses Geräts*. Fragen zum Netz drumherum (gibt es noch ein batman-Gateway, sind die
Mesh-Nachbarn weg, ist ein Interface aus seiner Bridge gefallen) gehören zu
neanderfunk-linkcheck und werden hier absichtlich nicht doppelt geprüft.

![hotfix prüft das Gerät selbst, linkcheck das Netz drumherum, wifi-blackout, ob überhaupt eine Station verbunden ist. weeklyreboot startet den Knoten einmal pro Woche neu.](docs/bilder/wer-prueft-was.svg)

## Worauf es achtet

- Page Allocation Failures von `ksoftirqd` im dmesg (der Kernel bekommt keinen
  Speicher mehr)
- Allokationsfehler des Atheros-Treibers im dmesg
- zu viele l2tp-Instanzen von tunneldigger (Restarts, ohne die alten
  aufzuräumen; unbehandelt stirbt der Knoten über Stunden langsam)
- AP-Interfaces, die der laufende hostapd gar nicht bedient
- hostapd scheitert an seinem DFS-Check
- `/tmp` fast voll (tmpfs): Ohne Platz dort scheitern Checks und uci-Deltas
- ein AP, der WLAN-Clients hatte und dann lange alle verloren hat
- br-client ohne Adresse aus dem eigenen (ULA-)`prefix6` der Site: Der Knoten
  mesht, kann aber weder seine Statusseite zeigen noch Updates holen
- respondd oder dropbear laufen nicht (deutet auf einen schweren Systemfehler)
- Ethernet-TX hängt nach einem Transmit Timeout (mtk_soc_eth: filogic,
  MT7621, MT7622, mt76x8, mt7620; in der Vorgabe nur geloggt)
- abgestürzte mt76-WLAN-Firmware und hängende ath10k (5 GHz)
- ein Remote-Syslog-Socket mit veralteter oder fehlender Quelladresse
- das Sterben von micrond selbst, aufgefangen von einem Deadman-Watchdog
  (siehe unten)

## Bevor ein Check eingreift

Ein Check unternimmt nichts, solange eines davon zutrifft:

- Ein Autoupdater-Run ist aktiv: Abbruch. Erkannt an den Markern, die die eigenen
  `/usr/lib/autoupdater/*.d`-Hooks dieses Pakets hinterlassen, dazu am Lock,
  den der Autoupdater wirklich hält (`/var/lock/autoupdater.lock`, über den
  sysupgrade hinweg gehalten), und an den Prozessen `autoupdater`/`sysupgrade`.
  Einen hängenden Run behandelt `autoupdater_stale_min` des Watchdogs, kein
  eigener Check.

- Uptime unter `hotfix.settings.reboot_uptime_min` (Vorgabe 60 Minuten): Der
  Befund wird nur gemeldet. Ausnahmen: [Checks, die nicht
  warten](#checks-die-nicht-warten). Ein Knoten muss hochkommen und seine Nachbarn finden können, bevor ihn
  irgendetwas wieder rebootet.

## Konfiguration

Jeder einzelne Check lässt sich je Knoten abschalten, und die Wartezeit für
Reboots nach dem Boot ist einstellbar. Beides sind uci-Einstellungen, und
beides kann die Community für alle Knoten in der `site.conf` vorgeben.

Einen Check auf einem Knoten abschalten:

```
uci set hotfix.<check>.disabled='1'
uci commit hotfix
```

`uci show hotfix` listet die Namen der Checks. Angelegt werden sie von
`/lib/gluon/upgrade/500-neanderfunk-hotfix`, nicht ausgeliefert in
`/etc/config/hotfix`: Diese Datei ist ein Conffile und übersteht den
sysupgrade. Eine dort neu aufgenommene Sektion erreichte einen bestehenden
Knoten also nie, und eine dort entfernte verschwindet auf ihm nie. Gemessen im
Feld auf `26090710bro`: Knoten trugen noch `stale_lock` und hatten kein
`wifi_firmware`, und `uci set hotfix.wifi_firmware.disabled='1'` scheiterte mit
rc=1, weil uci keine Option in einer Sektion setzt, die es nicht gibt. Der
dokumentierte Ausschalter für den neuesten Check funktionierte also nicht. Die
Liste der Checks steht deshalb im Upgrade-Skript und nirgends sonst.

Der Name des Checks steht auch in der Log-Zeile, die vor einem wifi restart
oder Reboot den Anlass nennt, z. B.

```
neanderfunk-healthcheck: [load] ...
```

Wer einen Knoten per SSH mit `logread -f` beobachtet und ihn rebooten sieht,
liest also direkt an der Syslog-Zeile ab, welchen Check er abschalten kann,
wenn er ihn auf diesem Knoten für einen False Positive hält.

Wartezeit für Reboots nach dem Boot (Minuten, ohne Eintrag 60). Vorher darf
kein Check den Knoten rebooten:

```
uci set hotfix.settings.reboot_uptime_min='90'
uci commit hotfix
```

### site.conf

Diese Werte lassen sich für die ganze Community vorgeben.
`/lib/gluon/upgrade/500-neanderfunk-hotfix` setzt die Werte bei jedem
`gluon-reconfigure`, überschreibt aber nie einen Wert, der auf dem Knoten
schon steht. Ein lokales `uci set` gewinnt also immer gegen die Vorgabe der
Site:

```lua
  hotfix = {
    check_uptime_min  = 5,                  -- optional, Minuten, Vorgabe 5
    reboot_uptime_min = 60,                 -- optional, Minuten, Vorgabe 60
    eth_tx_stall_dry_run = 0,               -- optional, eth_tx_stall darf rebooten (Vorgabe: nur loggen)
    load_per_cpu = 2,                       -- optional, Load-Threshold je Kern (Ganzzahl, Vorgabe 2)
    disabled_checks = { 'load', 'tunneldigger' },  -- optional
  },
```

### Zwei Uptime-Thresholds

Sie haben verschiedene Aufgaben und werden getrennt eingestellt:

| unterhalb | was passiert |
| --- | --- |
| `check_uptime_min` (Vorgabe 5 min) | Es läuft gar nichts. Direkt nach dem Boot kommt das Netz meist noch hoch, und viele Befunde wären dann kein Fehler. Eine Meldung würde nur unnötig Alarm machen. |
| `reboot_uptime_min` (Vorgabe 60 min) | Die Checks laufen und **melden, was sie finden**, unternehmen aber nichts: kein Reboot, kein wifi restart, kein Neuaufbau des Netzes. Die Log-Zeile sagt das ausdrücklich und nennt den Key, der es zurückgehalten hat. |
| oberhalb beider | Normalbetrieb. |

Die Strikes (ein Strike ist ein Run mit Befund; viele Checks reagieren erst
nach mehreren) zählen weiter, solange nichts unternommen wird. Ein Problem, das
noch besteht, wenn der Knoten `reboot_uptime_min` überschreitet, wird also
sofort behandelt, statt dass die Zählung von vorn beginnt.

### Checks, die nicht warten

`reboot_uptime_min` hält bei allem die Reaktion zurück, außer bei
`kernel_bug`, bei `psgmii` und beim `watchdog`, und zwar aus Belegen, nicht aus Geschmack:

* **`kernel_bug`**: "Kernel bug detected" ist ein `BUG()`/Oops.
  [gluon#680](https://github.com/freifunk-gluon/gluon/issues/680) berichtet,
  dass danach *"any invocation of ip, ifconfig, brctl, batctl etc will result
  in a stuck system"*: keine Selbstheilung und kein Mittel außer einem Reboot.
  Dazu kommt, dass die anderen Checks hier genau diese Tools aufrufen; ein
  Knoten in diesem Zustand schafft es womöglich nicht einmal, etwas zu melden.
  Eine Stunde warten bringt nichts und kostet eine Stunde toten Knoten.
* **`psgmii`**: Ethernet ist seit dem Boot tot und bleibt es bis zum nächsten.
  Gegen eine Schleife hilft hier ein Merker im Flash, nicht die Wartezeit.
* **`watchdog`**: Ein Deadman-Switch mit einer Stunde Gnadenfrist ist kein
  Deadman-Switch. Er hat die Wartezeit nie benutzt.

Die anderen behalten sie absichtlich:

* **`ath_malloc`, `ksoftirqd_malloc`**: können auf kleinen Geräten ein
  vorübergehender OOM *während des Boots* sein; das OpenWrt-Forum schreibt zu
  `ath: skbuff alloc of size ... failed`, es "could be OOM during peak mem
  consumption while booting, but it may look ok later on". Sofort zu reagieren
  würde einen 32-MB-Knoten bei jedem Boot in eine Boot-Loop schicken. Beide
  kehren außerdem wieder (im Freifunk-Forum ist von Page Allocation Failures
  alle 5 bis 10 Sekunden die Rede), durch Warten geht also nichts verloren,
  und der Knoten humpelt eher, als dass er gleich stirbt.
* **`load`**: Direkt nach dem Boot ist die Load berechtigt hoch, und der
  15-Minuten-Mittelwert sagt erst etwas, wenn der Knoten eine Weile läuft.

`load` liest den 15-Minuten-Mittelwert (Feld 3 von `/proc/loadavg`) und
vergleicht ihn mit `hotfix.load.per_cpu` (Vorgabe 2) mal der Zahl der Kerne,
ohne einen Prozess zu starten gezählt aus `/sys/devices/system/cpu/online`. Für einen Reboot
braucht es zwei healthcheck-Runs hintereinander darüber. Bis 14.09.2026 war es
ein fester Wert "über 2", unabhängig von den Kernen, schon beim ersten Treffer,
und die Meldung sprach vom 5-Minuten-Mittel. Das hat einen Dual-Core-MT7981 in
einem Lasttest mit neun wget-Schleifen und uhttpd rebootet: berechtigte Last
im User Space, 1-Minuten-Load 1,5 bis 3,1. Single-Core-Geräte behalten den
Threshold 2, jetzt mit der Bestätigung. Je Knoten:

```
uci set hotfix.load.per_cpu='3'
uci commit hotfix
```

Ob ein Check sofort handelt oder bis `reboot_uptime_min` wartet (`immediate`),
lässt sich je Knoten in beide Richtungen ändern:

```
uci set hotfix.load.immediate='1'        # sofort handeln
uci set hotfix.kernel_bug.immediate='0'  # wie die anderen warten
uci commit hotfix
```

Unter `check_uptime_min` läuft gar nichts, auch nicht die sofortigen Checks.

## Checks

Alle Checks im Überblick; einzelne sind unten genauer beschrieben.

| Check | was er prüft | Reaktion |
| --- | --- | --- |
| `kernel_bug` | "Kernel bug" im dmesg (Gluon-Issue #680) | Reboot |
| `ath_malloc` | Allokationsfehler des ath-Treibers im dmesg | Reboot |
| `ksoftirqd_malloc` | Page Allocation Failures des Kernels im dmesg | Reboot |
| `hostapd_pids` | AP-Interfaces, die der laufende hostapd nicht bedient, siehe unten | wifi restart |
| `dfs_failcheck` | hostapd scheitert an seinem DFS-Check | wifi restart |
| `tunneldigger` | zu viele tunneldigger-Watchdogs/-Instanzen | Reboot |
| `br_client_ipv6` | br-client ohne Adresse aus dem Site-Präfix (`prefix6`, über `nf_site_get` zuerst aus der Domain gelesen). Ohne Präfix wird der Check übersprungen, einmal je Boot geloggt (Warnung, `[br_client_ipv6] no prefix6 ...`) | Reboot |
| `load` | 15-Minuten-Load über `hotfix.load.per_cpu` x Kerne (Vorgabe 2 x Kerne) in zwei Runs hintereinander (~7 min) | Reboot |
| `tmp_full` | `/tmp` zu mindestens `hotfix.tmp_full.max_percent` belegt (Vorgabe 80 %) in zwei Runs hintereinander (~7 min), siehe unten | Reboot |
| `respondd` | respondd läuft nicht | Reboot |
| `dropbear` | dropbear läuft nicht | Reboot |
| `no_wifi_clients` | Clients waren da und sind dann alle verschwunden | wifi restart |
| `wifi_firmware` | mt76-WLAN-Firmware abgestürzt, siehe unten | Reboot |
| `ath10k_rxhang` | ath10k-RX-Ring korrupt, Restart-Schleife der Firmware oder Treiber hat aufgegeben, 5 GHz hängt | Reboot |
| `mt76_restart` | WLAN-Chip antwortet nicht mehr oder wurde vom Treiber neu gestartet (MT7612E, MT7603E, 2.4 GHz des MT7628), siehe unten | nur geloggt |
| `psgmii` | Ethernet-Kalibrierung beim Boot gescheitert (ipq40xx), alle Ports tot, siehe unten | ein Reboot, danach nur noch geloggt |
| `eth_tx_stall` | Ethernet-TX hängt nach einem Transmit Timeout, siehe unten | Reboot, in der Vorgabe nur geloggt |
| `logremote` | Remote-Syslog-Socket mit veralteter oder ohne Quelladresse, siehe unten | Restart der logread-Instanz |
| `watchdog` | Deadman-Switch für micrond selbst, siehe unten | Reboot |

Bis 18.11.2026 las `br_client_ipv6` nur `site.json` und schlug auf
Multi-Domain-Images nie an, weil `prefix6` dort nur in der Domain-Datei steht.

### `/tmp` fast voll (`tmp_full`)

`/tmp` liegt im RAM (tmpfs, halb so groß wie der RAM). Ist es voll, scheitern
Checks, die ihren Zustand dort ablegen, und uci-Deltas; ein Reboot leert es.
Normal sind 0 bis 2 %. Ein von Hand kopiertes Firmware-Image bleibt unter der
Schwelle, auch auf 64-MB-Geräten. Der größte Eintrag steht in der Meldung und
im Reboot-Log.

Vor größeren Dateien in `/tmp`, etwa einem Mitschnitt, den Check abschalten:

```
uci set hotfix.tmp_full.disabled='1'
uci commit hotfix
```

Oder nur die Schwelle anheben, mit `hotfix.tmp_full.max_percent`.

### hostapd bedient ein AP-Interface nicht (`hostapd_pids`)

`check_hostapd.sh` nimmt jede nicht abgeschaltete `wifi-iface`-Sektion mit
`mode='ap'` und stellt je Interface drei Fragen:

1. Kennt der laufende hostapd diese BSS überhaupt? `ubus call
   hostapd.<ifname> get_status` muss antworten, und zwar mit `ENABLED`.
2. Hängt ihr Radio in "down and pending" (`wifi status`)?
3. Ist das Interface im Master-Mode, aber ohne Kanal (`iwinfo`)?

Drei Fehlschläge hintereinander bei einer davon lösen einen wifi restart aus.
`ACS`, `HT_SCAN`, `DFS` und `COUNTRY_UPDATE` sind Übergangszustände und
zählen weder als bestanden noch als fehlgeschlagen. Eine DFS-Messung, die zehn
Minuten dauern kann, sammelt so nie Strikes.

Ein Interface wird ganz übersprungen, noch vor den drei Fragen, wenn es nichts
zu bedienen gibt:

| Situation | was passiert |
| --- | --- |
| der Knoten hat gar kein WLAN | `uci show wireless` schlägt fehl, die Schleife läuft nie. Gemessen auf einem EdgeRouter X: 0,06 s, keine Marker, keine Log-Zeile |
| die `wifi-iface`-Sektion ist `disabled` | übersprungen; so schaltet Gluon ein Client- oder Mesh-Interface ab |
| das `wifi-device` ist `disabled` | übersprungen |
| netifd meldet das Radio als `disabled` | übersprungen |
| netifd kennt das Radio gar nicht | übersprungen |

Die letzten drei sind wichtig: Ein abgeschaltetes Radio hat keine BSS, Frage 1
würde das als Fehler werten und alle 30 Minuten das WLAN neu starten, was ein
abgeschaltetes Radio nicht zurückbringt. Ein Radio, von dem netifd nichts
weiß, ist ebenfalls kein hostapd-Problem; dafür sind `bsses` und
`mesh_neighbours` in neanderfunk-linkcheck da.

Die Unterscheidung lautet absichtlich nicht "gibt es die BSS", sondern "gibt
es die BSS *obwohl ihr Radio up ist*". Auf einem Knoten gegen eine
präparierte Konfiguration geprüft: Ein AP-Interface, das auf ein unbekanntes
Radio zeigt, bleibt still; ein AP-Interface auf dem laufenden Radio, dessen
BSS hostapd nicht kennt, sammelt Strikes und startet neu.

Der Name ist historisch, und früher tat der Check etwas ganz anderes: Er las
`-B` (Konfigurationsdatei und daraus das phy) und `-P` (PID-Datei) aus jeder
hostapd-Befehlszeile und verglich die PID-Datei mit dem laufenden Prozess. Das
ist seit OpenWrt 21.02 tot, das die hostapd-Prozesse je phy durch einen
einzigen globalen ersetzt hat:

```
/usr/sbin/hostapd -s -g /var/run/hostapd/global
```

Der hat weder `-B` noch `-P`, das `ps | grep hostapd | grep .pid`, das das
Skript fütterte, fand also nichts; gemessen auf einem Knoten mit
`26090710bro`: null Treffer. Das Skript wurde nie aufgerufen, die Fragen 2 und
3 oben ebenso wenig. Der uci-Key heißt absichtlich weiter `hostapd_pids`: Ein
Umbenennen würde den Check auf jedem Knoten still wieder einschalten, auf dem
jemand `hotfix.hostapd_pids.disabled='1'` gesetzt hat.

Absichtlich **nicht** als Signal benutzt der Check
`/var/run/hostapd/<ifname>`. Auf allen drei untersuchten Knoten lag in diesem
Verzeichnis nur der Socket des zweiten Radios und `global`; `client0` hat dort
keinen Socket, obwohl sein ubus-Objekt einwandfrei antwortet.

Ein wifi restart aus diesem Check hat einen Cooldown, in der Vorgabe 30
Minuten. Ohne ihn würde eine Sektion, deren Radio nie hochkommt (kaputte
Hardware, ein phy, das beim Laden des Treibers scheitert), für immer etwa dreimal je Stunde
das WLAN neu starten und dabei jedes Mal die Clients von beiden Radios werfen,
ohne etwas zu reparieren.

```
uci set hotfix.settings.hostapd_cooldown_min='60'
uci commit hotfix
```

### Abgestürzte WLAN-Firmware (`wifi_firmware`)

`/sys/kernel/debug/ieee80211/phy*/mt76/rf_regval` ist ein Registerfenster in
die laufende WLAN-Firmware. Solange die Firmware lebt, liefert das Lesen einen
Wert; ist sie abgestürzt, ist die Datei noch da, aber das Lesen schlägt fehl.
"Vorhanden, aber nicht lesbar" ist deshalb ein ziemlich direkter
Absturzdetektor, und es gibt kein Mittel außer einem Reboot: Die Firmware wird
geladen, wenn das Modul geladen wird, `wifi down; wifi up` lädt sie also nicht neu.

Läuft alle 3 Minuten in einem eigenen Eintrag statt in `healthcheck.sh` (alle
7 Minuten), denn ein
Knoten mit toter WLAN-Firmware ist für Clients taub, und zwei 7-Minuten-
Perioden abzuwarten würde eine Viertelstunde kosten.

Portiert aus `ffac-mt7915-hotfix` in community-packages und ersetzt dieses
Paket. Was sich geändert hat:

* Das Original hat `phy*` **zweimal** unabhängig expandiert, einmal in `ls`,
  einmal in `cat`. Auf einem Gerät, bei dem ein phy die Datei hat und ein
  anderes nicht, gelingt das `ls`, während das `cat` fehlschlägt, und der
  Knoten rebootet wegen einer Datei, die nie da war. Hier wird jedes phy für
  sich betrachtet.
* Uptime-Thresholds. Das Original hatte keine und konnte deshalb zwei Minuten
  nach dem Boot rebooten, während die Firmware noch hochkam.
* Zwei fehlgeschlagene Lesevorgänge hintereinander, bevor etwas passiert; ein
  einzelner reicht nicht.
* Ein funktionierender Guard gegen den Autoupdater (siehe unten).
* Je Knoten abschaltbar wie jeder andere Check.

Absichtlich **nicht** sofort: Auf einem Knoten, der seit Tagen läuft (der
Normalfall), folgt der Reboot etwa sechs Minuten nach dem Tod der Firmware.
Nur in der ersten Stunde nach einem Boot wird er zurückgehalten, und genau dort
würde ein wirklich kaputter Chip sonst alle paar Minuten in eine Boot-Loop
geraten. Mit diesem Guard ist der schlimmste Fall ein Reboot je Stunde, mit dem
Befund die ganze Zeit im Log. `uci set hotfix.wifi_firmware.immediate='1'`
ändert das je Knoten.

Anders als der Name des Originals sagt, ist das nicht mt7915-spezifisch: Der
debugfs-Pfad ist mt76-generisch. Auf Chips, die `rf_regval` nicht exportieren
(ein Xiaomi 4A Gigabit mit `mt7603e`/`mt76x2e`), passt nichts, und der Check
tut nichts. Gut zu wissen, denn auf diesem Gerät schlägt auch das `cat` des
Originals fehl: Nur sein `ls`-Guard hielt es davon ab, den Knoten alle zwei
Minuten zu rebooten.

### Ethernet-TX hängt nach einem Transmit Timeout (`eth_tx_stall`)

Für `mtk_soc_eth` (MT7981/MT7986), nach
[openwrt/openwrt#17505](https://github.com/openwrt/openwrt/issues/17505):
erst `NETDEV WATCHDOG: eth0 (mtk_soc_eth): transmit queue 0 timed out`, dann
`warm reset failed`, danach bleiben beide GMACs tot. Gemeldet wurde uns das für
einen Cudy TR3000, dessen 2.5G-WAN (RTL8221B über 2500base-x) stirbt und nicht
zurückkommt. **Auf eigenen Knoten noch nicht bestätigt**: Das dmesg eines
hängenden Knotens steht noch aus.

Was der Kernel tut (5.15 mit den Backports `729-19` bis `729-21`):

* `dev_watchdog()` findet eine TX-Queue, die länger als `watchdog_timeo`
  (5 s bei diesem Treiber) steht, zählt
  `/sys/class/net/<dev>/queues/tx-N/tx_timeout` hoch und ruft den Treiber auf,
  alle 5 s, solange die Queue hängt. Das WARN erscheint nur einmal je Boot,
  der Zähler steigt weiter.
* `mtk_tx_timeout()` plant einen Reset nur, wenn `mtk_hw_reset_check()`
  Fehlerbits im Interrupt-Status der Frame Engine findet. Sonst kehrt es still
  zurück, und die Queue kann einfach hängen bleiben.
* Ein fehlgeschlagener Reset loggt `warm reset failed`.

Der Check, jede Minute:

| Situation | Reaktion |
| --- | --- |
| kein Netdev eines gelisteten Treibers, oder alle `tx_timeout`-Zähler 0 und keine Episode läuft | endet nach ein paar Globs und Lesevorgängen, kein Prozess gestartet, kein uci |
| die `tx_timeout`-Summe eines Netdevs ist gestiegen | einmal loggen, dieses Netdev beobachten |
| beobachtet, `tx_packets` hat sich nicht bewegt **und die Timeouts steigen weiter** | ein Strike (eine hängende Queue meldet der Kernel alle 5 s erneut); `warm reset failed` im dmesg macht zwei daraus |
| beobachtet, `tx_packets` hat sich nicht bewegt, keine neuen Timeouts, aber `warm reset failed` | ebenfalls ein Strike; ein toter GMAC muss keinen Carrier mehr haben |
| `hotfix.eth_tx_stall.strikes` erreicht (Vorgabe 3, also etwa 3 Minuten) | Reboot, **nur wenn eingeschaltet**, siehe unten; sonst "dry run, would reboot", Grund mit Netdev, Zählern, BQL inflight, Carrier und den letzten beiden passenden dmesg-Zeilen |
| beobachtet, `tx_packets` bewegt sich und keine neuen Timeouts | "recovered" geloggt, Episode vorbei, keine Aktion |
| beobachtet, `tx_packets` steht, aber keine neuen Timeouts | Episode beendet, keine Aktion: Der Reset hat funktioniert und der Port ist nur ruhig, oder das Kabel ist gezogen |
| Timeouts, während `tx_packets` sich noch bewegt | einmal geloggt, nie gehandelt (eine Queue hängt, andere senden) |

Ohne Carrier schlägt der Watchdog des Kernels gar nicht an, ein gezogenes
Kabel startet also gar nicht erst eine Episode.

**Port-Reset vor dem Reboot** (14.09.2026). Sind die Strikes erreicht, führt
der Check zuerst `ethtool -r <dev>` aus (Autoneg neu starten), als wäre das
Kabel gezogen und wieder eingesteckt worden. Beim Cudy TR3000 mit seinem
RTL8221B half nur das, ein Reboot mit gestecktem Kabel oft nicht:

| Schritt | was | im Dry Run |
| --- | --- | --- |
| 1 | `ethtool -r`, wenn `ethtool` installiert ist und `hotfix.eth_tx_stall.soft_reset` nicht `0` ist; nur ins Syslog geloggt | läuft ebenfalls, harmlos und aufschlussreich |
| - | TX kommt zurück | "recovered after ethtool -r", fertig |
| - | `ethtool -r` schlägt fehl (Fixed Link, Treiber ohne nway_reset) | im selben Run direkt weiter zu Schritt 2 |
| 2 | Strikes innerhalb der Stunde erneut erreicht: Reboot | "would reboot ..., ethtool -r did not help" |

Ein Port-Reset je Port gilt 60 Minuten, ein Port, der nach dem Reset ruhig
wird, kann den Check also nicht von der Eskalation abhalten. Ohne `ethtool`
(es ist nur in den Images der RTL8221B-Geräte, FirmwareConfigs 8b8041b) folgt
Schritt 2 direkt, wie vorher. Ein `ip link down/up` als Ersatz gibt es
absichtlich nicht: Es käme netifd und `br-wan` in die Quere.

**Zweiter Trigger, nur für RTL8221B-Uplinks** (Cudy TR3000, WR3000H, M3000):
ein GMAC, dessen `phydev` an einen RTL8221B-Treiber gebunden ist (ohne Prozessstart mit
`[ -ef ]` verglichen) und der ein Port von `br-wan` ist. Carrier up, aber
`rx_packets` bewegt sich `hotfix.eth_tx_stall.rx_strikes` Runs lang nicht
(Vorgabe 5, also etwa 5 Minuten): Das ist der Fall "mit schon gestecktem Kabel
gebootet, SerDes-Mode falsch", der keinen einzigen TX-Timeout erzeugen muss.
Ein Uplink empfängt alle paar Sekunden etwas (ARP, Router Advertisements,
VPN-Keepalives); fünf Minuten nichts bei stehendem Link ist kein Leerlauf.
Reaktion: nur `ethtool -r`, **nie ein Reboot**, aus demselben Budget von
einmal je Stunde und Port. Bewegt sich RX wieder, wird das als recovered
geloggt. Auf diesen Geräten läuft der Check deshalb immer seinen vollen Weg
(mit uci), anderswo bleibt der Ausstieg ohne Prozess.

```
uci set hotfix.eth_tx_stall.soft_reset='0'   # no port reset
uci set hotfix.eth_tx_stall.rx_strikes='10'  # RTL8221B trigger after 10 min
uci commit hotfix
```

Nicht an einem echten RTL8221B getestet, unter unseren Testgeräten ist keiner;
die Logik wurde mit einem nachgebauten sysfs samt gebundenem RTL8221B-Treiber
durchgespielt.

**In der Vorgabe wird nur geloggt.** Die Reaktion ist unbewiesen: Ein
hängender Knoten wurde noch nicht gesehen, die Tests liefen mit eingespielten
Zählern. Einschalten:

```
uci set hotfix.eth_tx_stall.dry_run='0'
uci commit hotfix
```

oder für die ganze Community in der `site.conf` (von `500-neanderfunk-hotfix`
gesetzt, wenn der Knoten keinen eigenen Wert hat):

```lua
  hotfix = {
    eth_tx_stall_dry_run = 0,
  },
```

**Umfang.** Betrachtet werden nur die Netdevs, die der Treiber selbst
registriert, also die GMACs, gefunden als
`/sys/bus/*/drivers/<driver>/*/net/*`, nicht die DSA-Ports dahinter. Auf einem
Cudy WR3000S ist das allein `eth0` (16 TX-Queues), mit `lan1`-`lan4` am Switch.
`mtk_soc_eth` heißt der Treiber nicht nur auf filogic (MT7981/MT7986), sondern
auch auf MT7621, MT7622 und, aus dem OpenWrt-eigenen ramips-Treiber, auf
mt76x8 und mt7620: am 14.09.2026 263 von 1112 Knoten online, darunter die
64-MB-Geräte mit mt76x8 (19 Netgear R6120, Archer C50 v3, Cudy WR1000).
Deshalb startet ein Knoten ohne jeden Timeout seit dem Boot für diesen Check
keinen Prozess. Die Analyse des Reset-Pfads oben gilt für den
mediatek-Treiber; der ramips-Treiber ist nur über die generische Logik
abgedeckt. Weitere Treiber kommen dazu mit

```
uci add_list hotfix.eth_tx_stall.driver='<driver>'
uci commit hotfix
```

Die Liste wird direkt aus `/etc/config/hotfix` gelesen, ohne `uci` zu
starten, weil der Eintrag jede Minute auf jedem Knoten läuft und die meisten
diesen Treiber nicht haben; ein Treiber, der ohne `uci commit` eingetragen
wurde, wird deshalb nicht gesehen.

Der Reboot geht wie bei jedem anderen Check über `now_reboot()`:
zurückgehalten unter `reboot_uptime_min`, nie während der Autoupdater läuft,
und ins gemeinsame Reboot-Log geschrieben. Ob ein Warm Reboot überhaupt hilft,
ist offen: Beim TR3000 blieb das WAN laut Betreiber über Warm Reboots hinweg
tot. Dann kann der Check es nicht heilen, und die Wartezeit begrenzt ihn auf
einen Reboot je Stunde, auf einem Knoten, der womöglich noch über WLAN mesht.
Ein Grund mehr für den Dry Run als Vorgabe.

Testen, ohne etwas zu rebooten: Die Umgebungsvariablen
`HOTFIX_DRYRUN=1`/`=0`, `HOTFIX_SYSFS=<fake sysfs root>`,
`HOTFIX_DMESG=<file>`, `HOTFIX_STATE=<state prefix>` und
`HOTFIX_ETHTOOL=<command>` spielen die Zähler aus `/tmp` ein. So getestet am
14.09.2026 auf einem Cudy WR3000S v1 (MT7981, 26091317bro), in der getesteten
Kopie zusätzlich ohne `now_reboot`: Scharfschalten, drei Strikes mit
steigenden Zählern, ein ruhiger Port nach erfolgreichem Reset (keine Aktion),
Erholung, Timeouts bei laufendem TX, `warm reset failed` ohne Carrier,
rückwärts laufende Zähler, Dry Run als Vorgabe und eingeschaltet; gegen das
echte sysfs mit allen Zählern 0: kein Prozess gestartet, keine State-Datei
geschrieben. `eth0` gefunden und alle `queues/tx-*/tx_timeout` lesbar auch auf
MT7621 (COVR-X1860, Xiaomi 4A Gigabit). Der Port-Reset (14.09.2026, auf
dieselbe Weise, `ethtool` durch `echo` und `false` ersetzt): Reset beim
dritten Strike, Erholung danach, Reboot-Stufe, wenn er nicht half, ein
fehlschlagendes `ethtool` geht direkt zur Reboot-Stufe, gar kein `ethtool`;
der RTL8221B-Trigger nach fünf Minuten ohne RX, keine Reaktion ohne Carrier,
kein zweiter Reset innerhalb der Stunde.

### Remote-Syslog-Socket (`logremote`)

Ist `system.@system[0].log_ip` gesetzt, verbindet `logread -r` seinen
UDP-Socket einmal, beim Start, und beim Boot ist das zu früh. Entweder schlägt
das `connect()` still fehl und logread läuft weiter, ohne je zu senden, oder es
gelingt mit der Quelladresse, die es in diesem Moment gab, meist nur die ULA
der Domain, bevor das öffentliche Präfix per Router Advertisement ankommt.
Pakete von einer ULA an eine öffentliche Adresse verwirft der Supernode.
Gesehen am 15.09.2026 auf 13 Geräten einer Testinstallation und auf einem
MERCUSYS MR90X, jeweils nach dem Firmware-Update: Nichts kam an, `logread`
behauptete "connected". Dasselbe passiert, wenn sich das öffentliche Präfix
später ändert (Übernahme durch einen anderen Supernode). Die procd-Instanz
`logremote` hat kein Respawn.

Jeder healthcheck-Run (alle 7 Minuten) vergleicht die Quelladresse des logread-Sockets
(`netstat -anup`) mit der, die der Kernel jetzt wählen würde (`ip route get
<log_ip>`). Weichen sie ab oder gibt es keinen Socket, wird nur die Instanz
`logremote` neu gestartet: Der logread-Prozess wird beendet, und
`/etc/init.d/log start` holt ihn zurück. Kein Reboot, `logd` und sein Buffer
bleiben. Ohne Route zu `log_ip` (kein Uplink) tut es nichts, und ein Hostname
statt einer Adresse bleibt unangetastet. Knoten ohne `log_ip`, fast alle,
starten dafür keinen Prozess: `/etc/config/system` wird mit `read` gelesen.

### ath10k hängt (`ath10k_rxhang`)

Drei Fehlerbilder der ath10k (qca988x/qca9887, das 5-GHz-Radio z. B. im Archer
C7 und C25). Alle lassen 5 GHz tot zurück, ohne Selbstheilung. Die ersten beiden
traten unter WLAN-Last mit `vm.min_free_kbytes=2048` auf und nie mit 8192
(C25, 15./16.09.2026).

**`rxring`**: `ath10k_pci ...: rx ring became corrupted: -5`. Die ath10k
füllt ihre RX-DMA-Ring-Buffer im Interrupt-Kontext mit `GFP_ATOMIC` nach. Ist
die atomare Reserve unter Last zu klein, wird der Ring korrupt und der Chip
hängt. Ein `wifi`-Restart brachte ihn nicht zurück (das Interface
verschwand), nur ein Reboot; dreimal reproduziert. **Eine Zeile reicht als
Trigger**, der Ring repariert sich nicht selbst.

**`fwloop`**: `ath10k_pci ...: failed to send pdev bss chan info request,
restarting hardware`, gefolgt von `already restarting`, etwa alle 9 Sekunden
wiederholt. Die Chip-Firmware stürzt ab, und der Restart des Treibers wird nie
fertig. Hier **zählt** der Check: Ein einzelnes `restarting hardware` kann ein
Einzelfall sein, von dem sich der Treiber erholt, deshalb braucht es
`hotfix.settings.ath10k_restart_min` Vorkommen (Vorgabe 3) im Ringpuffer,
bevor das als Schleife gilt. Neuere Treiber (schon in 26122313sta, OpenWrt
24.10) schreiben stattdessen `wmi command N timeout, restarting hardware`,
`already restarting` gibt es dort nicht mehr.

**`wedged`**: `consecutive fail 4 times, will shutdown driver!` oder `device is wedged, will not restart`. Der Treiber hat die
Neustarts aufgegeben und schreibt danach nichts mehr. **Eine Zeile reicht als
Trigger.** Aus dem Treiber-Quelltext entnommen, auf einem Gerät noch nicht
aufgetreten.

Die Reboot-Meldung nennt, welches es war (`rxring:`, `fwloop:` oder
`wedged:`), damit eine spätere Auswertung von `reboot.log` nicht nur "ath10k"
liest.

Der Check `wifi_firmware` deckt nur mt76 ab (`rf_regval`); für ath10k gab es
keinen. Wie bei den anderen dmesg-Checks gilt: Nach dem Reboot ist der
Ringpuffer leer, es gibt also keine Schleife, und `reboot_uptime_min` greift,
damit ein Gerät, das den Fehler direkt beim Boot wirft, nicht in eine
Boot-Loop gerät. Auf Geräten ohne ath10k passt keines der Muster je:
mt76-Zeilen mit "restarting hardware" passen nicht, weil alle Muster `ath10k`
in derselben Zeile verlangen.

Limit des Checks: Während des `fwloop` am 16.09. wurde der Knoten später ganz
unerreichbar, serielle Konsole still, kein Netz. Der Hardware-Watchdog (procd
hält `/dev/watchdog`, 30 s Timeout, alle 5 s gefüttert) schlug **nicht** an, es
war also kein Kernel-Freeze: procd lief weiter und fütterte, während Konsole,
Netz und WLAN tot waren. Auch micrond kam nicht mehr dran, in diesem
Endzustand kann der Check also nichts tun. Er muss die Restart-Schleife
erwischen, solange das System noch lebt.

### Ausfall des WLAN-Chips (`mt76_restart`)

Bei den Treibern `mt76x2e` (MT7612E, 5 GHz), `mt7603e` (MT7603E) und `mt76_wmac`
(2.4 GHz des MT7628) kommt es vor, dass der Chip nicht mehr antwortet und der
Treiber ihn neu startet:

    mt76x2e 0000:01:00.0: MCU message 1f (seq 11) timed out
    ieee80211 phy1: Hardware restart was requested

Der Check zählt beide Zeilen je Radio, die zweite steht manchmal allein. Er
meldet, was seit dem letzten Lauf dazugekommen ist, und greift nicht ein: Meist
läuft das Radio danach weiter. Die Meldung kommt auch unter
`reboot_uptime_min`.

    [mt76_restart] phy1 (mt76x2e): 3 MCU timeouts, 2 chip restarts since last check, 5 events since boot, last at uptime 8140s, load now 0.04 0.10 0.12, no action taken, tssi -1 (0x1b0f043f)

Beim MT7612E steht der Stand der Sendeleistungsregelung (TSSI) dabei, und einen
Lauf später (rund 7 Minuten) noch einmal. Nach einem Neustart des Chips kann die
Regelung bis zum Anschlag laufen, das 5-GHz-Radio sendet dann mehrere dB zu
schwach ([openwrt/mt76#1156](https://github.com/openwrt/mt76/issues/1156)). `iw`
zeigt das nicht, dort steht nur der Sollwert. Gesunde Geräte lagen bei -1 bis -3
(R6120, Mi Router 4A und 4A Gigabit, 30.12.2026), der Anschlag ist -32. Auf
eigenen Knoten wurde er bisher nicht gesehen.

Ältere Zeilen fallen aus dem Ringpuffer. Der Check merkt sich deshalb den
Kernel-Zeitstempel der jüngsten gezählten Zeile (`/tmp/hotfix.mt76-restart`).

### Ethernet nach dem Boot tot (`psgmii`)

Auf ipq40xx mit DSA (FRITZ!Box 4040 und 7530, GL-B1300 und andere) kalibriert
der Switch-Treiber beim Start die PSGMII-Verbindung zu den Ethernet-PHYs. Nach
100 erfolglosen Versuchen schreibt er

    qca8k-ipq4019 ...: PSGMII work is unstable !!! Repeated recalibration attempts did not help(0x1f) !

und startet trotzdem weiter: Alle Ethernet-Ports sind tot, bis der Knoten neu
startet. Ein Knoten mit Uplink am Kabel ist damit weg. Gesehen am 28.12.2026 an
einer FRITZ!Box 4040 beim ersten Start nach einem sysupgrade (2026.1, Kernel
6.12); der Neustart danach war in Ordnung.

Der Check rebootet **genau einmal** und wartet dafür nicht auf
`reboot_uptime_min`. Vorher legt er `/lib/gluon/neanderfunk/psgmii-reboot` an.
Gibt es die Datei schon, bleibt es bei einer Warnung je Boot, ein Gerät mit
defektem Ethernet gerät also nicht in eine Schleife und bleibt per WLAN
erreichbar. Erst ein Start mit gelungener Kalibrierung löscht die Datei, ebenso
ein Firmware-Update. Lässt sie sich nicht schreiben, gibt es keinen Reboot.

Anders als die übrigen Checks fährt er geordnet herunter (`reboot` statt
`reboot -f`), denn nur dafür ist belegt, dass es den Zustand behebt. Läuft das
Gerät nach 150 s noch, folgt der harte Weg.

## Vor dem Flashen: Die eigenen Prozesse gehen aus dem Weg

`files/usr/lib/autoupdater/upgrade.d/20neanderfunk-hotfix` läuft direkt
bevor sysupgrade schreibt. Außer dem Marker "flashing" stoppt es jetzt die
eigenen langlaufenden Prozesse: den Dienst node-whisperer über sein
Init-Skript (ihn zu beenden würde procd ihn nur neu starten lassen) und den
Watchdog über `/tmp/hotfix.watchdog.pid` (TERM, eine Sekunde, dann KILL).

Grund: sysupgrade wechselt per pivot in eine Ramdisk und will `/overlay`
freigeben. Ein eigener Prozess, der übrig bleibt, hält es belegt
(`mount ... on /overlay failed: Resource busy`), und Stage 2 kann das Image
dann nicht mehr lesen. Der Knoten rebootet und bleibt auf der alten Firmware,
ohne je in den Flash geschrieben zu haben.

Auf einem R6120 im Feld scheiterten zwei von drei Versuchen auf diese Weise;
der eine, der gelang, unterschied sich nur dadurch, dass `watchdog.sh` von
Hand beendet worden war. Freier Speicher war nicht der Unterschied: 22,9 MB
scheiterten, 23,9 MB gelangen, 13,4 MB scheiterten.

Die periodischen Skripte aus unseren micron.d-Einträgen bleiben absichtlich
unangetastet: Sie laufen Sekunden, micrond ist von `download.d` schon gestoppt,
und eines mitten im Run zu beenden könnte es zwischen `uci set` und
`uci commit` unterbrechen. Scheitert ein Upgrade trotzdem mit "Resource busy",
in Stage 2 herausfinden, welcher Prozess das Overlay tatsächlich hält, statt
auf Verdacht zu beenden.

### Wenn sysupgrade abbricht

Der Autoupdater (und `flash`) ersetzt sich vor dem Flashen durch sysupgrade.
Bricht das ab, etwa weil sich die Einstellungen nicht sichern lassen, rief
bisher niemand `abort.d` auf: Der Knoten lief weiter, aber ohne Netz, WLAN,
micrond und Watchdog, bis jemand den Stecker zog.

`upgrade.d/20neanderfunk-hotfix` startet deshalb `upgrade_rescue.sh`. Das
beobachtet den Prozess des Updaters. Endet der und ist PID 1 weiter `procd`,
wird nicht geflasht (dafür ersetzt sich procd durch `upgraded`). Nach 30 s
Sicherheitsabstand löscht das Skript das Image aus `/tmp` und ruft `abort.d`
auf: Netz, micrond und die übrigen Dienste laufen wieder an, die Marker sind
weg, im Log steht `sysupgrade aborted without flashing`. Hängt sysupgrade
länger als 20 Minuten, wird es vorher beendet. Beginnt das Flashen, beendet
sich das Skript, damit es `/overlay` nicht festhält.

Geprüft am 22.12.2026 auf einem D-Link M60: mit einem sysupgrade, das
abbricht, war der Knoten nach etwa einer Minute wieder am Netz; je ein echtes
Update per Autoupdater und per `flash --hooks` lief unverändert durch.

## Watchdog (Deadman-Switch für micrond)

Jeder andere Check hier läuft aus micrond. Stirbt micrond selbst (Absturz,
OOM-Kill oder gestoppt und nie wieder gestartet), würde auf dem Knoten nichts
mehr das bemerken oder ihn je wieder rebooten. `watchdog.sh` schließt diese
Lücke:

micrond startet es alle `watchdog_interval_min` Minuten (Vorgabe 5). Jede neue
Instanz löst ihre Vorgängerin ab, indem sie ihre eigene PID nach
`/tmp/hotfix.watchdog.pid` schreibt; die Vorgängerin sieht das in ihrem
nächsten Zeitabschnitt und beendet sich. Eine Instanz, die *nicht* innerhalb
des Dreifachen dieses Intervalls abgelöst wird, schließt daraus, dass kein
micrond mehr Jobs startet, und rebootet.

Abgeschaltet (`hotfix.watchdog.disabled`) schreibt jeder Run trotzdem seine
PID, bevor er endet. Ohne das ließ ein Abschalten des Watchdogs zur Laufzeit die
schon laufende Instanz glauben, micrond sei tot, und sie rebootete den Knoten
15 Minuten später (gesehen am 16.10.2026 bei einem Lasttest). Ein Wort wie
`disabled` statt der PID zu schreiben genügt nicht: Die wartende Instanz hält
nicht-numerischen Inhalt für ihre eigene PID und wacht weiter.

Der Wert wird auf die Periode begrenzt, die micrond tatsächlich benutzt; das
Skript liest sie aus seinem eigenen Cron-Eintrag in `/usr/lib/micron.d/hotfix`.
Verstanden werden sowohl `*/5` als auch ein Bereich mit Schrittweite
(`3-59/5`); die Schrittweite ist die Periode. Ein *kleinerer* Wert würde eine
Frist schaffen, die keine Ablösung je einhalten kann, und der Watchdog würde
einen völlig gesunden Knoten alle paar Minuten rebooten; ein größerer wird
beachtet.

Zu der Lage, für die es da ist, gehört Speichermangel, in dem sich kein
Prozess mehr starten lässt, auch kein `sleep`. busybox ash bricht das Skript
dann mit `can't fork` ab. Ein EXIT-Trap fängt das und startet den Knoten neu,
nur mit Builtins: Der Grund geht nach `/dev/kmsg` (taucht in `logread` auf)
und ins Reboot-Log, der Reboot über `/proc/sysrq-trigger`, `s` für sync, `b`
für sofortigen Reboot. In den ersten 10 Minuten nach dem Boot endet das Skript
in diesem Fall nur, damit ein Knoten mit dauerhaft zu wenig RAM nicht im
Minutentakt neu startet. `/sbin/reboot -f` ist nur ein Fallback für Kernel
ohne sysrq.

Der Autoupdater stoppt micrond absichtlich, während er lädt und flasht, und das
darf nicht mit einem toten micrond verwechselt werden. Drei Hooks aus diesem
Paket hinterlassen Marker:

| Hook | Marker | Bedeutung |
| --- | --- | --- |
| `download.d/20neanderfunk-hotfix` | `/tmp/hotfix.autoupdater-running` (Uptime beim Start) | ein Update läuft |
| `upgrade.d/20neanderfunk-hotfix` | `/tmp/hotfix.autoupdater-flashing` | sysupgrade schreibt gleich in den Flash |
| `abort.d/20neanderfunk-hotfix` | entfernt beide | das Update wurde abgebrochen, vor oder in sysupgrade |

Diese Marker fragt `now_reboot()` in `common.sh` ab, deshalb wird **jeder**
Check dieses Pakets zurückgehalten, solange ein Update läuft, und keiner kann
während eines Schreibvorgangs in den Flash rebooten, auch keiner, der mit `-f`
aufgerufen wurde.

Zusätzlich zu den Markern nimmt `autoupdater_busy()` auch den Lock, den der
Autoupdater wirklich benutzt (`/var/lock/autoupdater.lock`,
`flock(LOCK_EX|LOCK_NB)`, über den sysupgrade hinweg gehalten), und sucht nach
den Prozessen `autoupdater` und `sysupgrade`. Der Guard hält also auch, falls
die Hooks einmal nicht laufen.

Die Datei, die hier früher stattdessen geprüft wurde, `/tmp/autoupdate.lock`,
schreibt niemand. Sie kommt in der gesamten Gluon-Historie (5187 Commits, Tags
bis v2014.1) und im Paket-Feed (892 Commits) genau null Mal vor: Sie war nie
ein Gluon-Mechanismus. Sie stammt aus `eulenfunk/packages` Commit `e783d3a`
vom 06.05.2016, vier Monate *bevor* Gluon überhaupt einen Autoupdater-Lock
bekam (`1acb4b1`, 08.09.2016). Einen Tag nach dem Check bekam dieser Feed auch
einen Hook, der die Datei wirklich schrieb (`19d53ae`,
`files/usr/lib/autoupdater/upgrade.d/00lockfile`). Der Hook ging aber verloren,
als 2017 zwei Pakete zusammengelegt wurden (`535b9e3`, endgültig `52685ec`),
während die Checks blieben, und wurde in diesem Zustand in mehrere
Community-Feeds weiterkopiert. Jeder Verweis darauf ist hier entfernt, auch der
Check `stale_lock`, den es nur gab, um eine liegengebliebene Kopie davon zu
bemerken. Die ganze Geschichte steht in `docs/autoupdate-lock-nachlese.md`.

Solange `autoupdater-flashing` existiert, rebootet der Watchdog **nie**: Einen
Schreibvorgang in den Flash zu unterbrechen macht den Knoten zum Brick.
Solange ein Update nur läuft, rebootet er erst, wenn dieser Run
`autoupdater_stale_min` Minuten überschreitet (Vorgabe 300), in der Annahme,
dass der Updater dann hängt, statt zu arbeiten.

```
uci set hotfix.settings.watchdog_interval_min='5'
uci set hotfix.settings.autoupdater_stale_min='300'
uci commit hotfix
```

## Cron-Zeitplan

Die periodischen Jobs dieses Feeds starten zu versetzten Minuten, statt alle
zu `:00` und jeder fünften Minute, wo schon Gluons eigener
`tunneldigger-watchdog` (`*/5`) läuft: `healthcheck.sh` `5-59/7`,
`IfNoWificlient.sh` `14-59/15`, `watchdog.sh` `3-59/5`,
`check_wifi_firmware.sh` `1-59/3`, zusammen mit neanderfunk-linkcheck
(`linkcheck.sh` `2-59/5`, `gateway.sh` `6-59/8`) und neanderfunk-wifi-blackout
(`1-59/10`). Meist laufen höchstens zwei davon in derselben Minute, mit
`check_wifi_firmware.sh` an einzelnen Minuten drei.
`check_eth_tx_stall.sh` läuft jede Minute, endet aber auf fast allen Knoten
nach ein paar Lesevorgängen, ohne einen Prozess zu starten (siehe oben). Es
geht um die Spitzen, nicht um die Load: Auf Knoten mit 32/64 MB drängen
mehrere Shells oder Lua-Interpreter gleichzeitig den Page Cache hinaus.
micrond kennt nur Bereiche mit Schrittweite: `5/7` allein hieße nur Minute 5.

## Manuelle Installation

Wer dieses Paket nicht in der Firmware hat, kann es auf einem Knoten auch von
Hand installieren:

```
ROUTER_IP='<IPv6-Adresse des Knotens>'
LOGIN="root@[$ROUTER_IP]"
git clone https://github.com/Neanderfunk/packages/ -b v2026.1.x
cd packages/neanderfunk-hotfix/
scp -O -r files/* $LOGIN:/
ssh root@$ROUTER_IP "/lib/gluon/upgrade/500-neanderfunk-hotfix; /etc/init.d/micrond reload"
```

`scp -O` ist nötig, weil dropbear auf den Knoten kein SFTP kann und neuere
OpenSSH-Versionen scp sonst über SFTP laufen lassen. Das Upgrade-Skript legt
die Check-Sektionen in `/etc/config/hotfix` an (siehe Konfiguration); ohne
diesen Aufruf fehlen sie. Achtung: `scp` überschreibt dabei eine vorhandene
`/etc/config/hotfix`.

## Platzbedarf

Schätzung (22.11.2026, Build 26112210bro). Methode und Vergleich aller Pakete:
[docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 8 KB im squashfs (xz).
- **RAM, dauerhaft:** etwa 0,2 MB: `watchdog.sh` läuft ständig (samt seinem `sh -c` und `sleep` 0,2 bis 0,23 MB eigener Speicher), dazu 4 KB unter `/tmp`.
- **RAM, kurzzeitig:** `healthcheck.sh` alle 7 min (100 KB), `IfNoWificlient.sh` alle 15 min (Shell, geschätzt ähnlich).

## Lizenz

AGPL-3.0, siehe `LICENSE`.
