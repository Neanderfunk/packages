# neanderfunk-common

Bausteine, die mehrere Pakete dieses Feeds brauchen. Sie liegen hier, damit es
sie nicht mehrfach gibt: Zwei Kopien derselben Funktion in zwei Paketen laufen
irgendwann auseinander, und niemand merkt es (siehe
[docs/autoupdate-lock-nachlese.md](../docs/autoupdate-lock-nachlese.md)).

| Baustein | Dateien | wofür |
|---|---|---|
| Prozesssuche | `proc.sh`, `nf-pgrep`, `nf-ps` | Prozesse finden und zählen ohne Selbsttreffer |
| Reboot-Log und Reboot | `reboot.sh`, `nf-reboot-log`, `nf-reboot` | Grund festhalten, harter Reboot |
| Eingriffe für respondd | `event.sh`, `nf-event` | zählen, was die Checks unternommen haben |
| Site- und Domain-Werte | `site.sh` | `nf_site_get` aus der Shell |
| Upgrade-Skript | `300-neanderfunk-private-wifi-wpa3` | privates WLAN ohne WPA3 |

## Prozesssuche, die sich selbst nie findet

Zum Sourcen aus Shell-Skripten:

```sh
. /lib/gluon/neanderfunk/proc.sh

nf_running autoupdater      # 0, wenn mindestens einer läuft
nf_count tunneldigger       # Anzahl, immer eine Zahl
nf_pids  watchdog.sh        # PIDs, eine je Zeile
```

Für alles, was nicht sourcen kann (Lua, andere Sprachen), dieselbe Funktion als
Kommando:

```sh
nf-pgrep autoupdater        # PIDs; Rückgabe 1, wenn keiner läuft
nf-pgrep -c tunneldigger    # nur die Anzahl
nf-pgrep -q autoupdater     # nur die Rückgabe
nf-ps | grep -c hostapd     # ps-Ersatz für Stellen, die anschließend greppen
```

### Warum

`ps | grep name` und `pgrep -f muster` finden regelmäßig den Suchenden statt des
Gesuchten. Am Knoten gemessen, 09.09.2026:

* `pgrep -f autoupdater` lieferte **drei PIDs, von denen keine der Autoupdater
  war**, darunter ein Skript, das seinerseits nur nach „autoupdater“ suchte.
* `pgrep -f /usr/bin/tunneldigger` fand die SSH-Sitzung, die die Suche abgesetzt
  hatte, weil der String in ihrer Kommandozeile stand.
* Aus einem Aufrufer, dessen Kommandozeile das Wort führt, zählte
  `ps | grep -c "[t]unneldigger"` **fünf** statt drei. Der Klammertrick
  verhindert nur, dass das `grep` sich selbst sieht.

Zwei Prüfungen in `neanderfunk-hotfix` lösen bei zu hohem Zählerstand einen
**Reboot** aus.

### Wie

`nf_pids` vergleicht den Prozessnamen (`comm`) **exakt**: kein Muster, kein
Teilstring, und schon gar nicht die Kommandozeile. Ausgeblendet wird die eigene
Elternkette und alles, was ein Glied dieser Kette gestartet hat; damit fällt auch
das `grep` derselben Pipeline heraus.

Zwei Eigenheiten der Plattform, die dabei zu beachten waren:

* **Die Prozessgruppe taugt nicht als Kriterium.** Unter procd läuft alles ohne
  Job Control, deshalb steht auf diesen Geräten bei praktisch jedem Prozess
  `pgrp=1`, beim Suchenden wie beim Gesuchten. Ein erster Entwurf über die
  Prozessgruppe blendete schlicht alles aus.
* **PID 1 gehört nicht in die Kette.** Unter procd hängen fast alle Dienste
  direkt an der 1; wer deren Kinder ausblendet, findet nie wieder einen Daemon.

`comm` ist auf 15 Zeichen begrenzt und steht bei Skripten auf dem Skriptnamen
(`watchdog.sh`), Skripte sind also findbar. Bei Aufrufen der Form `sh -c …`
steht dort allerdings `sh`. Solche Ziele lassen sich so nicht unterscheiden,
dafür bleibt `nf-ps | grep`.

### Was es nicht kann

Einen **fremden** Prozess erkennen, der zufällig denselben String führt, etwa
ein anderes Skript, das gleichzeitig nach demselben Namen sucht. Dagegen hilft
kein Selbstfilter, sondern nur der exakte Namensvergleich, also `nf_pids` statt
`nf-ps | grep`.

### Kosten

`/proc` einmal durchlesen: am Knoten 107 Prozesse in 0,03 s, fork-frei. Fünf
`nf-pgrep`-Aufrufe hintereinander brauchten 0,24 s inklusive Prozessstart.

## Reboot-Log und Reboot

### Gemeinsames Reboot-Log

Zum Sourcen aus Shell-Skripten:

```sh
. /lib/gluon/neanderfunk/reboot.sh
nf_reboot_log "[$check] $grund"
```

Aus Lua oder von der Kommandozeile:

```sh
nf-reboot-log "[$check] $grund"
```

Und der Reboot selbst, statt `sync` plus `reboot -f`:

```sh
nf_reboot_hard        # aus der Shell
nf-reboot             # aus Lua oder von der Kommandozeile
```

Schreibt eine Zeile nach `/lib/gluon/neanderfunk/reboot.log`: Datum plus den
übergebenen Grund. Die Zeile darf lang sein, aber es bleibt bei einer je
Reboot.

### Warum

Ein Reboot, den ein Check auslöst, ist danach nicht mehr nachweisbar: Die
Logzeile stand im Ringpuffer, und der ist weg. Bis hierher schrieb nur
`neanderfunk-hotfix` seine Gründe mit, unter einem eigenen Pfad;
`neanderfunk-linkcheck` rief in der vierten Stufe direkt `reboot -f` und
hinterließ nichts. Auf die Frage „warum ist der Knoten neu gestartet“ gab es
für die Hälfte der Reboots keine Antwort mehr.

Der Pfad liegt deshalb hier und nicht in einem der Pakete: es schreiben mehrere
hinein, und keines soll vom anderen abhängen. Erfasst sind alle Stellen im
Feed, die einen Knoten neu starten: `hotfix` (`now_reboot()` und der
Watchdog), `linkcheck` (vierte Stufe und Gateway) und `wifi-blackout`.

### Deckel

Voreingestellt sechs Zeilen, gemeinsam über alle Pakete. Es geht um die
**ersten** Reboots nach einem Firmwarestand, nicht um eine Chronik. Ein Knoten,
der in einer Schleife hängt, soll nicht über Jahre in den Flash schreiben.

Auf dem Knoten:

```sh
uci set neanderfunk.settings.reboot_log_max='10'
uci commit neanderfunk
```

Für alle Knoten der Site, in der `site.conf` (optional):

```lua
neanderfunk = {
  reboot_log_max = 6,   -- 0 = kein Reboot-Log
},
```

`0` schaltet das Log ganz ab: es wird nichts geschrieben und die Datei nicht
angelegt. Ein bereits vorhandenes Exemplar wird nicht gelöscht, beim nächsten
Firmware-Update ist es ohnehin weg.

Fehlt der Schlüssel in der `site.conf`, bleibt es bei der eingebauten Vorgabe;
es gibt bewusst keine `check_site.lua` dafür, damit eine Site, die ihn nicht
kennt, weiter baut. Der uci-Wert auf dem Knoten gewinnt immer über die
`site.conf`. Ein Wert, der nicht aus reinen Ziffern besteht, fällt auf die
Vorgabe zurück statt das Log stillschweigend abzuschalten.

Der Deckel ist eine Obergrenze, keine Punktbedingung (`-ge`, nicht `-eq`):
findet sich dort aus irgendeinem Grund schon eine zu lange Datei, wächst sie
trotzdem nicht weiter.

### Lebensdauer

Die Datei liegt unter `/lib/gluon/` und überlebt ein Firmware-Update
absichtlich **nicht**: `sysupgrade` bewahrt dort nur
`/lib/gluon/core/sysconfig/`. Nach einem Update zählt es wieder von vorn.

### Sparsam mit forks

Bei Speichermangel kann das Starten eines weiteren Prozesses schlicht
fehlschlagen, und genau dann soll der Knoten oft neu starten. busybox ash
liefert dafür keinen Rückgabewert, es bricht das ganze Skript mit
`can't fork` ab, auch bei `&` und `$( )`. Nur ein EXIT-Trap läuft dann noch.
`nf_reboot_log` (solange es schreibt) und `nf_reboot_hard` setzen deshalb
einen: Scheitert ein fork, startet `nf_reboot_nofork` den Knoten nur mit
Builtins neu, über `/dev/kmsg` und sysrq, nie während eines
Flash-Vorgangs. `watchdog.sh` hat einen eigenen Trap
(`NF_REBOOT_OWNTRAP=1`).

Damit auch dort etwas ins Log kommt, ist `nf_reboot_log()` sparsam:

* Gezählt wird mit `read` statt mit `wc -l`: ein Builtin, kein fork.
* Wer den Deckel vorab auflösen will, ruft beim Start
  `nf_reboot_log_preload` auf; danach fragt `nf_reboot_log()` kein `uci`
  mehr.
* Bleibt `date` als einziger fork. Geht der nicht, steht statt der Uhrzeit
  `uptime=NNNNs` in der Zeile. Die kommt aus `/proc/uptime` und braucht
  keinen. Ohne RTC ist die Uhrzeit ohnehin oft falsch.

Geschrieben wird unmittelbar vor einem harten Reboot. Ein abgerissener
Schreibvorgang ist deshalb keine Ausnahme, sondern zu erwarten: eine letzte
Zeile ohne `\n` wird mitgezählt und bekommt ihr Newline nachgereicht, damit
der nächste Eintrag nicht an die halbe Zeile geklebt wird.

### Der Reboot selbst

`nf_reboot_hard` macht der Reihe nach: alles auf den Flash bringen, `reboot -f`,
und wenn das Gerät danach immer noch läuft, über sysrq nachhelfen. Die drei
Teile gibt es auch einzeln (`nf_reboot_flush`, `nf_reboot_wait`,
`nf_reboot_escalate`), `watchdog.sh` braucht sie so.

#### Warum nicht einfach `sync`

Keiner der Wege genügt für sich:

| | forkt | kann hängen | wartet bis fertig |
|---|---|---|---|
| `sync` | **ja** (bei busybox kein Builtin) | **ja** (klemmender Flash) | ja |
| `echo s > /proc/sysrq-trigger` | nein | nein | **nein** |

Dazu kommt beim sysrq-Weg ein Detail aus `fs/sync.c`: `emergency_sync()` holt
sein work item mit `kmalloc(GFP_ATOMIC)`, und schlägt das fehl, fällt der Sync
ersatzlos und stillschweigend aus. Unter Speichermangel, also genau dann, wenn
der Watchdog zuschlägt, ist darauf kein Verlass.

`nf_reboot_flush` stößt deshalb beides an: `sync` im **Hintergrund**, damit es
uns nicht aufhalten kann, plus sysrq `s`, und wartet danach ein paar Sekunden.
Gewartet wird bevorzugt mit `sleep`; lässt sich das nicht forken, per Busy-Wait
auf `/proc/uptime` (`read` ist ein Builtin). CPU zu verbrennen ist auf einem
Gerät, das gleich neu startet, der kleinere Preis.

#### Wenn der Reboot selbst hängenbleibt

`reboot -f` ruft `reboot(RB_AUTOBOOT)`, der Kernel geht durch
`device_shutdown()`, und ein Treiber, dessen `shutdown` hängt, hält dort alles
an: kein Warmstart, kein Zurückkommen, und der aufrufende Prozess klebt im
Syscall fest. Deshalb schickt `nf_reboot_hard` den Reboot in den Hintergrund;
sonst wartet die Shell mit ihm zusammen ewig und käme zur Eskalation nie.

`nf_reboot_escalate` wartet 60 s und schickt dann sysrq `b`. Das geht über
`emergency_restart()`, überspringt `device_shutdown()` und startet sofort neu,
auch wenn der reguläre Reboot hängt. Vorher
geht eine Zeile nach `/dev/kmsg`, damit der Fall überhaupt auffällt.

Bewusst `b` und nicht `o`: `o` ist poweroff. Ein Knoten, der aus ist, ist
schlechter dran als einer, der hängt: Er kommt ohne Hand am Stecker nie wieder,
und bei den meisten Routern tut `o` ohnehin nichts, weil es gar keine
Abschaltmöglichkeit gibt.

`/proc/sysrq-trigger` ignoriert übrigens die `kernel.sysrq`-Maske
(`write_sysrq_trigger` ruft `__handle_sysrq(c, false)`), der Weg steht also
unabhängig von der sysctl-Einstellung offen. Nachgesehen im Buildtree: auf
allen Targets, die wir bauen (ath79 generic/nand/mikrotik, ramips mt7621,
mediatek filogic und mt7622, x86), ist `CONFIG_MAGIC_SYSRQ=y`. Das `[ -w ]` vor
dem Schreiben bleibt trotzdem stehen, für den Fall, dass ein Target dazukommt, wo
das nicht gilt.

## Eingriffe für respondd (`event.sh`)

Hält fest, welcher Check was unternommen hat. neanderfunk-respondd meldet das als
[`interventions`](../neanderfunk-respondd/README.md#interventions).

```sh
nf_event "[$check] $meldung" wifi_restart     # aus der Shell
nf-event "[$check]" wifi_restart              # aus Lua
```

Aus dem ersten Argument wird nur der Name in den eckigen Klammern übernommen,
der Rest der Meldung nie: Die respondd-Antwort kann jeder abfragen. Die erlaubten
Stufen stehen in `event.sh` und in `respondd.c`, eine neue muss in beide.
`reboot.sh` bindet `event.sh` ein, und `nf_reboot_log` zählt Reboots selbst.

| Datei | Inhalt |
|---|---|
| `/tmp/neanderfunk.events` | die letzten 10 Schritte seit dem Boot |
| `/tmp/neanderfunk.wifi_restarts` | WLAN-Neustarts je Check seit dem Boot |
| `/lib/gluon/neanderfunk/reboots` | eine Zeile: der letzte Reboot und die Zähler je Check seit dem Firmware-Update, höchstens ein Schreibvorgang je Reboot, ab 999 keiner mehr |

## Site- und Domain-Werte aus Shell (`site.sh`)

```sh
. /lib/gluon/neanderfunk/site.sh
prefix="$(nf_site_get '@.prefix6')"
```

`nf_site_get <jsonfilter-Ausdruck>` sucht zuerst in der aktiven Domain
(`/lib/gluon/domains/<gluon.core.domain>.json`), dann in
`/lib/gluon/site.json`, wie Gluons `gluon.site`. Leer, wenn der Wert nirgends
steht. Bei Listen gewinnt die ganze Liste der Domain (Gluon führt
elementweise zusammen; bei unseren Schlüsseln steht eine Liste nur an einer
Stelle).

### Warum

In einem Multi-Domain-Image (`GLUON_MULTIDOMAIN`) legt Gluon Werte, die
check_site mit `in_domain` prüft (etwa `prefix6`), nur in die Domain-Datei.
Wer nur `site.json` liest, bekommt dafür nichts. Genau so lief der
hotfix-Check `br_client_ipv6` auf den Multi-Domain-Testimages still nicht
(gefunden 18.11.2026). Single-Domain-Images (2023.2 und 2025.1 ohne
`GLUON_MULTIDOMAIN`) haben alles in `site.json`, dort lief er. Die
Upgrade-Skripte von hotfix, linkcheck und common lesen ihre Schlüssel
seitdem auch darüber.

### Kosten

Shell und `jsonfilter`, kein Lua: die Checks laufen alle paar Minuten, und ein
Lua-Start kostet auf 64-MB-Geräten spürbar Speicher. Ein `uci get` und ein bis
zwei `jsonfilter` je Wert.

## Privates WLAN ohne WPA3 (`300-neanderfunk-private-wifi-wpa3`)

Gluon 2025.1 baut lowmem_singleradio-Geräte (1043 v2-v5, CPE210/220, WBS210,
OM2P, UniFi AP Outdoor+ ...) mit hostapd-mini, ohne das Feature `wpa3`. Unter
2023.2 hatten sie WPA3. Stand das private WLAN auf `sae` oder `sae-mixed`, war
es nach dem Update weg, denn Gluon stellt die Verschlüsselung nicht selbst
zurück. Das Upgrade-Skript setzt `gluon.wireless.private_encryption` dann auf
`psk2` - nach 022-wireless-roles (das den alten Wert aus `wan_radioN` holt) und
vor 325-gluon-private-wifi. Kein `uci commit`, das macht Gluons `998-commit`.

## Platzbedarf

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 3 KB im squashfs (xz).
- **RAM dauerhaft:** nichts: eine Bibliothek, die andere Pakete einbinden; keine eigenen Prozesse.
- **RAM kurzzeitig:** nur im Prozess des Pakets, das sie einbindet.

## Lizenz

BSD-2-Clause (`PKG_LICENSE` im Makefile).
