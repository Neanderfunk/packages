# neanderfunk-hotfix

Micrond-Jobs, die Zustände erkennen und umgehen, aus denen ein Knoten sonst
nicht von selbst herauskommt. Alles hier betrifft den Zustand *dieses
Geräts*. Fragen zum Netz drumherum (gibt es noch ein batman-Gateway, sind die
Mesh-Nachbarn weg, ist ein Interface aus seiner Bridge gefallen) gehören zu
neanderfunk-linkcheck und werden hier bewusst nicht doppelt geprüft.

Diese Fassung für die Sackgasse (Gluon 2021.1, OpenWrt 19.07) ist ein Port
aus `v2025.1.x`. Die Checks `wifi_firmware` (mt76) und `eth_tx_stall`
(mtk_soc_eth) gibt es hier nicht: Beide betreffen Hardware, die in der
Sackgasse nicht vorkommt. Beschrieben sind sie in der README des Branches
[v2025.1.x](https://github.com/Neanderfunk/packages/blob/v2025.1.x/neanderfunk-hotfix/README.md).

### Schutzprüfungen

Bevor ein Check irgendetwas tun darf:

- Läuft gerade ein Autoupdater-Run: Abbruch. Erkannt an den Markern, die die
  eigenen Hooks dieses Pakets in `/usr/lib/autoupdater/*.d` hinterlassen,
  zusätzlich am Lock, den der Autoupdater wirklich hält
  (`/var/lock/autoupdater.lock`, bleibt über den sysupgrade erhalten), und an
  den Prozessen `autoupdater`/`sysupgrade`. Einen hängenden Run behandelt
  `autoupdater_stale_min` des Watchdogs, kein eigener Check.

- Uptime unter `hotfix.settings.reboot_uptime_min` (Vorgabe 60 Minuten):
  Der Befund wird nur gemeldet; `kernel_bug` und `watchdog` warten nicht. Ein
  Knoten muss Gelegenheit haben, hochzukommen und seine Nachbarn
  zu finden, bevor ihn wieder etwas rebootet.

### Worauf es schaut

- tödlich verletzte Zustände von batman-adv (ksoftirqd /
  Speicherallokationsfehler)
- tödlich verletzte Zustände des atheros-Treibers (Speicherallokationsfehler)
- zu viele l2tp-Instanzen von tunneldigger (Neustarts, ohne die alten
  abzuräumen; sonst stundenlanges langsames Sterben)
- AP-Interfaces, die der laufende hostapd gar nicht bedient
- hostapd, dessen DFS-Prüfung fehlschlägt
- `/tmp` fast voll (tmpfs): Ohne Platz dort scheitern Checks und uci-Deltas
- ein AP, der WLAN-Clients hatte und dann lange alle verloren hat
- br-client ohne Adresse aus dem eigenen (ULA-)`prefix6` der Site: Der
  Knoten mesht, kann aber weder seine Statusseite zeigen noch Updates holen
- respondd oder dropbear weg: Mit dem System ist etwas sehr Seltsames
  passiert
- ath10k hängt (5 GHz tot)
- der Remote-Syslog-Socket hat eine veraltete oder gar keine Absenderadresse
- micrond selbst stirbt, abgefangen von einem Deadman-Watchdog (siehe unten)

Manuelle Installation
=====================

Ist dieses Paket nicht in der Firmware, lässt es sich auch von Hand auf einen
Knoten bringen:

```
ROUTER_IP='your:node::ip6'
LOGIN="root@[$ROUTER_IP]"
git clone https://github.com/Neanderfunk/packages/ -b v2021.1.x
cd neanderfunk-hotfix/
scp -r files/* $LOGIN:/
ssh $ROUTER_IP "/etc/init.d/micrond reload;"
```

Es braucht neanderfunk-common (`common.sh` lädt dessen Hilfen).

Konfiguration
=============

Jeder einzelne Check lässt sich je Knoten abschalten, und der Reboot-Hold-off
nach dem Boot ist einstellbar. Beides sind UCI-Einstellungen, und beides lässt
sich für die ganze Community aus der `site.conf` vorgeben.

Einen Check auf einem Knoten abschalten:

```
uci set hotfix.<check>.disabled='1'
uci commit hotfix
```

`uci show hotfix` listet die verfügbaren Check-Namen. Angelegt werden sie von
`/lib/gluon/upgrade/500-neanderfunk-hotfix`, nicht ausgeliefert in
`/etc/config/hotfix`: Diese Datei ist ein Conffile und übersteht den
sysupgrade. Eine dort neu hinzugefügte Sektion erreichte einen bestehenden
Knoten also nie, und eine dort entfernte verschwände dort nie. Im Feld
gemessen auf `26090710bro`: Knoten hatten noch `stale_lock` und kein
`wifi_firmware`, und `uci set hotfix.wifi_firmware.disabled='1'` schlug mit
rc=1 fehl, weil uci keine Option in einer fehlenden Sektion setzt. Der
dokumentierte Ausschalter des neuesten Checks funktionierte also nicht. Die
Liste der Checks steht deshalb im Upgrade-Skript und nirgends sonst.

Der Name steht auch im Grund, der vor einem WLAN-Restart oder einem Reboot
geloggt wird, etwa

```
neanderfunk-healthcheck: [load] ...
```

Wer einen Knoten per SSH mit `logread -f` beobachtet und ihn rebooten sieht,
liest also direkt in der Syslog-Zeile, welchen Schlüssel er setzen muss, wenn
er den Check auf seinem Knoten für einen False Positive hält.

Reboot-Hold-off nach dem Boot (Minuten, ohne Wert 60). Vorher darf kein Check
den Knoten rebooten:

```
uci set hotfix.settings.reboot_uptime_min='90'
uci commit hotfix
```

site.conf
---------

Beides lässt sich communityweit vorgeben.
`/lib/gluon/upgrade/500-neanderfunk-hotfix` trägt die Werte bei jedem
`gluon-reconfigure` ein, überschreibt aber nie einen Wert, der am Knoten
schon gesetzt ist. Ein lokales `uci set` gewinnt also immer gegen die
Vorgabe der Site:

```lua
  hotfix = {
    check_uptime_min  = 5,                  -- optional, Minuten, Vorgabe 5
    reboot_uptime_min = 60,                 -- optional, Minuten, Vorgabe 60
    load_per_cpu = 2,                       -- optional, Load-Threshold je Kern (ganze Zahl, Vorgabe 2)
    disabled_checks = { 'load', 'tunneldigger' },  -- optional
  },
```

Zwei Uptime-Thresholds
----------------------

Sie haben verschiedene Aufgaben und werden getrennt gesetzt:

| unterhalb | was passiert |
| --- | --- |
| `check_uptime_min` (Vorgabe 5 min) | Es läuft gar nichts. Direkt nach dem Boot kommt das Netz meist noch hoch, "kein Gateway" oder "Anycast antwortet nicht" ist dann kein Fehler, und es zu melden, würde nur unnötig Alarm machen. |
| `reboot_uptime_min` (Vorgabe 60 min) | Die Checks laufen und **melden, was sie finden**, tun aber nichts: kein Reboot, kein WLAN-Restart, kein Neuaufbau des Netzes. Die Logzeile sagt das ausdrücklich und nennt den Schlüssel, der es zurückhält. |
| über beiden | Normalbetrieb. |

Strikes zählen weiter, während die Reaktion zurückgehalten wird. Ein Problem,
das noch besteht, wenn der Knoten `reboot_uptime_min` überschreitet, wird also
sofort behandelt, statt mit dem Zählen von vorn zu beginnen.

Checks, die nicht warten
------------------------

`reboot_uptime_min` hält bei allen Checks die Reaktion zurück außer bei
`kernel_bug` und dem `watchdog`, aus belegten Gründen, nicht aus Geschmack:

* **`kernel_bug`**: "Kernel bug detected" ist ein `BUG()`/Oops.
  [gluon#680](https://github.com/freifunk-gluon/gluon/issues/680) berichtet,
  dass danach *"any invocation of ip, ifconfig, brctl, batctl etc will result
  in a stuck system"*: keine Selbstheilung, und nur ein Reboot hilft. Dazu
  rufen die anderen Checks hier genau diese Tools auf, ein Knoten in diesem
  Zustand schafft es womöglich nicht einmal mehr, etwas zu melden. Eine Stunde
  Warten bringt nichts und kostet eine Stunde toten Knoten.
* **`watchdog`**: Ein Deadman-Switch mit einer Stunde Gnadenfrist ist kein
  Deadman-Switch. Er hat den Hold-off nie benutzt.

Die anderen behalten ihn bewusst:

* **`ath_malloc`, `ksoftirqd_malloc`**: Das kann auf kleinen Geräten ein
  vorübergehendes OOM *während des Boots* sein. Das OpenWrt-Forum schreibt zu
  `ath: skbuff alloc of size ... failed`, es "could be OOM during peak mem
  consumption while booting, but it may look ok later on". Sofort zu reagieren,
  würde einen 32-MiB-Knoten bei jedem Boot in eine Reboot-Schleife schicken.
  Beides kehrt außerdem wieder (im Freifunk-Forum alle 5 bis 10 Sekunden ein
  page allocation failure), durch Warten geht also nichts verloren, und der
  Knoten humpelt, statt sofort zu sterben.
* **`load`**: Direkt nach dem Boot ist die Last berechtigt hoch, und der
  15-Minuten-Durchschnitt ist erst aussagekräftig, wenn der Knoten eine Weile
  läuft.

`load` liest den 15-Minuten-Durchschnitt (Feld 3 von `/proc/loadavg`) und
vergleicht ihn mit `hotfix.load.per_cpu` (Vorgabe 2) mal der Zahl der Kerne,
ohne Fork gezählt aus `/sys/devices/system/cpu/online`. Für einen Reboot
braucht es zwei Healthcheck-Runs hintereinander darüber. Bis 14.09.2026 war
es fest "über 2", unabhängig von den Kernen, schon beim ersten Treffer, und
die Meldung sprach vom 5-Minuten-Durchschnitt. Das rebootete einen
Dual-Core-MT7981 (NWA50AX Pro) in einem Lasttest mit neun wget-Schleifen und
uhttpd, also berechtigter Last im User-Space, 1-Minuten-Last 1.5 bis 3.1.
Single-Core-Geräte behalten den Threshold 2, jetzt mit der Bestätigung. Je
Knoten:

```
uci set hotfix.load.per_cpu='3'
uci commit hotfix
```

Je Knoten in beide Richtungen änderbar:

```
uci set hotfix.load.immediate='1'        # sofort reagieren
uci set hotfix.kernel_bug.immediate='0'  # warten wie die anderen
uci commit hotfix
```

Unterhalb von `check_uptime_min` läuft gar nichts, auch die sofortigen Checks
nicht.

Checks
------

| Check | was er tut | Reaktion |
| --- | --- | --- |
| `kernel_bug` | "Kernel bug" im dmesg (Gluon-Issue #680) | Reboot |
| `ath_malloc` | Allokationsfehler des ath-Treibers im dmesg | Reboot |
| `ksoftirqd_malloc` | page allocation failures des Kernels im dmesg | Reboot |
| `hostapd_pids` | AP-Interfaces, die der laufende hostapd nicht bedient, siehe unten | WLAN-Restart |
| `dfs_failcheck` | hostapd, dessen DFS-Prüfung fehlschlägt | WLAN-Restart |
| `tunneldigger` | zu viele tunneldigger-Watchdogs/-Instanzen | Reboot |
| `br_client_ipv6` | br-client ohne Adresse aus dem Prefix der Site | Reboot |
| `load` | 15-Minuten-Last über `hotfix.load.per_cpu` x Kerne (Vorgabe 2 x Kerne) in zwei Runs hintereinander (~7 min) | Reboot |
| `tmp_full` | `/tmp` zu mindestens `hotfix.tmp_full.max_percent` belegt (Vorgabe 80 %) in zwei Runs hintereinander (~7 min). Normal sind 1 bis 2 %. Der größte Eintrag steht in der Meldung und im Reboot-Log. Wer große Dateien nach `/tmp` legt, etwa einen Mitschnitt, schaltet den Check vorher ab | Reboot |
| `respondd` | respondd läuft nicht | Reboot |
| `dropbear` | dropbear läuft nicht | Reboot |
| `no_wifi_clients` | Clients waren da und sind dann alle verschwunden | WLAN-Restart |
| `ath10k_rxhang` | ath10k-RX-Ring kaputt oder Firmware-Restart-Schleife, 5 GHz hängt | Reboot |
| `logremote` | Remote-Syslog-Socket mit veralteter oder ohne Absenderadresse, siehe unten | Restart der logread-Instanz |
| `watchdog` | Deadman-Switch für micrond selbst, siehe unten | Reboot |

hostapd bedient ein AP-Interface nicht (`hostapd_pids`)
-------------------------------------------------------

`check_hostapd.sh` nimmt jede nicht abgeschaltete `wifi-iface`-Sektion mit
`mode='ap'` und stellt je Interface drei Fragen:

1. Kennt der laufende hostapd dieses BSS überhaupt? `ubus call
   hostapd.<ifname> get_status` muss antworten, und zwar mit `ENABLED`.
2. Hängt sein Radio in "down und pending" (`wifi status`)?
3. Ist das Interface im Master-Mode, aber ohne Kanal (`iwinfo`)?

Drei Fehlschläge hintereinander bei einer der Fragen lösen einen WLAN-Restart
aus. `ACS`, `HT_SCAN`, `DFS` und `COUNTRY_UPDATE` sind Übergangs-States und
zählen weder als bestanden noch als Fehlschlag. Eine DFS-Messung, die zehn
Minuten dauern kann, sammelt also nie Strikes.

Ein Interface wird ganz übersprungen, vor allen drei Fragen, wenn es nichts zu
bedienen gibt:

| Lage | was passiert |
| --- | --- |
| Der Knoten hat gar kein WLAN | `uci show wireless` schlägt fehl, die Schleife läuft nie. Gemessen an einem EdgeRouter X: 0,06 s, keine Marker, keine Logzeile |
| Die `wifi-iface`-Sektion ist `disabled` | übersprungen; so schaltet Gluon ein Client- oder Mesh-Interface ab |
| Das `wifi-device` ist `disabled` | übersprungen |
| netifd meldet das Radio als `disabled` | übersprungen |
| netifd kennt das Radio gar nicht | übersprungen |

Die letzten drei sind wichtig: Ein abgeschaltetes Radio hat kein BSS. Frage 1
hielte das für einen Fehler und startete das WLAN alle 30 Minuten neu, was ein
abgeschaltetes Radio nicht zurückbringt. Ein Radio, von dem netifd nichts
weiß, ist auch kein hostapd-Problem; dafür sind `bsses` und
`mesh_neighbours` in neanderfunk-linkcheck da.

Die Unterscheidung ist bewusst nicht "gibt es das BSS", sondern "gibt es das
BSS, *obwohl sein Radio läuft*". Am Knoten gegen eine gebastelte Konfiguration
geprüft: Ein AP-Interface auf einem unbekannten Radio bleibt still, ein
AP-Interface auf dem laufenden Radio, dessen BSS hostapd nicht kennt, sammelt
Strikes und startet neu.

Der Name ist historisch, und der Check tat früher etwas ganz anderes: Er las
aus jeder hostapd-Kommandozeile `-B` (Konfigdatei, daraus der phy) und `-P`
(PID-Datei) und verglich die PID-Datei mit dem laufenden Prozess. Unter
Gluon 2025.1 (OpenWrt ab 21.02) läuft das ins Leere, weil dort statt eines
hostapd je phy ein einziger globaler läuft:

```
/usr/sbin/hostapd -s -g /var/run/hostapd/global
```

Der hat weder `-B` noch `-P`, also fand das `ps | grep hostapd | grep .pid`,
das das Skript fütterte, nichts. Gemessen an einem Knoten auf `26090710bro`:
null Treffer. Das Skript wurde nie aufgerufen, und damit auch die Fragen 2
und 3 nicht. Der uci-Schlüssel heißt mit Absicht weiter `hostapd_pids`: Ihn
umzubenennen, würde den Check auf jedem Knoten still wieder einschalten, auf
dem jemand `hotfix.hostapd_pids.disabled='1'` gesetzt hat.

Der Check nimmt bewusst **nicht** `/var/run/hostapd/<ifname>` als Signal. Auf
allen drei untersuchten Knoten lag in diesem Verzeichnis nur der Socket des
zweiten Radios plus `global`; `client0` hatte dort keinen Socket, obwohl sein
ubus-Objekt einwandfrei antwortete.

Ein WLAN-Restart durch diesen Check hat einen Cooldown, Vorgabe 30 Minuten.
Ohne ihn würde eine Sektion, deren Radio nie hochkommt (kaputte Hardware, ein
phy, der beim Probe scheitert), das WLAN für immer etwa dreimal pro Stunde neu
starten und jedes Mal die Clients auf beiden Radios hinauswerfen, ohne etwas
zu beheben.

```
uci set hotfix.settings.hostapd_cooldown_min='60'
uci commit hotfix
```

Remote-Syslog-Socket (`logremote`)
----------------------------------

Ist `system.@system[0].log_ip` gesetzt, verbindet `logread -r` seinen
UDP-Socket genau einmal, beim Start, und beim Boot ist das zu früh. Entweder
scheitert das `connect()` still, und logread läuft weiter, ohne je zu senden,
oder es gelingt mit der Absenderadresse, die es in dem Moment gab, meist nur
die ULA der Domain, bevor der öffentliche Prefix per Router Advertisement
kommt. Pakete von einer ULA an eine öffentliche Adresse verwirft der
Supernode. Gesehen am 15.09.2026 an 13 Geräten einer Testinstallation und an
einem MERCUSYS MR90X nach ihrem Firmware-Update: Es kam nichts an, `logread`
behauptete "connected". Dasselbe passiert, wenn sich der öffentliche Prefix
später ändert (Übernahme durch einen anderen Supernode). Die procd-Instanz
`logremote` hat kein Respawn.

Jeder Healthcheck-Run (`*/7`) vergleicht die Absenderadresse des
logread-Sockets (`netstat -anup`) mit der, die der Kernel jetzt wählen würde
(`ip route get <log_ip>`). Weichen sie ab oder gibt es keinen Socket, wird nur
die Instanz `logremote` neu gestartet: Der logread-Prozess wird beendet, und
`/etc/init.d/log start` holt ihn zurück. Kein Reboot, `logd` und sein Puffer
bleiben. Ohne Route zu `log_ip` (kein Uplink) tut er nichts, und ein Hostname
statt einer Adresse bleibt unberührt. Knoten ohne `log_ip`, also fast alle,
starten dafür keinen Prozess: `/etc/config/system` wird mit `read` gelesen.

ath10k hängt (`ath10k_rxhang`)
------------------------------

Zwei Fehlerbilder des ath10k (qca988x/qca9887, das 5-GHz-Radio etwa im Archer
C7 und C25). Beide lassen 5 GHz tot zurück, ohne Selbstheilung, beide traten
unter WLAN-Last mit `vm.min_free_kbytes=2048` auf und nie mit 8192 (C25,
15./16.09.2026, unter Gluon 2025.1).

**`rxring`**: `ath10k_pci ...: rx ring became corrupted: -5`. Der ath10k füllt
seine RX-DMA-Ringpuffer im Interrupt-Kontext mit `GFP_ATOMIC` nach. Ist die
atomare Reserve unter Last zu klein, geht der Ring kaputt, und der Chip hängt.
Ein `wifi`-Restart brachte ihn nicht zurück (das Interface verschwand), nur
ein Reboot; dreimal nachgestellt. **Eine Zeile reicht als Auslöser**, der Ring
repariert sich nicht selbst.

**`fwloop`**: `ath10k_pci ...: failed to send pdev bss chan info request,
restarting hardware`, gefolgt von `already restarting`, etwa alle 9 Sekunden
wiederholt. Die Chip-Firmware stürzt ab, und der Restart des Treibers wird nie
fertig. Hier **zählt** der Check: Ein einzelnes `restarting hardware` kann ein
Einzelfall sein, von dem sich der Treiber erholt. Erst ab
`hotfix.settings.ath10k_restart_min` Vorkommen (Vorgabe 3) im Ringpuffer gilt
es als Schleife.

Die Reboot-Meldung nennt, welcher Fall es war (`rxring:` oder `fwloop:`), damit
in einer späteren Auswertung von `reboot.log` nicht nur "ath10k" steht.

Wie bei den anderen dmesg-Checks: Nach dem Reboot ist der Ringpuffer leer,
also keine Schleife, und `reboot_uptime_min` gilt, damit ein Gerät, das den
Fehler direkt beim Boot wirft, nicht in eine Reboot-Schleife gerät. Auf
Geräten ohne ath10k trifft keines der beiden Muster je zu. mt76-Zeilen mit
"restarting hardware" auch nicht, weil beide Muster `ath10k` in derselben
Zeile verlangen.

Limit des Checks: Während des `fwloop` am 16.09. wurde der Knoten später ganz
unerreichbar, serielle Konsole still, kein Netz. Der Hardware-Watchdog (procd
hält `/dev/watchdog`, 30 s Timeout, alle 5 s gefüttert) schlug **nicht** an,
es war also kein Kernel-Freeze: procd lief weiter und fütterte, während
Konsole, Netz und WLAN tot waren. Auch micrond kam nicht mehr dran, in diesem
Endzustand kann der Check also nichts tun. Er muss die Restart-Schleife
erwischen, solange das System noch lebt.

Vor dem Flashen: die eigenen Prozesse gehen aus dem Weg
-------------------------------------------------------

`files/usr/lib/autoupdater/upgrade.d/20neanderfunk-hotfix` läuft direkt
bevor sysupgrade schreibt. Außer dem Marker "flashing" beendet es die eigenen
langlaufenden Prozesse: den Watchdog über `/tmp/hotfix.watchdog.pid` (TERM,
eine Sekunde, dann KILL) und, falls installiert, den Dienst
node-whisperer über sein Init-Skript (in der Sackgasse gibt es ihn nicht).

Grund: sysupgrade wechselt per pivot in eine Ramdisk und will dabei
`/overlay` freigeben. Ein Prozess von uns, der überlebt, hält es fest
(`mount ... on /overlay failed: Resource busy`), und stage2 kann das Image
dann nicht mehr lesen. Der Knoten rebootet und bleibt auf der alten Firmware,
ohne je den Flash beschrieben zu haben.

An einem R6120 im Feld scheiterten so zwei von drei Versuchen; der
erfolgreiche unterschied sich nur dadurch, dass `watchdog.sh` von Hand
beendet worden war. Am freien Speicher lag es nicht: 22,9 MB scheiterte,
23,9 MB ging, 13,4 MB scheiterte.

Die periodischen Skripte aus unseren micron.d-Einträgen bleiben bewusst
unberührt: Sie laufen Sekunden, micrond ist durch `download.d` schon
angehalten, und einen davon mitten im Run zu beenden, könnte ihn zwischen
`uci set` und `uci commit` unterbrechen. Scheitert ein Upgrade trotzdem mit
"Resource busy", in stage2 herausfinden, welcher Prozess das Overlay
wirklich hält, statt auf Verdacht zu beenden.

Wenn sysupgrade abbricht
------------------------

Der Autoupdater ersetzt sich vor dem Flashen durch sysupgrade. Bricht das ab,
etwa weil sich die Einstellungen nicht sichern lassen, rief bisher niemand
`abort.d` auf: Der Knoten lief weiter, aber ohne Netz, WLAN, micrond und
Watchdog, bis jemand den Stecker zog.

`upgrade.d/20neanderfunk-hotfix` startet deshalb `upgrade_rescue.sh`. Das
beobachtet den Prozess des Updaters. Endet der und ist PID 1 weiter `procd`,
wird nicht geflasht (dafür ersetzt sich procd durch `upgraded`). Nach 30 s
Sicherheitsabstand löscht das Skript das Image aus `/tmp` und ruft `abort.d`
auf: Netz, micrond und die übrigen Dienste laufen wieder an, die Marker sind
weg, im Log steht `sysupgrade aborted without flashing`. Hängt sysupgrade
länger als 20 Minuten, wird es vorher beendet. Beginnt das Flashen, beendet
sich das Skript, damit es `/overlay` nicht festhält.

Geprüft am 22.12.2026 auf einem TL-WR841N v9 (32 MB RAM): Mit einem
sysupgrade, das abbricht, waren Netz, WLAN und Dienste nach etwa 75 s wieder
da und das Image gelöscht. Ein echtes Update per Autoupdater lief mit dem
Skript unverändert durch. Dort geprüft ist auch der Watchdog ohne freie
Prozesse: Neustart nach gut 15 s, der Grund stand danach in `reboot.log`.

Watchdog (Deadman-Switch für micrond)
-------------------------------------

Alle anderen Checks hier laufen aus micrond. Stirbt micrond selbst (Absturz,
OOM-Kill oder angehalten und nie wieder gestartet), würde auf dem Knoten
nichts mehr das bemerken oder ihn je wieder rebooten. `watchdog.sh` schließt
diese Lücke:

micrond startet ihn alle `watchdog_interval_min` Minuten (Vorgabe 5). Jede
neue Instanz löst ihre Vorgängerin ab, indem sie ihre eigene pid in
`/tmp/hotfix.watchdog.pid` schreibt; die Vorgängerin sieht das in ihrem
nächsten Zeitabschnitt und beendet sich. Eine Instanz, die *nicht* binnen des
Dreifachen dieses Intervalls abgelöst wird, schließt daraus, dass kein micrond
mehr Jobs startet, und rebootet.

Abschalten zur Laufzeit (`uci set hotfix.watchdog.disabled=1`) geht ohne
Reboot: Auch abgeschaltet trägt jeder neue Run seine pid ein, bevor er sich
beendet, und löst so die laufende Instanz ab. Bis Dezember 2026 fehlte das
hier; die vorher gestartete Instanz sah dann weiter ihre eigene pid, hielt
micrond nach der Deadline für tot und rebootete den Knoten nach etwa 15
Minuten (übernommen aus `v2025.1.x`).

Der Wert wird auf die Periode begrenzt, die micrond tatsächlich verwendet;
das Skript liest sie aus seinem eigenen Cron-Eintrag in
`/usr/lib/micron.d/hotfix`. Verstanden werden `*/5` und ein Bereich mit
Schrittweite (`3-59/5`); die Schrittweite ist die Periode. Ein *kleinerer* Wert
ergäbe eine Deadline, die keine Ablösung je erreicht, und der Watchdog würde
einen gesunden Knoten alle paar Minuten rebooten; ein größerer wird
übernommen.

Zu der Lage, für die es ihn gibt, gehört Speichermangel, in dem sich kein
Prozess mehr starten lässt, auch kein `sleep`. busybox ash bricht das Skript
dann mit `can't fork` ab. Ein EXIT-Trap fängt das und startet den Knoten neu,
nur mit Builtins: Der Grund geht nach `/dev/kmsg` (taucht in `logread` auf)
und ins Reboot-Log, der Reboot über `/proc/sysrq-trigger`, `s` für sync, `b`
für sofortigen Reboot. In den ersten 10 Minuten nach dem Boot endet das Skript
in diesem Fall nur, damit ein Knoten mit dauerhaft zu wenig RAM nicht im
Minutentakt neu startet. `/sbin/reboot -f` ist nur der Fallback für Kernel
ohne sysrq.

Der Autoupdater hält micrond berechtigt an, während er lädt und flasht, und
das darf nicht für einen toten micrond gehalten werden. Drei Hooks dieses
Pakets hinterlassen Marker:

| Hook | Marker | Bedeutung |
| --- | --- | --- |
| `download.d/20neanderfunk-hotfix` | `/tmp/hotfix.autoupdater-running` (Uptime beim Start) | ein Update läuft |
| `upgrade.d/20neanderfunk-hotfix` | `/tmp/hotfix.autoupdater-flashing` | sysupgrade beschreibt gleich den Flash |
| `abort.d/20neanderfunk-hotfix` | entfernt beide | das Update wurde abgebrochen, vor oder in sysupgrade |

Diese Marker fragt `now_reboot()` in `common.sh` ab. **Jeder** Check dieses
Pakets wird also zurückgehalten, solange ein Update läuft, und keiner kann
während eines Flash-Schreibvorgangs rebooten, auch nicht mit `-f`.

Zusätzlich zu den Markern nimmt `autoupdater_busy()` auch den Lock, den der
Autoupdater wirklich benutzt (`/var/lock/autoupdater.lock`,
`flock(LOCK_EX|LOCK_NB)`, über den sysupgrade gehalten), und sucht nach den
Prozessen `autoupdater` und `sysupgrade`. Der Schutz hält also auch, falls die
Hooks einmal nicht laufen.

Die Datei, die hier früher stattdessen geprüft wurde, `/tmp/autoupdate.lock`,
schreibt niemand. Sie kommt in der gesamten Gluon-Historie (5187 Commits, Tags
bis v2014.1) und im Paketfeed (892 Commits) genau null Mal vor: Sie war nie ein
Gluon-Mechanismus. Sie stammt aus `eulenfunk/packages`, Commit `e783d3a` vom
06.05.2016, vier Monate *bevor* Gluon überhaupt einen Autoupdater-Lock bekam
(`1acb4b1`, 08.09.2016). Einen Tag nach dem Check bekam dieser Feed auch einen
Hook, der die Datei wirklich schrieb (`19d53ae`,
`files/usr/lib/autoupdater/upgrade.d/00lockfile`). Der Hook ging aber
verloren, als 2017 zwei Pakete zusammengelegt wurden (`535b9e3`, schließlich
`52685ec`), während die Checks blieben, und wurde in diesem Zustand in mehrere
Community-Feeds weiterkopiert. Jeder Bezug darauf ist hier entfernt,
einschließlich des Checks `stale_lock`, den es nur gab, um eine liegen
gebliebene Kopie zu bemerken. Die ganze Geschichte steht in
[docs/autoupdate-lock-nachlese.md](https://github.com/Neanderfunk/packages/blob/v2025.1.x/docs/autoupdate-lock-nachlese.md)
im Branch v2025.1.x.

Solange `autoupdater-flashing` existiert, rebootet der Watchdog **nie**: Ein
unterbrochener Flash-Schreibvorgang macht aus dem Knoten einen Brick. Läuft
nur ein Update, rebootet er erst, wenn dieser Run `autoupdater_stale_min`
Minuten (Vorgabe 300) überschreitet, in der Annahme, dass der Updater dann
hängt, statt zu arbeiten.

```
uci set hotfix.settings.watchdog_interval_min='5'
uci set hotfix.settings.autoupdater_stale_min='300'
uci commit hotfix
```

Cron-Zeitplan
-------------

Die periodischen Jobs dieses Feeds starten zu versetzten Minuten, statt alle
zu `:00` und zu jeder fünften Minute, wo schon Gluons eigener
`tunneldigger-watchdog` (`*/5`) läuft: `healthcheck.sh` `5-59/7`,
`IfNoWificlient.sh` `14-59/15`, `watchdog.sh` `3-59/5`, zusammen mit
neanderfunk-linkcheck (`linkcheck.sh` `2-59/5`, `gateway.sh` `6-59/8`) und
neanderfunk-wifi-blackout (ab Minute 1). In keiner Minute laufen mehr als
zwei davon. Es geht um die Spitzen, nicht um den Load-Durchschnitt: Auf
32/64-MB-Knoten drängen mehrere Shells oder Lua-Interpreter gleichzeitig den
Page Cache hinaus. micrond kennt nur Bereiche mit Schrittweite: `5/7` allein
hieße nur Minute 5.
