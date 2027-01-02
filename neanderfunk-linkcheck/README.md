neanderfunk-linkcheck
=====================

Prüft das Netz um den Knoten herum: Mesh-Nachbarn je Interface,
batman-Interfaces und Bridges, die verschwinden, Ports, die aus ihrer Bridge
fallen, erreichbares batman-Gateway, IPv6-Anycast und öffentliches Präfix. Ziel
ist, abgestürzte oder flappende Treiber an WLAN und Ethernet zu erkennen, auch
wenn der Fehler in der Hardware sitzt. Verliert ein Interface alle Nachbarn,
nachdem es vorher mindestens zwei hatte, folgt im dritten Run ohne Nachbarn
(nach etwa 10 Minuten) ein wifi restart und im vierten (nach etwa
15 Minuten) ein Reboot. Jeder Check ist einzeln abschaltbar. Den Zustand des
Geräts selbst prüft neanderfunk-hotfix.

Außerdem mildert es den Block-Ack-Fehler im mac80211-Mesh: Nach
dem Reboot eines Nachbarn behält ein Knoten manchmal den alten
Stationseintrag samt Block-Ack-Session und verwirft die Unicast-Frames dieses
Nachbarn, während batman ihn über seine OGMs weiter sieht.
`mesh_peer_unicast` löscht dann nur diesen Stationseintrag, statt das WLAN
oder den Knoten neu zu starten (Einzelheiten im Abschnitt zu
`mesh_peer_unicast` unten). Die Ursache behebt der mac80211-Patch in
[gluon-patches-hardware](https://github.com/Neanderfunk/gluon-patches-hardware)
im Kernel; linkcheck deckt die Nachbarn ab, die ihn
noch nicht haben.

So wird ein Interface scharf
----------------------------

Hat das Skript auf einem Link seit dem Boot einmal mindestens zwei
Mesh-Nachbarn gesehen, ist dieses Interface scharf. Den aktuellen Stand zeigen
die Dateien `/tmp/linkcheck.<interface>.<check>.*`.

![Fehlen auf einem Interface alle Nachbarn, meldet linkcheck das zweimal, startet beim dritten Lauf nach etwa 10 Minuten das WLAN neu und beim vierten nach etwa 15 Minuten den Knoten. Voraussetzung sind vorher mindestens zwei Nachbarn.](docs/bilder/strikes.svg)

Fehlen auf einem scharfen Interface alle Nachbarn, zählt jeder Lauf (alle
5 Minuten) einen Strike:

| Strike | Reaktion | Log |
| --- | --- | --- |
| 1 | nur melden | `[<check>] lost neighbours 1st: <interface>.<wert>` |
| 2 | nur melden | `... lost neighbours 2nd: ...` |
| 3 | wifi restart (höchstens einer je Lauf) | `... lost neighbours 3rd: ..., wifi restart` |
| 4 | Reboot | `... lost neighbours 4th: ..., rebooting!` |

Kommt ein Nachbar zurück, sind die Strikes vergessen.

Gezählt wird in der batctl-o-Tabelle nur, solange der jeweilige Link up ist.
Ist der LAN-Link (eth, wan/lan) down, weil das Kabel wirklich gezogen ist,
passiert nichts; erkannt wird nur „Link up, aber keine Nachbarn auf dem
Link“.

Ein WLAN-Interface, das in uci abgeschaltet ist (`disabled` an der Sektion oder
am Radio, auch als Laufzeit-Delta), gilt für `bridge_ports` und
`batinterfaces` nicht als Ausfall: Der ap-timer, der ssid-changer (OWE) und
die WLAN-Taste nehmen es mit Absicht weg.

Checks
------

| Check | was er prüft | Reaktion |
| --- | --- | --- |
| `batadv_neighbours` | direkte batman-Nachbarn je batman-Interface | wifi restart, Reboot |
| `bsses` | Netze, die ein `iw scan` je Radio sieht (ein Radio, das gar keins sieht, ist ein starkes Zeichen für ein totes Radio). Wi-Fi-6-Radios (mt7915, auch MT798x) werden übersprungen, ein Scan unterbricht dort die Mesh-Links. Gescannt wird nur, wenn das Radio still ist, siehe unten | wifi restart, Reboot |
| `batinterfaces` | ein batman-Interface, das da war, ist verschwunden (ohne `mesh-vpn`) | wifi restart, Reboot |
| `batman_originators` | Originators, die über ein batman-Interface erreichbar sind (WLAN-Mesh-Links und `mesh-vpn` sind absichtlich ausgenommen) | wifi restart, Reboot |
| `bridges` | eine Bridge, die da war, ist verschwunden | wifi restart, Reboot |
| `bridge_ports` | ein Port, der zu einer Bridge gehörte, ist herausgefallen | wifi restart, Reboot |
| `mesh_neighbours` | ein WLAN-Mesh-Radio, das >=2 Nachbarn hatte, hat keinen mehr | wifi restart, Reboot |
| `mesh_unicast` | ein WLAN-Mesh-Radio hat Peers im Zustand ESTAB, aber keiner von bis zu dreien beantwortet einen Unicast-ping6 an seine Link-Local-Adresse auf diesem Interface (beobachtet auf MT7986 nach einem Scan: Broadcast und batman-OGMs laufen weiter, Unicast ist nur auf dem gescannten Radio tot, `wifi down; wifi up` behebt es). Scharf nach der ersten Antwort | wifi restart, Reboot |
| `mesh_peer_unicast` | je 802.11s-Peer: ein Peer im Zustand ESTAB, der vorher schon geantwortet hat (oder den batman auf diesem Interface als Nachbarn führt), beantwortet zwei Läufe hintereinander keinen Unicast-ping6 an seine Link-Local-Adresse, während andere Peers auf demselben Radio noch antworten. Siehe unten | `iw dev <mesh> station del <peer>` nur für diesen Peer; nie wifi restart oder Reboot |
| `mesh_batman` | ein Mesh-Interface ist laut netifd up, hängt aber nicht in batman. Siehe unten | Sperre lösen und neu einhängen, Reboot |
| `mesh_vpn` | kein Nachbar über `mesh-vpn`, obwohl das VPN eingeschaltet ist. Siehe unten | tunneldigger, WAN und Port neu, Reboot; nie wifi restart |
| `no_gateway` | 4 Läufe lang kein batman-Gateway in Reichweite (`gateway.sh`) | Reboot |
| `ipv6_anycast` | `::ac1` 3 Läufe mit je 20 Pings nicht erreichbar, in jedem öffentlichen Präfix und im ULA-Präfix der Domain (`gateway.sh`) | Reboot |
| `public_prefix` | br-client hat sein öffentliches IPv6-Präfix verloren, nachdem es eins hatte (`gateway.sh`) | Reboot nach 4 Läufen |

`bsses` scannt nur, wenn es nötig ist, denn der Scan stört: Auf einem
TL-WR1043ND v2 war ein Client dabei 1 bis 1,4 s ohne Verbindung (gemessen am
31.12.2026).

- **Radio in Betrieb:** Hat das Radio in der letzten Minute etwas von einem
  Client oder Mesh-Nachbarn empfangen (`inactive time` in `iw station dump`),
  ist es nicht taub. Dann entfällt der Scan, in der Zusammenfassung steht
  `mesh0.bsses:active`, und offene Strikes sind vergessen.
- **Radio still:** Scan in jedem Lauf wie bisher, mit denselben Strikes.
- **Scharf** wird der Check nur durch einen Scan mit mindestens zwei Netzen, nie
  durch Clients. Sonst würde ein Knoten ohne WLAN in der Umgebung rebooten,
  sobald sein letzter Client geht. Ein Radio in Betrieb scannt deshalb einmal
  nach dem Boot und, solange der Check nicht scharf ist, höchstens einmal je
  Stunde.

Treiber ohne `scan lowpri` (ath10k, mt7615) lehnen den Scan ab. Dort ist `bsses`
wirkungslos, löst aber auch nichts aus.

Alle Aufrufe von `iw` haben eine Grenze von 20 s. Hängt eines an einem
verklemmten Radio fest, geht der Lauf ohne sein Ergebnis weiter, und solange
es hängt, startet linkcheck kein neues (`iw … hangs, skipped` im Log). Die
übrigen Checks laufen weiter.

Ein wifi restart passiert höchstens einmal je Lauf, egal wie viele Checks
darin ihren dritten Strike erreichen. Ein echter Ausfall legt alle Checks
gleichzeitig um. Früher hieß das je Interface ein komplettes
`wifi down`/`wifi up` plus Wartezeit, also minutenlanges Thrashing, bei dem
jeder Restart den vorigen abschnitt, bevor der sich gefangen hatte. Die
Strikes zählen weiter je Check, die Eskalation zum vierten, dem Reboot, bleibt
also gleich.

Die Checks von `batadv_neighbours` bis `mesh_neighbours` folgen derselben
Regel: Ein Check wird erst scharf, wenn er in dieser Laufzeit mindestens 2 von
dem gesehen hat, was er zählt (bei `batinterfaces`, `bridges` und
`bridge_ports` reicht, dass Interface, Bridge oder Port einmal da war), und
erst dann eskaliert der Verlust aller. Ein Knoten, der berechtigt allein steht,
eskaliert deshalb nie. Und weil die Marker in `/tmp` liegen, kostet ein
Ausfall höchstens einen Reboot: Danach ist der Knoten erst wieder scharf, wenn
er wirklich wieder Nachbarn gesehen hat.

`no_gateway`, `ipv6_anycast` und `public_prefix` laufen aus einem zweiten Cron-Eintrag
(`gateway.sh`, alle 8 Minuten) und werden genauso scharf: Nur ein Knoten, der
seit dem Boot mindestens einmal ein Gateway gesehen oder die Anycast-Adresse
erreicht hat, kann wegen ihres Verlusts rebooten. `no_gateway` braucht vier
Fehlschläge hintereinander, etwa eine halbe Stunde. `ipv6_anycast` schickt je
Lauf 20 Echo Requests (Deadline 25 s, eine Antwort reicht) und rebootet nach
drei fehlgeschlagenen Läufen hintereinander, also nach 16 bis 24 Minuten ohne
eine einzige Antwort. Sie fragen, ob das Netz noch funktioniert, nicht
ob dieser Knoten gesund ist, und gehören deshalb hierher.

Die Anycast-Targets sind `<prefix>::ac1` für jedes öffentliche /64 auf
br-client (gelernt aus den Router Advertisements der Supernodes, eins je
Supernode, den der Knoten hört) und zuletzt `::ac1` im ULA-Präfix der Domain
(`prefix6` aus der site.conf). Eine Antwort von einem davon reicht.
Voraussetzung: Die Gateways der Domain tragen `<prefix>::ac1` im öffentlichen
Präfix und `::ac1` im ULA-Präfix der Domain, alle gleich. Die ULA-Adresse hängt
also nicht davon ab, welcher Supernode gerade sein
öffentliches Präfix ankündigt: Nach einem Wechsel findet die Neighbour
Discovery den nächsten, während das alte öffentliche Präfix auf dem Knoten
bleibt, bis seine Lifetime abläuft. Sie kommt zuletzt, damit sie nur dann Zeit
kostet (bis 25 s), wenn kein öffentliches `::ac1` antwortet.

`mesh_peer_unicast` gilt einem anderen Fehler als `mesh_unicast`, gefunden am
25.11.2026 in einer Testdomain: Startet ein Knoten neu, behält ein Nachbar oft
seinen alten Stationseintrag (der Peer Link bleibt ESTAB) samt der alten
Block-Ack-Session. Der neu gestartete Knoten zählt seine Sequenznummern wieder
ab 0, und der Nachbar verwirft dessen Unicast-Frames als alt, bis sie das alte
Reorder Window hinter sich haben. Das sind bis zu 2047 Frames, auf einem
ruhigen Link Stunden. OGMs und Multicast laufen ohne Block Ack, deshalb sieht
batman den Nachbarn weiter. Gemessen: Ein WR1043ND v2 hielt einen 8,5 h alten
Eintrag für einen MR80X v2, der seit 45 Minuten lief. Den Eintrag auf dem
WR1043ND zu löschen brachte Unicast sofort zurück, in 4 von 5 Fällen
innerhalb eines Laufs. Löschen auf dem neu gestarteten Knoten hilft nicht,
solange die Nachbarn ein mac80211 ohne "mesh: tear down BA sessions when the
peer link goes down" fahren (Florian Maurer, linux-wireless, in
gluon-patches-hardware `kernel/mac80211-mesh-ba-teardown.sh`): Der Nachbar
behält seine alte Session über das erneute Peering hinweg. Hat der Nachbar
den Patch, heilt das Löschen auf jeder der beiden Seiten.

Höchstens ein Löschen je Peer in 30 Minuten und drei je Lauf. Bleiben drei
Löschungen ohne Antwort, wartet der Check bei diesem Peer 6 Stunden statt
30 Minuten; die erste Antwort setzt das zurück. Dann liegt es nicht an einer
alten Sitzung, meist ist die Strecke einseitig: Auf einem Testknoten waren es
106 vergebliche Löschungen in fünf Tagen. Ein Radio, auf
dem gar kein Peer antwortet, bleibt `mesh_unicast` überlassen. Jedes Löschen
geht mit dem Alter des Stationseintrags und der Zahl stummer Läufe ins Log,
und der nächste Lauf meldet, ob der Peer wieder antwortet.

### VPN-Uplink weg (`mesh_vpn`)

Bis Version 5 zählte `mesh-vpn` bei `batinterfaces` und `batman_originators`
mit. Verschwand es, startete linkcheck das WLAN neu. Das heilt keinen Uplink und
trennt die Nachbarn, über die der Knoten noch am Netz hängt. Seit Version 6
gibt es dafür eigene Stufen, höchstens eine je Lauf:

| Stufe | VPN lief seit dem Boot schon (`lost` im Log) | VPN lief noch nie (`never up`) |
| --- | --- | --- |
| melden | beim ersten Lauf ohne VPN | - |
| tunneldigger beenden, Reste wegräumen, neu starten | nach 10 min (`vpn_tunneldigger_min`) | - |
| WAN neu (DHCP von vorn) | nach 15 min (`vpn_wan_min`) | 15 min nach dem Boot, dann alle 60 min (`vpn_wan_repeat_min`) |
| WAN-Port aus und wieder an | nach 20 min (`vpn_port_min`) | 20 min nach dem Boot, einmal |
| Reboot | nach 30 min (`vpn_reboot_min`), frühestens 60 min nach dem Boot (`reboot_uptime_min`) | nie |

- **Ohne vorheriges VPN kein Reboot.** Dann ist meist nichts angeschlossen oder
  das VPN am Anschluss gesperrt. Den tunneldigger startet hier schon Gluons
  tunneldigger-watchdog alle 5 Minuten neu.
- **Nie angefasst** wird ein Tunnel, über den batman einen Nachbarn sieht, und
  ein Knoten, auf dem das VPN ausgeschaltet ist.
- **WAN neu** beendet den DHCP-Client, netifd setzt das Interface dann neu auf.
  Anders als bei `ifup wan` bleibt ein privates WLAN dabei an. Ohne DHCP-Client
  (statisches WAN) kommt `ifup`. Die Stufe entfällt, wenn der WAN-Port keinen
  Link hat. Bei Geräten mit swconfig (etwa Archer C7, TL-WR1043ND) meldet `eth0`
  immer Link, weil dahinter der Switch hängt. Dort fragt der Check die Buchsen
  im Switch ab.
- **Port aus und an** trifft nur Kabelports in `br-wan`, auf denen sonst nichts
  sitzt. Hängt `br-wan` an einem VLAN, entfällt die Stufe, ebenso an einem
  swconfig-Switch ohne Kabel in der WAN-Buchse. Der Link ist nach etwa
  3 Sekunden wieder da.
- Die milden Stufen warten nicht auf `reboot_uptime_min`, sie betreffen nur den
  Uplink, der ohnehin nicht läuft.

Die Zeiten sind gesetzt, nicht gemessen. Alle stehen in `linkcheck.settings`
(Minuten, `0` schaltet eine Stufe ab) und lassen sich auch in der site.conf
vorgeben:

```
uci set linkcheck.settings.vpn_reboot_min='0'   # nie deswegen rebooten
uci commit linkcheck
```

Kommt das VPN zurück, steht im Log, nach wie vielen Sekunden und welche Stufe
zuletzt lief.

### Interface up, aber nicht in batman (`mesh_batman`)

Gluon hängt ein Mesh-Interface in batman ein und nimmt dafür die Sperre
`/var/lock/gluon_bat0.lock`. Stirbt die Shell, die sie hält, bleibt die Sperre
bestehen, und jedes weitere Einhängen wartet für immer: netifd meldet das
Interface als up, batman kennt es nicht. tunneldigger oder WLAN neu zu starten
hilft dagegen nicht.

Der Check zählt je Interface: beim ersten Lauf melden, beim zweiten eine
hängende Sperre lösen und neu einhängen lassen (`ubus call
network.interface.gluon_bat0 renew`), beim dritten Reboot, frühestens nach
`reboot_uptime_min`. Er gilt auch für WLAN und LAN und braucht kein vorheriges
Scharfschalten, denn der Fehler kann seit dem Boot bestehen.

Zum Nachstellen: `lock /var/lock/gluon_bat0.lock`, danach
`/etc/init.d/tunneldigger restart`. `lock -u` gibt die Sperre wieder frei.

### Warum am Ende ein Reboot steht

Auch eine fehlerfreie Firmware braucht ihn: Bei einem Hardwarefehler, etwa
defektem RAM, bringt oft nur ein Neustart den Knoten zumindest vorübergehend
wieder in einen brauchbaren Zustand.

### `mesh_unicast` testen

Um `mesh_unicast` ohne Scan zu testen, die ausgehenden Echo Requests auf einem
Mesh-Interface verwerfen (auf den 2025.1-Images gibt es kein `nft`):
`ip6tables -A OUTPUT -o meshN -p icmpv6 --icmpv6-type echo-request -j DROP`,
und die Regel mit `-D` statt `-A` wieder entfernen.

Konfiguration
-------------

Jeder einzelne Check lässt sich je Knoten abschalten, und die Wartezeit für
Reboots nach dem Boot ist einstellbar. Beides sind uci-Einstellungen, und
beides kann die Community für alle Knoten in der `site.conf` vorgeben.

Einen Check auf einem Knoten abschalten:

```
uci set linkcheck.<check>.disabled='1'
uci commit linkcheck
```

`uci show linkcheck` listet die Namen der Checks. Der Name steht auch in der
Log-Zeile, die vor einem wifi restart oder Reboot den Anlass nennt, z. B.

```
neanderfunk-linkcheck: [bsses] ...
```

Wer einen Knoten per SSH mit `logread -f` beobachtet und ihn rebooten sieht,
liest also direkt an der Syslog-Zeile ab, welchen Check er abschalten kann,
wenn er ihn auf diesem Knoten für einen False Positive hält.

Wartezeit für Reboots nach dem Boot (Minuten, ohne Eintrag 60). Vorher darf
kein Check den Knoten rebooten:

```
uci set linkcheck.settings.reboot_uptime_min='90'
uci commit linkcheck
```

### site.conf

Diese Werte lassen sich für die ganze Community vorgeben.
`/lib/gluon/upgrade/500-neanderfunk-linkcheck` setzt die Werte bei jedem
`gluon-reconfigure`, überschreibt aber nie einen Wert, der auf dem Knoten
schon steht. Ein lokales `uci set` gewinnt also immer gegen die Vorgabe der
Site:

```lua
  linkcheck = {
    check_uptime_min  = 5,                  -- optional, Minuten, Vorgabe 5
    reboot_uptime_min = 60,                 -- optional, Minuten, Vorgabe 60
    vpn_reboot_min    = 30,                 -- optional, ebenso die anderen vpn_*_min
    disabled_checks = { 'bsses' },  -- optional
  },
```

### Zwei Uptime-Thresholds

Sie haben verschiedene Aufgaben und werden getrennt eingestellt:

| unterhalb | was passiert |
| --- | --- |
| `check_uptime_min` (Vorgabe 5 min) | Es läuft gar nichts. Direkt nach dem Boot kommt das Netz meist noch hoch, und "kein Gateway" oder "Anycast antwortet nicht" ist dann kein Fehler. Eine Meldung würde nur unnötig Alarm machen. |
| `reboot_uptime_min` (Vorgabe 60 min) | Die Checks laufen und **melden, was sie finden**, unternehmen aber nichts: kein Reboot, kein wifi restart, kein Neuaufbau des Netzes. Die Log-Zeile sagt das ausdrücklich und nennt den Key, der es zurückgehalten hat. |
| oberhalb beider | Normalbetrieb. |

Solange nichts unternommen wird, bleiben die Checks mit den Stufen aus der
Tabelle oben beim dritten Strike stehen. Ein Problem, das noch besteht, wenn der
Knoten `reboot_uptime_min` überschreitet, wird also sofort behandelt, aber
zuerst mit dem wifi restart; erst wenn der nicht hilft, folgt beim nächsten Lauf
der Reboot. Dasselbe gilt für einen Lauf, in dem gerade ein anderer Check das
WLAN neu startet. Die Checks in `gateway.sh` kennen keinen wifi restart, ihre
Strikes zählen einfach weiter.

Was es loggt, und wie oft
-------------------------

Befunde, also verlorene Nachbarn, eine verschwundene Bridge oder ein
verschwundener Port, ein wifi restart, ein Reboot, gehen jedes einzelne Mal
ins Log. Die Drosselung unten betrifft nur die Zusammenfassung.

Mit der Zusammenfassung am Ende eines Laufs (`batadv.mesh0:1
bridges.br-client:2 ...`) ist es anders: Auf einem Knoten, dem nichts fehlt,
ist das immer wieder dieselbe Information, rund 500 Bytes, alle 5 Minuten.
Gemessen auf einem TL-WR1043ND v2 am 07.09.2026 war dieses Paket der größte
laufende Erzeuger im Log-Buffer: 20956 von 68826 Bytes, 30 %, mehr als jeder
andere Absender außer dem einmaligen Kernel-Boot. Der Buffer ist in Bytes
bemessen (`system.@system[0].log_size`, hier 64 KiB) und reichte kaum zwei
Stunden zurück. Die Wiederholungen verdrängten also genau die Zeilen, die man
nach einem Vorfall sucht.

Die Zusammenfassung geht deshalb nur noch ins Log, wenn sich der State seit
dem letzten Lauf *geändert* hat. "Geändert" heißt, ein Check ist von "hat
etwas" zu "hat nichts" gewechselt oder zurück, nicht dass sich eine Zahl
bewegt hat. Die Rohwerte schwanken in jedem Lauf (Scan-Ergebnisse und
Originator-Zähler gehen um ein paar auf und ab), ein Vergleich würde nie
passen. Verglichen wird deshalb nur, welche Werte null und welche nicht null
sind. Wird die Zusammenfassung geschrieben, dann vollständig, mit den echten
Zahlen.

Ein Knoten bleibt also still, solange alles in Ordnung ist, und meldet sich,
sobald sich wirklich etwas ändert. Damit ein stabiler Knoten nicht ganz
verstummt, wird ein unveränderter State trotzdem einmal je Stunde wiederholt
(einstellbar, Minuten):

```
uci set linkcheck.settings.log_heartbeat_min='30'
uci commit linkcheck
```

Eine zweite Zeile, `on bat if <if> : <n> originators`, ist ganz entfallen:
Dieselbe Zahl steht schon in der Zusammenfassung als
`batman.originators.<if>:<n>`. Das waren je Lauf und Interface zwei Zeilen
für nichts.

Einbinden
---------

Feed einbinden wie im [Feed-README](../README.md#using-this-feed) beschrieben,
danach `neanderfunk-linkcheck` in `site.mk` oder `image-customization.lua`
aufnehmen.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und Vergleich aller Pakete:
[docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 7 KB im squashfs (xz).
- **RAM, dauerhaft:** nur State unter `/tmp`: 50 bis 100 KB (96 KB auf einem TL-WR1043ND v2, davon 52 KB ein WLAN-Scan, der seit Version 5 nur noch bei stillem Radio anfällt), dazu etwa 70 leere Marker-Dateien.
- **RAM, kurzzeitig:** `linkcheck.sh` alle 5 min (124 KB), `gateway.sh` alle 8 min (100 KB).

Geschichte
----------

- Bis 22.12.2026 zählten absichtlich abgeschaltete WLAN-Interfaces als
  Ausfall: Der ap-timer führte nach etwa 15 bis 20 Minuten zum Reboot, und
  danach war das Client-WLAN wieder an.
- Bis 14.10.2026 schickte `ipv6_anycast` 10 Pings je Run und rebootete nach
  vier Runs.
- `no_gateway` und `ipv6_anycast` lagen früher in neanderfunk-hotfix.
- Ab Version 3 kam `mesh_peer_unicast` dazu.
- Bis Version 3 warteten `mesh_unicast` und `mesh_peer_unicast` nur eine Sekunde
  auf eine Antwort. Auf einem überlasteten Kanal (gemessen bis 1,6 s) führte das
  zu unnötigen wifi restarts und Reboots. Seit Version 4 folgt auf eine stumme
  schnelle Probe eine geduldige.
- Bis Version 4 scannte `bsses` jedes Radio in jedem Lauf, auch wenn Clients
  oder Mesh-Nachbarn verbunden waren.
- Bis Version 5 führte ein verschwundenes `mesh-vpn` zu wifi restart und
  Reboot. Seit Version 6 gibt es dafür `mesh_vpn`, neu ist auch `mesh_batman`.
- Bis Version 7 startete `mesh_vpn` auf Geräten mit swconfig das WAN auch ohne
  Kabel jede Stunde neu.
- Bis Version 3 rebootete ein Knoten, dessen Ausfall in der ersten Stunde nach
  dem Boot begann, ohne vorher den wifi restart zu versuchen.

Beispiel aus der Anfangszeit (2016, damals noch als gluon-linkcheck mit
IBSS-Mesh und einer Stufe weniger; WLAN absichtlich abgeschaltet):

    Fri Mar 11 11:25:07 2016 user.notice gluon-linkcheck: batadv.br-wan:4 batadv.ibss0:0 ibss0.neighbours:2 ibss0.wadhoc:13
    Fri Mar 11 11:30:07 2016 user.notice gluon-linkcheck: batadv.br-wan:4 batadv.ibss0:0 ibss0.neighbours:2 ibss0.wadhoc:13
    Fri Mar 11 11:35:07 2016 user.notice gluon-linkcheck: batadv.br-wan:4 batadv.ibss0:0 ibss0.neighbours:2 ibss0.wadhoc:11
    Fri Mar 11 11:40:05 2016 user.notice gluon-linkcheck: lost neighbours ibss0.neighbours.
    Fri Mar 11 11:40:05 2016 user.notice gluon-linkcheck: lost neighbours ibss0.wadhoc.
    Fri Mar 11 11:40:05 2016 user.notice gluon-linkcheck: batadv.br-wan:4 ibss0.neighbours:0 ibss0.wadhoc:0
    Fri Mar 11 11:45:06 2016 user.notice gluon-linkcheck: still no neighbours ibss0.neighbours, wifi restart
    Fri Mar 11 11:45:06 2016 user.notice gluon-linkcheck: still no neighbours ibss0.wadhoc, wifi restart
    Fri Mar 11 11:45:06 2016 user.notice gluon-linkcheck: batadv.br-wan:4 ibss0.neighbours:0 ibss0.wadhoc:0
    Fri Mar 11 11:50:05 2016 user.notice gluon-linkcheck: 2nd time no neighbours ibss0.neighbours, rebooting!
    packet_write_wait: Connection to <knoten-ip> port 22: Broken pipe

Lizenz
------

BSD-2-Clause, siehe `LICENSE`.
