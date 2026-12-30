# neanderfunk-shoutbox: Technik

Einzelheiten für alle, die das Paket einsetzen, anpassen oder prüfen. Was die Shoutbox ist und was nicht, steht im [README](../README.md).

## Verhalten

- Läuft auch ohne MeshCore-Modul. Antwortet ein Modul (USB-Companion), kommen die MeshCore-Kanäle dazu, Einstecken genügt. Fehlt es 10 Minuten, verschwinden sie wieder.
  Mit `need_module=1` läuft die Seite nur mit Modul.
- **Antwortet das Modul nicht, startet der Dienst es einmal neu,** über die Steuerleitung am USB. Nach einem Neustart des Routers oder dem Einstecken blieb ein
  Heltec V4 in 3 von 5 Fällen stumm, die Ursache ist offen. Der Neustart half jedes Mal. Erst wenn das Modul wieder geantwortet hat, ist ein weiterer Versuch erlaubt.
- Die Seite lauscht nur auf der ULA des Knotens, TCP-Port 8869. Die Firewall lässt nur das ULA-Netz der Domain zu.
- Die Seite zum MeshCore-Status zeigt keine PIN, kein Adressbuch und keine weiteren Kanäle des Moduls, nur deren Anzahl. Die Position steht dort nur, wenn das
  Modul sie auch aussendet. Gehörte Stationen: nur Repeater und Raum-Server mit Namen.
- Beide Prozesse laufen als Benutzer `shoutbox`, nicht als root. Nachrichten liegen nur in `/tmp/shoutbox` und nie im Log.
- Freie Namen ohne Prüfung. Je Gerät 3 s Abstand und 5 Nachrichten je Minute, lokal 40 je Minute für alle. Über MeshCore gilt je Kanal ein gemeinsamer Abstand
  (Vorgabe 60 s), mit höchstens 5 Wartenden je Kanal und einer Nachricht je Gerät. Ein langsamer Kanal hält einen schnellen nicht auf.
- **Sendezeit:** Nach jeder Nachricht sendet der Router in keinem Kanal, bis ihre Sendedauer höchstens den Anteil `dutycycle` (10 %) ausmacht. Die Dauer rechnet er aus Länge, SF, Bandbreite und
  Coding Rate des Moduls: kurz rund 0,7 s, voll knapp 2 s. Das begrenzt nur, was über die Shoutbox gesendet wird.
- Fehlende Kanäle kommen auf freie Plätze des Moduls. Ist keiner frei, fehlt der Bereich auf der Seite, ohne den ersten Kanal startet nichts. Belegte Plätze und "Public" (Platz 0) bleiben unberührt.
- Mit Scope leiten nur Repeater weiter, die diese Region kennen. Ohne Angabe gilt der Default Scope des Moduls.
- **Länge über MeshCore:** 160 Byte einschließlich `Modulname: Nick: `, für Nick und Text zusammen höchstens 150. Ein kurzer Modulname schafft Platz. Umlaute zählen doppelt.
- Direktnachrichten an das Modul und Nachrichten anderer Kanäle holt der Dienst ab und verwirft sie. Ob das Modul ihren Empfang trotzdem selbst
  bestätigt, ist nicht getestet. Das Modul also nicht nebenbei für anderes nutzen.
- Das Modul bekommt den Standort des Routers, wenn er dort eingetragen und freigegeben ist. Gerundet auf 5 Nachkommastellen, ein Komma
  gilt als Punkt. Bei anderen unbrauchbaren Werten bleibt die Position des Moduls, wie sie ist.
- **Freigabe zurückgenommen oder Standort gelöscht:** Der Dienst löscht die Position auch im Modul, sobald es angeschlossen ist. Er löscht nur, was mit dem
  Standort des Routers übereinstimmt, eine selbst im Modul eingetragene Position bleibt. Nicht erkannt wird ein am Router gelöschter oder geänderter Standort,
  wenn der Router neu startet, bevor der Dienst das Modul wieder erreicht. Dann im Modul selbst löschen. Was andere MeshCore-Geräte schon gehört haben, bleibt dort stehen.
- Name, Funkwerte und Region des Moduls stellt der Dienst ein, siehe [MeshCore-Modul einrichten](#meshcore-modul-einrichten).
- Die Uhr des Moduls wird nur gestellt, wenn der Router selbst Zeit per NTP hat.

## Reichweite

Zwei Ports, damit sich beides getrennt behandeln lässt:

| Port | Wofür | Gedachte Reichweite |
|---|---|---|
| TCP 8869 | die Seite, damit auch Lesen und Senden in den MeshCore-Kanälen | die eigene Mesh-Wolke |
| UDP 8080 | Domainfunk zwischen den Shoutboxen | die ganze Domain, auch über die Supernodes |

**Der Router selbst begrenzt die Seite nur auf die Domain,** nicht auf die Wolke. Das macht der Supernode, indem er TCP 8869 zwischen den Tunneln verwirft.
Beim Neanderfunk ist diese Regel seit dem 29.12.2026 auf allen Supernodes geladen. Ohne sie erreicht die ganze Domain die Seite. Regeln und Beispiele: [Supernodes](supernode.md).
Wer den Port am Knoten ändert, umgeht die Regel. Wählt batman-adv zwischen zwei Routern derselben Wolke den Weg über einen Tunnel, ist die Seite dort ebenfalls zu.

Bis Paketversion 2 lag auch die Seite auf Port 8080.

## Größe

Gemessen am 29.12.2026 mit den Quelldateien: 15 Dateien, rund 100 KiB, im Image (squashfs, xz) rund 35 KiB.
Dazu kommt `ucode-mod-socket` (54 KiB installiert, im Image rund 18 KiB, gemessen auf MIPS), das im normalen Image fehlt. Der USB-Treiber `kmod-usb-acm` ist keine Abhängigkeit: Er steckt schon in den Images, die USB-Pakete bekommen, und wird ohne USB nicht gebraucht.

**RAM,** gemessen am 29.12.2026 ohne Modul. Eigener Speicher (RssAnon) von Dienst und eigenem uhttpd zusammen, in Klammern mit geteilten Seiten (VmRSS):

| Zustand | EX400 (32 Bit) | MR80X v2 (64 Bit) |
|---|---|---|
| frisch gestartet | 0,5 MB (2,6 MB) | 0,7 MB (2,7 MB) |
| beide Bereiche voll, je 50 Nachrichten zu 160 Zeichen | 0,7 MB (2,8 MB) | 0,9 MB (3,0 MB) |
| dazu 30 Browser gleichzeitig | 0,9 MB (3,0 MB) | 1,1 MB (3,2 MB) |

Nach dem Schließen der Browser geht der Wert zurück. Mit Modul kommt die Statistik über 24 Stunden dazu. Nachgebaut mit vollen Listen (`SET_MAX`, 1000 Einträge
je Stunde und Liste, auf Geräten mit weniger als 256 MB RAM 200) sind das 5 MB auf dem EX400 und 9 MB auf dem MR80X v2, bei 200 Einträgen 2 und 3 MB. Nicht gemessen: viele WLAN-Clients gleichzeitig, viele andere Shoutboxen.

## Einstellungen

Wo das Paket installiert ist, ist die Shoutbox eingeschaltet. Vorgaben für alle Knoten stehen in der `site.conf` oder in der Domain, alles freiwillig:

    shoutbox = {
      enabled = true,
      channels = { '#neanderfunk/ffnef/10', '#nrw/de-nw' },
    },

Das sind die Kanäle des Neanderfunks. Andere Communitys tragen hier eigene ein, siehe [Eigene Kanäle für eure Community](../README.md#eigene-kanäle-für-eure-community).

Was am Knoten in `/etc/config/shoutbox` steht, gewinnt und übersteht Updates. Nach uci kopiert das Paket nichts, eine geänderte `site.conf` wirkt also mit dem nächsten Update.

| `site.conf` | uci (`shoutbox.main`) | Vorgabe | Bedeutung |
|---|---|---|---|
| `enabled` | `enabled` | an | Shoutbox auf diesem Knoten ein oder aus |
| `channels` | `channel` (Liste) | keine | `#kanal`, `#kanal/scope` oder `#kanal/scope/abstand` (ab Version 5), ohne Scope `#kanal//abstand`. Jeder Kanal ist ein eigener Bereich der Seite. Wer den Namen kennt, liest und schreibt mit. Ohne Kanäle bleibt das MeshCore-Modul ungenutzt |
| `usb` | `usb` | an | aus: Der Dienst fasst den USB-Anschluss nicht an, dann ohne MeshCore |
| `send` | `send` | an | aus: nach draußen nur lesen |
| `domain` | `domain` | an | Domainfunk ein oder aus |
| `need_module` | `need_module` | aus | an: Seite nur mit MeshCore-Modul |
| `gap` | `gap` | 60 | Sekunden zwischen zwei Nachrichten im selben MeshCore-Kanal, mindestens 10. Gilt für Kanäle ohne eigenen Abstand |
| `keep` | `keep` | 50 | Nachrichten je Bereich |
| `port` | `port` | 8869 | TCP-Port der Seite. In der `site.conf` nicht ändern, siehe [Reichweite](#reichweite) |
| – | `device` | leer | festes Gerät, sonst das erste passende `ttyACM*` oder `ttyUSB*` |

Auf einem Knoten ausschalten:

    uci set shoutbox.main.enabled=0
    uci commit shoutbox
    /etc/init.d/shoutbox restart

Nur den USB-Anschluss freigeben: dasselbe mit `shoutbox.main.usb=0`. Nach dem Einschalten auf einem Knoten, auf dem die `site.conf` sie ausschaltet, zusätzlich `gluon-reconfigure` und
`/etc/init.d/firewall reload`, damit der Port offen ist.

**Welche USB-Geräte der Dienst anspricht:** nur solche, deren Hersteller zu MeshCore-Boards passt (Espressif, Adafruit, Nordic, Seeed, Raspberry Pi, CP210x, CH34x). LTE-Modems und
FTDI-Wandler bleiben unberührt. Ein Board mit anderem Chip in `device` eintragen. Ist `update-location-gps` eingeschaltet, gehört der Anschluss dem GPS-Empfänger, und die Shoutbox läuft ohne MeshCore.

## MeshCore-Modul einrichten

Ein frisch geflashtes Modul (USB-Companion) braucht keine Einrichtung per App. Beim Anstecken bekommt es diese Einstellungen vom Router. Geschrieben wird nur, was abweicht,
jede Änderung steht im Log. Neu starten muss das Modul dafür nicht. **Auch ein schon eingerichtetes Modul wird so umgestellt.** Mit `provision=0` ändert der Router nur Kanäle, Standort und Uhrzeit. Alles andere bleibt, wie es im Modul steht.

| `site.conf` `shoutbox.companion` = uci `shoutbox.companion` | Vorgabe | Entspricht im MeshCore-CLI |
|---|---|---|
| `provision` | an | – |
| `name` (nur uci) | `name_prefix` und die letzten vier Stellen der Knoten-ID | `set name` |
| `name_prefix` | `DE-FF-` | – |
| `owner` | `Freifunk Meshcore Companion` | `set owner.info`, nur wenn die Firmware es kennt. Companion 1.19 kennt es nicht |
| `freq`, `bw`, `sf`, `cr` | 869.618, 62.5, 8, 8 | `set radio` |
| – | aus | Repeat. Ist es im Modul eingeschaltet, schaltet der Dienst es aus |
| `tx` | 16 | `set tx`, begrenzt auf den Höchstwert des Moduls und bei Boards mit Verstärker weiter, siehe unten |
| `dutycycle` | 10 | `set dutycycle` |
| `path_hash_mode` | 2 | `set path.hash.mode`, ab Protokoll 10 |
| `cad` | aus | `set cad`, ab Companion 1.19 |
| `rxdelay` | 0 | `set rxdelay` |
| `region` | leer | Default-Region des Companions. Leer bleibt die im Modul, wie sie ist. `region put` und `region home` gibt es nur im Repeater |

Beispiel für die `site.conf`:

    shoutbox = {
      channels = { '#neanderfunk/ffnef/10', '#nrw/de-nw' },
      companion = { name_prefix = 'DE-NW-FFNEF-', region = 'de-nw' },
    },

Das sind die Werte des Neanderfunks. Andere Communitys tragen eigene ein. Ohne Eintrag heißen die Module `DE-FF-…`, und ihre Region bleibt unverändert.

### Sendeleistung und Boards mit Verstärker

`tx` gilt für den Funkchip. Erlaubt sind bei 869,4 bis 869,65 MHz 500 mW ERP (27 dBm) und 10 % Duty Cycle. Boards mit eigenem Verstärker senden stärker, als `tx` sagt.
Der Router erkennt sie am Modellnamen und stellt höchstens den Wert ein, bei dem am Antennenanschluss rund 26 dBm ankommen. Ein kleinerer Wert in `tx` bleibt, wie er ist.
Mit `provision=0` begrenzt der Router nicht, dann `tx` im Modul selbst passend einstellen.

| Board | Höchstens | Grundlage |
|---|---|---|
| Heltec V4, V4.3, V4 R8 | 14 | Messungen in [MeshCore #1708](https://github.com/meshcore-dev/MeshCore/issues/1708): V4 bei 14 rund 24 dBm, bei 17 rund 27 dBm. V4 R8 nach der Meshtastic-Tabelle 26 dBm, V4.3 mit dem gleichen Verstärker ebenso angenommen |
| Heltec T096, Tracker V2 | 13 | Meshtastic-Tabelle |
| Heltec Tower V2 | 16 | Meshtastic-Tabelle |
| Meshnology W12 | 10 | MeshCore: 5 ergibt 22 dBm, 13 ergibt 28 dBm. Dazwischen geschätzt |
| Station G2 | 6 | MeshCore: 7 ergibt rund 27 dBm |
| Station G3 | 9 | Tabelle des Herstellers, höchste Stufe der Steckbrücken |
| LilyGo T-Beam 1W | 12 | Nur ein Messpunkt des Herstellers, 32,5 dBm bei voller Leistung. Vorsichtig geschätzt |
| RAK 3401 (1 W) | 17 | Tabellen von RAK und Meshtastic |
| Ikoka mit E22 30 dBm, Meshadventurer | 16 | MeshCore: 20 ergibt 30 dBm |
| Ikoka mit E22 33 dBm | 1 | MeshCore: 9 ergibt 33 dBm, mehr zerstört das Modul |
| Seeed Wio Tracker L1 1W | 8 | Datenblatt. Über 12 rät der Hersteller ab, über 15 droht ein Schaden am Modul |

Der Wio Tracker L1 mit und ohne 1-Watt-Verstärker meldet denselben Namen. Unterscheiden lassen sie sich ab Companion 1.19. Mit älterer Firmware gilt die Grenze für beide.

**Nicht erkannt** werden Selbstbauten mit Verstärker, etwa ein ProMicro mit E22-900M30S, und Boards, die hier fehlen. Bei ihnen `tx` selbst passend setzen.
Mit einer Antenne über etwa 3 dBi Gewinn kann die Grenze auch mit diesen Werten überschritten sein, dann `tx` entsprechend verringern.

**Im Config-Mode** gibt es dafür die Seite "Shoutbox": Shoutbox ein und aus, USB-Anschluss ein und aus, Name, Owner Info, Sendeleistung, Spreizung und Kodierung.
Gespeichert wird nur, was von `site.conf` und Vorgabe abweicht. Ein leeres Feld stellt auf die Vorgabe zurück.

## Domainfunk

Die Shoutboxen einer Freifunk-Domain tauschen sich direkt aus, JSON per UDP Port 8080, nur zwischen Adressen aus dem ULA-Netz der Domain. Es gibt keinen Server.

| Paket | Wohin | Inhalt |
|---|---|---|
| `hi` | alle, per Multicast an `ff05::2:8080`, beim Start und alle 5 min | Name des Routers, Kennungen der letzten 50 Nachrichten |
| `want` | einer | Kennungen, die mir fehlen. Kommt nicht alles an, nach 5 und 10 Sekunden noch einmal |
| `msg` | jede Shoutbox einzeln | Kennung, Router, Name, Text, Alter in Millisekunden |
| `ack` | Absender | angekommen, sonst bis zu zwei Wiederholungen |

- **Nachholen:** Nach einem Neustart oder einer Trennung holt sich jede Shoutbox das Fehlende von den anderen, höchstens einen Tag alt.
- **Alter statt Uhrzeit:** Viele Router haben ohne Internet keine richtige Uhr. Die Reihenfolge stimmt trotzdem überall.
- **Erreichbar ist nur, wer direkt antwortet.** Ein Rundruf allein genügt nicht. Bleiben zwei Nachfragen oder drei Zustellungen ohne Antwort, gilt die andere
  Shoutbox als weg, bis sie wieder antwortet.
- **Niemand leitet weiter,** auch nicht nach MeshCore. Die Verteilung übernimmt batman-adv.
- **Grenzen:** 64 Shoutboxen je Domain, je Minute 20 neue Nachrichten von einem Router und 60 insgesamt.
- **Nicht fälschungssicher:** Alle im Freifunk-Netz der Domain können solche Pakete schicken, unter jedem Namen und Routernamen.
- Der Multicast-Filter von Gluon wirkt beim Absender. Die Freigabe für die Suchadresse bringt das Paket mit (`lib/gluon/ebtables/110-mcast-allow-shoutbox`).
- Ohne `ucode-mod-socket` fehlt nur dieser Bereich.

## MeshCore-Status

Alle 10 Sekunden fragt der Dienst laufende Werte beim Modul ab, alle 10 Minuten die Einstellungen. Die Ausgabe steht in `/tmp/shoutbox/status.json`.

- **Direkt gehörte Repeater:** aus jedem empfangenen Flood-Paket das letzte Glied des Weges, mit SNR, RSSI und Entfernung, 6 Stunden lang. Der Name kommt aus dem
  Advert des Repeaters. Bis dahin steht dort der Anfang seines Schlüssels.
- **Statistik für Nerds:** 24 Stundenfächer im RAM. Kanäle und Repeater sind Mindestzahlen, weil MeshCore sie im Paket auf 1 bis 3 Byte kürzt. Von Personen merkt sich der
  Dienst nur gekürzte Schlüssel und Prüfsummen und gibt nur Anzahlen aus.
  Gezählt wird auch, was der Dienst verwirft: Direktnachrichten an das Modul, Nachrichten im Kanal "Public" (erkannt am Schlüssel)
  und Nachrichten aus weiteren Kanälen, die auf dem Modul liegen, aber nicht zur Shoutbox gehören. Absender und Text merkt sich der Dienst nicht.
- **Grundrauschen und RSSI** liegen bei Modulen mit eigenem Empfangsverstärker höher, die Seite weist darauf hin.
- Statistikwerte gibt es ab Protokoll 8 der Companion-Firmware, den Zustand des Verstärkers ab 14.

## Text von außen

Namen und Nachrichten kommen aus dem offenen WLAN und von beliebigen MeshCore-Geräten. Deshalb:

- Der Dienst lässt nur gültiges UTF-8 durch und entfernt Steuerzeichen, unsichtbare Zeichen und Zeichen, die die Schreibrichtung umkehren.
- Die Seiten setzen fremden Text nur als `textContent` ein, nie als HTML, und machen keine Links daraus.
- Eine Content-Security-Policy erlaubt nur das eine Skript der Seite, über seine Prüfsumme. Nach Änderungen am Skript `tests/csp.py` aufrufen.
- Nichts davon kommt in eine Shell, in einen Dateinamen, in uci oder ins Log.
- `@lokal` setzt nur der eigene Router. Aus fremden Namen fällt jedes `@` heraus. Namen sind trotzdem kein Beleg, wer schreibt.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `lib/shoutbox/shoutboxd.uc` | Dienst für das MeshCore-Modul, nimmt Nachrichten per ubus an, schreibt JSON nach `/tmp/shoutbox` |
| `lib/shoutbox/domain.uc` | Austausch mit den anderen Shoutboxen der Domain |
| `lib/shoutbox/www/index.html` | die Seite, deutsch und englisch, hell und dunkel |
| `lib/shoutbox/www/meshcore.html` | Status des MeshCore-Moduls im Aufbau der Router-Statusseite: links Festes, in der Mitte Einstellungen, rechts Laufendes und gehörte Repeater. Darunter "Statistik für Nerds" über 24 Stunden, nur im RAM |
| `lib/shoutbox/www/hilfe.html` | Hilfe für Nutzende, setzt Kanal, Abstand und Namen des Moduls ein |
| `lib/shoutbox/www/cgi-bin/post` | nimmt eine Nachricht vom Browser an, nur von der eigenen Seite |
| `lib/gluon/status-page/controller/shoutbox.lua` | Menüeintrag der Statusseite (ab Gluon 2026.1) |

Der Browser fragt alle 4 s eine kleine Datei ab. Die Statusseite fragt alle 10 s. Das liefert uhttpd ohne eigenen Prozess, nur beim Schreiben startet ein Skript.

## Bilder der Doku

    docs/schaubilder.py                                  # Schaubilder als SVG
    node docs/bildschirmfotos.js                         # Bildschirmfotos der echten Seiten mit erfundenen Daten, braucht Playwright

## Testen

    tests/deploy.sh <ssh-Skript>                         # ohne Paketbau auf ein Testgerät spielen
    tests/board.py <Socket> <FIFO>                       # nachgebildetes Modul, z. B. für QEMU usb-serial (meldet sich als FTDI, also `device` eintragen)
    tests/conf.sh <ssh-Skript> <USB-Gerät>               # Vorgaben, site.conf, uci und USB-Schalter, 20 Prüfungen, rund 1,5 min
    tests/einrichten.sh <ssh-Skript> <Board-Log> <Steuer-FIFO>    # leeres Modul einrichten (board.py mit LEER=1), 15 Prüfungen, rund 1 min
    tests/verstaerker.sh <ssh-Skript> <Board-Log> <Steuer-FIFO>   # Sendeleistung je Board, gleicher Aufbau, 24 Prüfungen, rund 2 min
    tests/csp.py --check                                 # passt die Skript-Prüfsumme in den Seiten?
    tests/pruefen.sh <ssh-Skript> <FIFO> <Board-Log>     # 43 Prüfungen, unter 1 min
    tests/abstand.sh <ssh-Skript> <Board-Log>            # Sendeabstand je Kanal und Sendezeit, 14 Prüfungen, rund 2 min
    tests/domain.sh <ssh-Skript A> <ssh-Skript B>        # Domainfunk zwischen zwei Geräten, 17 Prüfungen, rund 1 min
    tests/ohne_modul.sh <ssh A> <ssh B>                  # Betrieb ohne MeshCore-Modul, 9 Prüfungen, rund 40 s
    tests/position.sh <ssh-Skript> <Board-Log>           # Standort im Modul setzen und löschen, 13 Prüfungen, rund 1 min

## Versionen

Was sich von Version zu Version geändert hat und woran es auffiel. Gedacht auch als Merkhilfe, mit welchen Schritten bei einem neuen, umfangreichen Paket zu rechnen ist.

| Version | Datum | Änderung | Anlass |
|---|---|---|---|
| 1 | 29.12.2026 | Erste Fassung im Feed: Seite, Domainfunk, MeshCore-Kanäle. Unter derselben Nummer folgten: Einstellungen aus der `site.conf`, MeshCore-Modul einrichten samt Seite im Config-Mode, Sendeleistung bei Boards mit Verstärker begrenzen | Planung |
| 1 | 29.12.2026 | Rechte der ubus-ACL fest auf 0644, kein Start per Hotplug vor dem Syslog. **Die Nummer blieb versehentlich gleich,** apk hätte diese Änderungen nicht als Update geholt | erster Test im gebauten Image auf einem Router |
| 2 | 29.12.2026 | Multicast-Freigabe wirkt gleich nach `apk add`, `apk del` räumt Firewall- und Filterregeln wieder weg | erster Test als gebautes Paket: installieren, Upgrade, entfernen |
| 3 | 29.12.2026 | Seite von TCP 8080 auf 8869, der Domainfunk bleibt auf UDP 8080. Repeat im MeshCore-Modul wird ausgeschaltet | die Seite soll sich an den Supernodes getrennt sperren lassen |
| 4 | 29.12.2026 | Hilfe nennt die Adresse des Routers zum Merken | Wunsch aus der Nutzung |
| 5 | 29.12.2026 | Sendeabstand je Kanal (`#kanal/scope/abstand`), Grenze für die Sendezeit. Ältere Versionen starten mit der dritten Angabe nicht | Rückmeldung aus der MeshCore-Community |
| 6 | 29.12.2026 | Neutrale Vorgaben: Namensanfang `DE-FF-`, Region des Moduls bleibt | unsere eigenen Werte gehören in die `site.conf`, nicht ins Paket |
| 7 | 29.12.2026 | Statistik zählt verworfene Nachrichten: Direktnachrichten, "Public", weitere Kanäle | Verworfenes war für niemanden sichtbar |
| 8 | 30.12.2026 | Speicherleck mit MeshCore-Modul behoben (rund 270 kB am Tag), Domainfunk fragt Verpasstes nach 5 und 10 s erneut an | Speichermessung über 24 Stunden, Neustart im Test mit zwei Routern |

Was sich daraus für das nächste Paket mitnehmen lässt:

- **Früh als gebautes Paket testen,** nicht nur mit kopierten Dateien. Dateirechte, gekürzte Lua-Dateien und die Skripte beim Installieren und Entfernen zeigen ihre Fehler erst dort.
- **Mindestens 24 Stunden laufen lassen,** mit der Hardware, um die es geht. Das Speicherleck trat ohne MeshCore-Modul nicht auf und fiel in kurzen Tests nicht auf.
- **Ports, Format der Einstellungen und Vorgaben vor der ersten Verteilung klären.** Später brauchen sie eine abgestimmte Umstellung.
- **Bei jeder Änderung am Paket `PKG_VERSION` erhöhen** und hier eine Zeile ergänzen. Reine Doku braucht beides nicht.
