neanderfunk-linkcheck
=====================

Das Skript schaut nach WLAN- und LAN-Mesh-Nachbarn. Ziel ist es, abgestürzte
oder flatternde Treiber auf WLAN und Ethernet zu erkennen, auch auf
Hardware-Ebene.

Seit Version 3 umgeht es außerdem den Block-Ack-Fehler im Mesh von mac80211:
Nach dem Neustart eines Nachbarn behält ein Knoten unter Umständen den alten
Station-Eintrag samt seiner Block-Ack-Session und verwirft die
Unicast-Frames dieses Nachbarn, während batman den Nachbarn über seine OGMs
weiter sieht. `mesh_peer_unicast` löscht dann genau diesen Station-Eintrag,
statt WLAN oder Knoten neu zu starten (Einzelheiten im Abschnitt zu
`mesh_peer_unicast` unten). Gluon 2021.1 (mac80211 4.19) hat den
Kernel-Patch nicht, unter 2021.1 ist linkcheck also die einzige Abhilfe.

Verliert ein Interface alle Nachbarn (nachdem es seit dem letzten Boot schon
2 oder mehr hatte), prüft der Knoten dreimal nach (alle 5 Minuten). Bleibt
das Interface eine "Insel" ohne einen einzigen Nachbarn, rebootet er.

So wird ein Interface scharf geschaltet: Werden auf einem Link (nach dem
Boot) einmal mindestens 2 Mesh-Nachbarn gefunden, geht das Skript für dieses
Interface in den Trigger-Mode.

(Der aktuelle Stand steht in /tmp/linkcheck.$linktype.$interface.)

Im Trigger-Mode schlägt das Fehlen von Nachbarn im WLAN-Mesh Alarm. Fehlen
sie im nächsten Intervall (5 Minuten) und im übernächsten immer noch,
rebootet der Knoten. In der Tabelle von `batctl o` wird die
Insel-Erkennung nur ausgelöst, wenn der jeweilige Link up ist. Ist der
LAN-Link (eth wan/lan) also down ("Kabel wirklich gezogen"), wird nicht
zurückgesetzt. Erkannt wird nur "Link up, aber keine Partner im Link
sichtbar".

Beispiel (WLAN "mit Absicht" abgeschaltet, Log von 2016, damals noch mit
IBSS):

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
    packet_write_wait: Connection to fda0:747e:ab29:9375:6666:b3ff:fede:a7e4 port 22: Broken pipe


Den Feed in der Datei `modules` der Site eintragen (neben `site.conf`):

```
GLUON_SITE_FEEDS="neanderfunk"
PACKAGES_NEANDERFUNK_REPO=https://github.com/Neanderfunk/packages.git
PACKAGES_NEANDERFUNK_BRANCH=v2021.1.x
PACKAGES_NEANDERFUNK_COMMIT=<commit>
```

Dann `neanderfunk-linkcheck` in `site.mk` oder `image-customization.lua`
eintragen. `<commit>` durch einen Commit des Branches `v2021.1.x` ersetzen.
Nutzt die Site schon andere Feeds, `neanderfunk` an das vorhandene
`GLUON_SITE_FEEDS` anhängen, statt es zu ersetzen. Siehe auch
[Feed einbinden](../README.md#feed-einbinden).


Konfiguration
=============

Jeder einzelne Check lässt sich je Knoten abschalten, und der Reboot-Hold-off
nach dem Boot ist einstellbar. Beides sind UCI-Einstellungen, und beides lässt
sich für die ganze Community aus der `site.conf` vorgeben.

Einen Check auf einem Knoten abschalten:

```
uci set linkcheck.<check>.disabled='1'
uci commit linkcheck
```

`uci show linkcheck` listet die verfügbaren Check-Namen. Der Name steht auch
im Grund, der vor einem WLAN-Restart oder einem Reboot geloggt wird, etwa

```
neanderfunk-linkcheck: [bsses] ...
```

Wer einen Knoten per SSH mit `logread -f` beobachtet und ihn rebooten sieht,
liest also direkt in der Syslog-Zeile, welchen Schlüssel er setzen muss, wenn
er den Check auf seinem Knoten für einen False Positive hält.

Reboot-Hold-off nach dem Boot (Minuten, ohne Wert 60). Vorher darf kein Check
den Knoten rebooten:

```
uci set linkcheck.settings.reboot_uptime_min='90'
uci commit linkcheck
```

site.conf
---------

Beides lässt sich communityweit vorgeben.
`/lib/gluon/upgrade/500-neanderfunk-linkcheck` trägt die Werte bei jedem
`gluon-reconfigure` ein, überschreibt aber nie einen Wert, der am Knoten
schon gesetzt ist. Ein lokales `uci set` gewinnt also immer gegen die
Vorgabe der Site:

```lua
  linkcheck = {
    check_uptime_min  = 5,                  -- optional, Minuten, Vorgabe 5
    reboot_uptime_min = 60,                 -- optional, Minuten, Vorgabe 60
    disabled_checks = { 'bsses' },  -- optional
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

Checks
------

| Check | was er tut | Reaktion |
| --- | --- | --- |
| `batadv_neighbours` | direkte batman-Nachbarn je batman-Interface | WLAN-Restart, Reboot |
| `bsses` | Netze, die ein `iw scan` je Radio sieht (ein Radio, das gar keins sieht, ist ein starkes Zeichen für ein totes Radio). wifi6/mt7915-Radios werden übersprungen, der Scan bricht ihre Mesh-Links | WLAN-Restart, Reboot |
| `batinterfaces` | ein batman-Interface, das da war, ist verschwunden | WLAN-Restart, Reboot |
| `batman_originators` | Originators, die über ein batman-Interface erreichbar sind (WLAN-Mesh-Links bewusst ausgenommen) | WLAN-Restart, Reboot |
| `bridges` | eine Bridge, die da war, ist verschwunden | WLAN-Restart, Reboot |
| `bridge_ports` | ein Port, der zu einer Bridge gehörte, ist herausgefallen | WLAN-Restart, Reboot |
| `mesh_neighbours` | ein WLAN-Mesh-Radio, das >=2 Nachbarn hatte, hat keine mehr | WLAN-Restart, Reboot |
| `mesh_unicast` | ein WLAN-Mesh-Radio hat Peers im State ESTAB, aber keiner von bis zu dreien beantwortet einen Unicast-ping6 an seine Link-Local-Adresse auf diesem Interface (gesehen auf MT7986 nach einem Scan: Broadcast und batman-OGMs gehen weiter, Unicast ist auf beiden Radios tot, `wifi down; wifi up` behebt es). Scharf nach der ersten Antwort | WLAN-Restart, Reboot |
| `mesh_peer_unicast` | je 802.11s-Peer: Ein Peer im State ESTAB, der schon einmal geantwortet hat (oder den batman auf diesem Interface als Nachbarn führt), beantwortet in zwei Runs hintereinander keinen Unicast-ping6 an seine Link-Local-Adresse, während andere Peers auf demselben Radio noch antworten. Siehe unten | `iw dev <mesh> station del <peer>` nur für diesen Peer; nie ein WLAN-Restart oder Reboot |
| `no_gateway` | 4 Runs lang kein batman-Gateway in Reichweite (`gateway.sh`) | Reboot |
| `ipv6_anycast` | `::ac1` 3 Runs à 20 Pings lang unerreichbar, in jedem öffentlichen Prefix und im ULA-Prefix der Domain (`gateway.sh`) | Reboot |
| `public_prefix` | br-client hat sein öffentliches IPv6-Prefix verloren, nachdem es eins hatte (`gateway.sh`) | Reboot |

Alle Aufrufe von `iw` in `linkcheck.sh` haben eine Grenze von 20 s. Hängt
eines an einem verklemmten Radio fest, geht der Run ohne sein Ergebnis weiter,
und solange es hängt, startet linkcheck kein neues (`iw … hangs, skipped` im
Log). Die übrigen Checks laufen weiter.

Ein WLAN-Restart passiert höchstens einmal je Run, egal wie viele Checks darin
ihren dritten Strike erreichen. Ein echter Ausfall reißt alle Checks
gleichzeitig mit, und je ein vollständiges `wifi down`/`wifi up` plus
Einschwingzeit pro Interface bedeutete früher minutenlanges Hin und Her,
wobei jeder Restart in den vorigen fuhr, bevor der sich gesetzt hatte. Die
Strikes werden weiter je Check gezählt, die Eskalation zum vierten, dem
Reboot, ist also nicht betroffen.

Die ersten sieben folgen derselben Regel: Ein Check wird erst scharf, wenn er
in dieser Laufzeit mindestens 2 von dem gesehen hat, was er zählt, und erst
dann eskaliert der Verlust aller. Ein Knoten, der berechtigt allein ist,
eskaliert also nie, und weil die Marker in `/tmp` liegen, kostet ein Ausfall
höchstens einen Reboot: Danach ist der Knoten erst wieder scharf, wenn er
wirklich wieder Nachbarn gesehen hat.

`no_gateway` und `ipv6_anycast` laufen aus einem zweiten Cron-Eintrag
(`gateway.sh`, alle 8 Minuten) und werden genauso scharf: Nur ein Knoten, der
seit dem Boot mindestens einmal ein Gateway gesehen oder die Anycast-Adresse
erreicht hat, kann wegen ihres Verlusts rebooten. `no_gateway` braucht vier
Fehlschläge hintereinander, etwa eine halbe Stunde. `ipv6_anycast` schickt je
Run 20 Echo Requests (Deadline 25 s, eine Antwort genügt) und rebootet nach
drei fehlgeschlagenen Runs hintereinander, also nach 16 bis 24 Minuten ohne
eine einzige Antwort (bis 14.10.2026: 10 Pings, vier Runs). Beide lagen
früher in neanderfunk-hotfix; sie fragen, ob das Netz noch funktioniert,
nicht, ob dieser Knoten gesund ist, und gehören deshalb hierher.

Die Anycast-Ziele sind `<prefix>::ac1` für jedes öffentliche /64 auf
br-client (gelernt aus den Router Advertisements der Supernodes, eins je
Supernode, den der Knoten hört) und, zuletzt, `::ac1` im ULA-Prefix der
Domain (`prefix6` aus der site.conf). Eine Antwort von irgendeinem genügt. Die
Supernodes tragen die ULA-Adresse alle gleich (seit 27.10.2026, noch nicht auf
jedem Supernode), sie hängt also nicht davon ab, welcher Supernode gerade
sein öffentliches Prefix ankündigt: Nach einem Wechsel findet Neighbor
Discovery den nächsten, während das alte öffentliche Prefix auf dem Knoten
bleibt, bis seine Lifetime abläuft. Ohne sie zählte ein Knoten, der sein
öffentliches Prefix verloren hatte, das als "Anycast unerreichbar" und
rebootete nach drei Runs. Sie kommt zuletzt, damit sie nur dann Zeit kostet
(bis zu 25 s), wenn kein öffentliches `::ac1` antwortet.


`mesh_peer_unicast` gilt einem anderen Fehler als `mesh_unicast`, gefunden im
Labor am 25.11.2026: Startet ein Knoten neu, behält ein Nachbar oft seinen
alten Station-Eintrag (der Peer-Link bleibt ESTAB) samt der alten
Block-Ack-Session. Der neu gestartete Knoten zählt seine Sequenznummern
wieder ab 0, und der Nachbar verwirft dessen Unicast-Frames als alt, bis sie
am alten Reorder-Fenster vorbei sind: bis zu 2047 Frames, auf einem ruhigen
Link Stunden. OGMs und Multicast gehen ohne Block Ack, batman sieht den
Nachbarn also weiter. Gemessen: Ein WR1043ND v2 hielt einen 8,5 h alten
Eintrag für einen MR80X v2, der seit 45 Minuten lief; den Eintrag auf dem
WR1043ND zu löschen, brachte Unicast sofort zurück, in 4 von 5 Fällen
innerhalb eines Runs. Auf dem neu gestarteten Knoten zu löschen, hilft nicht,
solange die Nachbarn ein mac80211 ohne "mesh: tear down BA sessions when the
peer link goes down" (Florian Maurer, linux-wireless, in
gluon-patches-hardware `kernel/mac80211-mesh-ba-teardown.sh` für Gluon 2025.1)
haben: Der Nachbar behält seine alte Session über das erneute Peering hinweg.
Mit diesem Patch auf dem Nachbarn heilt das Löschen auf beiden Seiten. Gluon
2021.1 (mac80211 4.19) hat den Patch nicht, hier heilt dieser Check also die
Seite, die den alten Eintrag behält, und genau in dieser Lage ist ein
2021.1-Knoten neben einem Knoten, der oft neu startet.

Höchstens ein Löschen je Peer in 30 Minuten und drei je Run. Ein Radio, auf
dem gar kein Peer antwortet, bleibt `mesh_unicast` überlassen. Jedes Löschen
wird mit dem Alter des Station-Eintrags und der Zahl der stillen Runs
geloggt, und der nächste Run loggt, ob der Peer wieder antwortet.

Was es loggt, und wie oft
-------------------------

Befunde (verlorene Nachbarn, eine Bridge oder ein Port weg, ein WLAN-Restart,
ein Reboot) werden jedes Mal geloggt. Daran ist nicht zu rütteln, und nichts
unten ändert das.

Die Zusammenfassung am Ende eines Runs (`batadv.mesh0:1 bridges.br-client:2
...`) ist etwas anderes: Auf einem Knoten, dem nichts fehlt, ist sie immer
wieder dieselbe Information, etwa 500 Bytes, alle 5 Minuten. Gemessen an
einem TL-WR1043ND v2 am 07.09.2026 war dieses Paket der größte laufende
Erzeuger im Log-Buffer: 20956 von 68826 Bytes, 30 %, mehr als jeder andere
Absender außer dem einmaligen Kernel-Boot. Der Buffer ist in Bytes bemessen
(`system.@system[0].log_size`, hier 64 KiB) und reichte kaum zwei Stunden
zurück, diese Wiederholungen verdrängten also genau die Zeilen, die man nach
einem Vorfall sucht.

Die Zusammenfassung wird deshalb nur geschrieben, wenn sich der State seit
dem letzten Run *geändert* hat. "Geändert" heißt, ein Check ging von "hat
etwas" zu "hat nichts" oder zurück, nicht, dass sich eine Zahl bewegt hat. Die
rohen Zahlen schwanken bei jedem Run (Scan-Ergebnisse und Originator-Zähler
gehen um ein paar auf und ab), ein Vergleich stimmte also nie überein. Der
Vergleich nutzt deshalb eine verkürzte Signatur aus null gegen nicht null.
Wird die Zusammenfassung geschrieben, dann vollständig, mit den echten
Zahlen.

Ein Knoten bleibt also still, solange es ihm gut geht, und meldet sich in dem
Moment, in dem sich wirklich etwas ändert. Damit ein stabiler Knoten nicht
ganz verstummt, wird ein unveränderter State trotzdem einmal pro Stunde
wiederholt:

```
uci set linkcheck.settings.log_heartbeat_min='30'
uci commit linkcheck
```

Eine zweite Zeile, `on bat if <if> : <n> originators`, ist ganz entfallen:
Dieselbe Zahl steht schon in der Zusammenfassung als
`batman.originators.<if>:<n>`. Das waren zwei Zeilen je Run und Interface für
nichts.
