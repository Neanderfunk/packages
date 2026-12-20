# Entscheidungs-Log

Laufendes Protokoll der Überlegungen und Entscheidungen. Neueste Einträge
unten anhängen. Bestehende Einträge werden nicht umgeschrieben; was später
anders entschieden wurde, steht im jeweils neueren Eintrag und in der
Übersicht unten.
Status: **offen** / **entschieden** / **verworfen** / **abgelöst**.

## Übersicht: was heute nicht mehr so gilt

Stand 20.12.2026. Alle übrigen Einträge gelten unverändert.

| ID | Titel | Status | abgelöst/ergänzt durch |
|---|---|---|---|
| D-002 | Primäre Zielversion v2023.2.x | abgelöst | Paket im Branch `v2025.1.x`, Port für v2021.1.x seit 04.10.2026 |
| D-003 | Mindestsignaturen und Mirrors aus der site.conf | abgelöst | D-031 (Keys und Threshold aus dem aktiven Branch), D-042, D-044, D-045 |
| D-006 | UCI-Delta nur im Sonderfall | ergänzt | D-030 (Delta bei jeder Abweichung) |
| D-010 | Eine Datei pro Mirror, Mirrors in der site.conf | teilweise abgelöst | D-042, D-044 (Mirrors je Domain) |
| D-014 | Auslieferung über den eulenfunk-Feed | abgelöst | D-028, Pflege im Feed seit 18.09.2026 |
| D-022 | Projekt-Repo ist der Feed | abgelöst | D-028, Pflege im Feed seit 18.09.2026 |
| D-026 | Multi-Domain zurückgestellt | abgelöst | Multi-Domain seit 18.11.2026, Methode `domain` getestet am 20.11.2026 |
| D-027 | Release wartet auf das Buildsystem | erledigt | Paket in den Neanderfunk-Images, im Feld benutzt |
| D-028 | Entwicklung außerhalb des Feeds, Spiegelung | abgelöst | seit 18.09.2026 direkt im Feed gepflegt |
| D-030 | Threshold bei neu angelegter Branch-Section = Zahl der Keys | abgelöst | D-032 (eigene Vertrauensstufe) |
| D-034 | eigenes Paket für den Config-Mode | abgelöst | D-039 |
| D-037 | "ungetestet wie der `domain`-Pfad" | überholt | `domain` getestet am 20.11.2026 |
| D-038 | Backport v2021.1.x zurückgestellt | überholt | Port im Branch `v2021.1.x` seit 04.10.2026 |
| D-044 | `pubkeys`/`good_signatures` bleiben `in_site` | geändert | D-045 |

## D-001 Projektname

* Status: **entschieden** (2026-09-04)
* Name: **nodeplacer**. Paket `neanderfunk-nodeplacer` (Community-Präfix,
  siehe D-029), UCI-Config `/etc/config/nodeplacer`, site.conf-Block
  `nodeplacer`, Steuerdatei `nodeplacer.manifest`, C-Helfer
  `nodeplacer-fetch`, Hauptprogramm `/usr/sbin/nodeplacer`. Projektordner
  umbenannt nach `neanderfunk-nodeplacer`.
* Historie: Arbeitstitel war "domainswitch"; verworfen wegen Kollision mit
  `gluon-scheduled-domain-switch` und `gluon-switch-domain`. Anforderung
  war: keine negativen, z. B. xenophoben Konnotationen wie "forced
  migration". "nodeplacer" (der Knoten wird platziert) erfüllt das.
* Für ein Upstreaming wäre ein Community-Präfix üblich; **entschieden
  durch D-029**: `neanderfunk-nodeplacer`.

## D-002 Primäre Zielversion

* Status: **entschieden** (2026-09-04), **abgelöst** (siehe Übersicht)
* Gluon **v2023.2.x** zuerst. Perspektive v2025.1. Backport v2021.1.x
  (es gibt kein Gluon 2021.2; gemeint ist die Reihe v2021.1.x, die die
  Firmware früher benutzt hat).

## D-003 Steuerkanal über signierte Steuerdatei im Autoupdater-Stil

* Status: **entschieden** (Vorgabe 2026-09-04, bestätigt durch Recherche);
  die Herkunft von Threshold und Mirrors ist **abgelöst** (siehe Übersicht)
* Gleiches Rahmenformat wie das Autoupdater-Manifest (Kopf, Nutzdaten,
  `---`, Signaturen), damit `contrib/sign.sh`, `ecdsasign` und die
  vorhandenen Keys unverändert funktionieren.
* Mindestsignaturen und Mirrors kommen aus der site.conf, nicht aus der
  Steuerdatei.

## D-004 Signaturprüfung mit libecdsautil

* Status: **entschieden** (2026-09-04)
* Begründung: liegt wegen des Autoupdaters auf jedem Knoten; gleiche
  Krypto, gleiche Key-Formate, gleiche Semantik (n-of-m, legacy).
* Umsetzungsform: zunächst zwei Optionen erwogen:
  (a) Paket `ecdsautils` als Dependency, Aufruf von `ecdsaverify` aus Lua
  (Temp-Datei nötig, zusätzliches Feed-Paket), oder
  (b) ein eigener C-Helfer, der die Manifest-Semantik des Autoupdaters
  übernimmt. **Entschieden für (b)** durch D-015 (erweitert auf Download +
  Verify statt nur Verify), dort auch der ausgeführte Code
  (`neanderfunk-nodeplacer/src/fetch.c`), gebaut und auf dem Testknoten
  verifiziert (siehe TESTING.md).

## D-005 Wechsel auf Multi-Domain-Firmware über `gluon-switch-domain`

* Status: **entschieden** (aus Recherche)
* Statt `uci set gluon.core.domain` + `gluon-reconfigure` + `reboot` (erster
  Entwurf) wird das Core-Kommando `gluon-switch-domain <domain>` benutzt. Es
  setzt `switch_domain`, committet und rebootet; gluon-core wendet den
  Wechsel beim Boot an. Identisch in v2021.1, v2023.2, v2025.1.

## D-006 Wechsel auf Single-Domain-Firmware über die Kommandozeile des Autoupdaters

* Status: **entschieden** (aus Recherche), **ergänzt** durch D-030
* `autoupdater -f --force-version -b <branch> <mirror...>`. Mirrors per
  Kommandozeile statt UCI-Umschreiben; Keys aus der lokalen Branch-Section.
  UCI-Delta ohne Commit nur im Sonderfall "Branch lokal unbekannt".
* `--force-version` ist Pflicht (gleiche Versionsnummer in der Ziel-Domain).
* Beide Optionen gibt es auch in v2021.1.x (diff gegen den packages-Feed
  v2021.1.x).

## D-007 Node-Identität

* Status: **entschieden** (aus Recherche)
* `gluon.util.node_id()` (primäre MAC ohne Doppelpunkte). Entspricht
  nodeinfo `node_id` und ist protokollunabhängig. `network.bat0.macaddr`
  aus dem ersten Entwurf ist in Gluon dieselbe Adresse, aber nicht bei
  Layer-3-Mesh.

## D-008 Implementierungssprache

* Status: **entschieden** (2026-09-04)
* Möglichst viel in **Lua**, nicht in Shell. Begründung: Gluon-Konvention
  (luasrc, Minify), bessere Testbarkeit auf dem Host, `simple-uci`,
  `posix`, `jsonc` verfügbar. Shell nur, wo unvermeidbar. C nur für die
  Signaturprüfung (D-004) und den respondd-Provider.

## D-009 Schalter zum Abschalten

* Status: **entschieden** (Vorgabe 2026-09-04)
* `nodeplacer.disable` mit Default `0` (bewusst doppelte Verneinung, analog
  zu Schaltern wie `vpn-disable`).
* Hinweis aus der Recherche: Gluon-Core-Pakete verwenden `enabled`
  (`autoupdater.settings.enabled`, `mesh_vpn.enabled`). Falls das Paket in
  community-packages upstream gehen soll, könnte ein Review `enabled`
  verlangen. Kein Blocker, nur festgehalten.

## D-010 Dateiname und Aufteilung der Steuerdatei

* Status: **entschieden**, revidiert 2026-09-04; **teilweise abgelöst**
  (siehe Übersicht)
* Erster Vorschlag war eine Datei pro Quell-Domain (`<site_code>.manifest`).
  Verworfen, weil die Steuerdateien **von Hand gepflegt und von Hand
  signiert** werden: Eine Datei pro Domain hieße mehrere Dateien editieren
  und mehrfach signieren.
* Jetzt: genau **eine Datei `nodeplacer.manifest`** pro Mirror
  (`<mirror>/nodeplacer.manifest`). Alle Knoten der Community laden dieselbe
  Datei; sie ist bei manueller Pflege klein (Handvoll Zeilen).
* Bestätigt 2026-09-04: **eine zentrale Datei für alle 40+ Domains** von
  Neanderfunk, damit der Aufwand der Admins klein bleibt. Folge:
  `nodeplacer.mirrors` in allen Site-Templates zeigt auf denselben zentralen
  Pfad (z. B. `http://firmware.ffnef.de/nodeplacer`), nicht auf die
  domainspezifischen Firmware-Verzeichnisse.
* Aufteilung pro Domain bleibt als spätere Optimierung möglich (der Knoten
  probiert erst `<site_code>.manifest`, dann `nodeplacer.manifest`), wird
  in FORMAT=1 aber nicht umgesetzt.

## D-011 hoodselector

* Status: **entschieden** (2026-09-04: out of scope)
* Kompatibilität mit `gluon-hoodselector` ist nicht gefordert; er wird
  nicht eingesetzt. Im Makefile trotzdem `CONFLICTS` eintragen, damit ein
  versehentliches Zusammenbauen beim Build scheitert statt im Betrieb
  (hoodselector würde jeden Wechsel binnen 2 Minuten zurückdrehen). Kein
  Override, keine weitere Berücksichtigung. (Die Schreibweise korrigiert
  D-040.)

## D-012 Alles im RAM, Versuchslimit als rollendes Fenster

* Status: **entschieden** (2026-09-04)
* Der Knoten schreibt für einen Wechselversuch **nichts ins Flash**:
  * UCI-Änderungen für den Autoupdater-Lauf (Branch-Section, Mirrors,
    Keys) nur per `uci set`/`uci:save` ins Delta unter `/tmp/.uci`,
    **kein `uci commit`**. libuci wendet das Delta beim Laden an, der
    Autoupdater sieht die Werte. Nach einem Reboot ist alles weg.
  * Wo die Kommandozeile reicht (`-b`, Mirrors als Argumente), ist auch das
    Delta unnötig (D-006). Beides ist RAM-only.
  * Versuchszähler und "zuletzt angewandtes DATE" liegen in `/tmp`
    (uptime-basiert), nicht in UCI.
  * Einzige Ausnahme: `gluon-switch-domain` committet `gluon` selbst; das
    ist Core-Verhalten und nötig, damit der Wechsel den Reboot überlebt.
* Versuchslimit: **3 Versuche in 7 Tagen**, als rollendes Fenster, also
  nicht für immer aufgeben: Nach Ablauf des Fensters gibt es wieder 3
  Versuche, notfalls ohne Ende. Die Admins beenden das durch Entfernen der
  Zeile oder über `EXPIRES`.
* Folge: Ein Reboot (Stromausfall) setzt den Zähler zurück. Akzeptiert, weil
  der Zähler nur Flapping und Dauerlast auf dem Mirror begrenzen soll, nicht
  Sicherheit herstellt. Sicherheit kommt aus Signatur und `EXPIRES`.
* Ersetzt die UCI-Section `state` aus dem ersten Entwurf.

## D-013 respondd-Provider

* Status: **entschieden** (2026-09-04, seitdem gebaut, im Feed und auf dem
  Testknoten installiert; D-032/D-035 bestätigen `/tmp/nodeplacer.state`
  als Datenquelle)
* Kleiner Provider für `nodeinfo.software.nodeplacer`, damit auf der Karte
  sichtbar ist, welche Knoten adressiert wurden und hängen.

## D-014 Projektort und Repository

* Status: **entschieden**, **abgelöst** (siehe Übersicht)
* Entwicklung im Verzeichnis `neanderfunk-nodeplacer` (eigenes Git-Repo).
  Auslieferung später über den eulenfunk-Feed
  (https://github.com/eulenfunk/packages, Branch v2023.2.x) oder
  community-packages.

## D-015 Kern aus der Codebasis des Autoupdaters ableiten

* Status: **entschieden** (2026-09-04; Leitlinie: faktisch die gleiche
  Codebasis wie der Gluon-Autoupdater)
* Der Autoupdater (`packages`-Feed, `admin/autoupdater/src`, BSD-2-Clause)
  enthält schon alles, was der Steuerkanal braucht:
  * `uclient.c`: HTTP-Download über libuclient (IPv6, Redirects, Timeouts,
    Größenlimit)
  * `manifest.c`: zeilenweises Hashen bis `---`, Signaturen danach
  * `autoupdater.c`: Signaturprüfung n-of-m mit libecdsautil,
    Zufallsauswahl der Mirrors, Lockfile, Ausgabe/Fehlerbehandlung
  * `settings.c`: UCI-Listen (mirror, pubkey, good_signatures) laden
  * `hexutil.c`, `util.c`: Hex-Parsing, safe_malloc, run_dir
* Daraus wird ein C-Programm `nodeplacer-fetch`: Es lädt die Steuerdatei
  von den konfigurierten Mirrors, prüft Signaturen und Kopf und gibt bei
  Erfolg die Nutzdatenzeile(n) für die eigene Node-ID (oder den ganzen
  verifizierten Nutzdatenteil) auf stdout aus; der Exit-Code unterscheidet
  "nicht adressiert", "keine Steuerdatei", "Signatur ungültig", "Fehler".
* Die **Policy** (Plausibilität, Zustand/Versuchslimit, Auswahl und Aufruf
  von `gluon-switch-domain` bzw. `autoupdater`) bleibt in **Lua**
  (`/usr/sbin/nodeplacer`), passend zu D-008. Damit ist der C-Teil ein
  dünner, gut abgegrenzter Fork ohne Geschäftslogik, und der Lua-Teil ist
  auf dem Host testbar.
* Ersetzt die Umsetzungsfrage in D-004: (b) mit erweitertem Umfang
  (Download + Verify statt nur Verify). Kein `uclient-fetch` aus Lua nötig.
* Lizenz: BSD-2-Clause beibehalten, SPDX-Header mit Herkunftshinweis.

## D-016 Format der Steuerdatei: zeilenbasiert wie das Autoupdater-Manifest

* Status: **entschieden** (2026-09-04)
* Kein JSON, kein CSV. Gründe:
  * Die Signatur deckt den Text vor `---` byteweise ab. JSON müsste
    kanonisiert werden; jede Neuformatierung durch einen Editor bräche die
    Signatur. Zeilen mit Whitespace-Trennung sind robust gegen Editoren.
  * `contrib/sign.sh` und `ecdsasign` funktionieren unverändert, weil sie
    nur die `---`-Zeile kennen müssen.
  * Menschen editieren die Datei von Hand; Kopf `KEY=VALUE`, eine Zeile pro
    Knoten, `#`-Kommentare. Sieht aus wie das bekannte Firmware-Manifest.
  * Der C-Helfer (D-015) kann den Parser des Autoupdaters fast unverändert
    benutzen; Lua parst die Nutzdaten mit `string.match`.
  * CSV hätte keine Vorteile gegenüber Whitespace-Trennung, aber
    Quoting-Fragen bei URLs.
* Details in MANIFEST-FORMAT.md.

## D-017 Serverseite

* Status: **entschieden** (2026-09-04)
* Keine Automatisierung, keine Server-Skripte im Projekt. Die Datei
  `nodeplacer.manifest` wird manuell editiert und manuell signiert, mit
  denselben Werkzeugen und Keys wie die Firmware-Manifeste.
* Folge für das Format: Einträge müssen ohne Werkzeug tippbar und prüfbar
  sein (Node-ID, Methode, Ziel); `EXPIRES` ist Pflicht, damit vergessene
  Einträge nicht ewig wirken.

## D-018 Listen in einer Zeile der Steuerdatei: wiederholbare `key=wert`-Token

* Status: **entschieden** (2026-09-04)
* Nutzdatenzeile: `<node_id> <methode> key=wert [key=wert ...]`.
  Mirror-Listen als `mirror=URL mirror=URL ...`, Reihenfolge der Token
  beliebig, Wiederholung bildet die Liste.
* Verworfen: Positionsfelder (brechen bei optionalem `branch` vor der
  Liste) und Kommalisten (Komma ist in URLs zulässig, die Zeile wird
  unleserlich).
* Strenge Validierung: Ein unbekannter oder fehlender Pflicht-Key macht die
  Zeile ungültig (Log, keine Aktion). Bei Handpflege soll ein Tippfehler zu
  "nichts" führen.
* Zeilenlimit im C-Helfer von 512 auf 2048 Zeichen anheben (vier
  Neanderfunk-Mirrors sind etwa 450 Zeichen).

## D-019 Keine Knotenregistrierung bei Neanderfunk, aber Doku-Pflicht

* Status: **entschieden** (2026-09-04)
* Neanderfunk hat keine fastd-Key- oder sonstige Knotenregistrierung; für
  die eigene Community ist das kein Thema.
* In der Doku muss stehen: Hat die **Ziel-Domain** solche Mechanismen
  (Peer-Registrierung, Whitelist, Zertifikate), muss der Knoten dort vor dem
  Umzug bekannt gemacht werden, sonst kommt er ohne VPN an. Das betrifft vor
  allem Umzüge in Domains fremder Communities.

## D-020 Umzug in Fremd-Domains: abgestimmtes Verfahren, sonst ausgeschlossen

* Status: **entschieden** (2026-09-04)
* Begriff: "Fremd-Domain" = Domain einer anderen Community in einer anderen
  Region. Andere Domains der eigenen Community sind keine Fremd-Domains,
  sondern der Normalfall.
* Technisch: Sysupgrade behält die UCI-Konfiguration. Nach dem Flash einer
  fremden Firmware bleiben Keys aus der alten site.conf (Hostnamen-Präfix,
  Branch-Namen, Zusatzpakete, Preserved-Settings) bestehen. Die
  **Zielfirmware** muss damit umgehen können; in vielen Fällen wird die
  Ziel-Community eine eigene Migrations-Firmware bauen müssen (Vorbild:
  Migrationspakete wie `ffac-change-autoupdater`,
  `eulenfunk-migrate-updatebranch`, heute `neanderfunk-migrate-updatebranch`).
* Organisatorisch: Ein Umzug in eine fremde Domain verlangt ein zwischen den
  Communities abgestimmtes Verfahren (Keys, Firmware, Zeitpunkt,
  Ansprechpartner). Knoten ohne Absprache in eine fremde Domain zu schieben,
  soll nicht nur technisch scheitern, sondern ist **ausgeschlossen**.
* nodeplacer selbst bleibt auf "gleiche Community" ausgelegt
  (Minimum-Feature). Es verhindert Umzüge in fremde Communities nicht aktiv
  (die Signaturen der eigenen Maintainer entscheiden), aber die Doku macht
  die Grenze klar.

## D-021 C-Helfer gibt den ganzen Nutzdatenteil aus; Größenannahmen

* Status: **entschieden** (2026-09-04)
* `nodeplacer-fetch` gibt den kompletten verifizierten Teil vor `---` aus,
  Lua filtert die eigene Node-ID heraus. Der C-Teil bleibt frei von
  Node-ID-Logik; Gruppenadressierung ist später möglich.
* Inhalt der Datei sind nur die **Ausnahmefälle**: Knoten, die umplatziert
  werden sollen. Nach dem Umzug entfernen die Admins die Zeile von Hand
  wieder.
* Größenannahme für die Implementierung: **nie mehr als 100 Knoten, in der
  Regel unter 10.** Bei 500 Bytes pro Zeile sind das höchstens etwa 50 KB.
  Die Datei wird komplett im RAM gehalten (C-Puffer und Lua-String), kein
  Streaming, keine Obergrenzen-Optimierung. Als Schutz gegen fehlerhafte
  Server begrenzt der Helfer den Download hart und bricht darüber ab
  (umgesetzt: 256 KB, `MAX_BODY_BYTES` in `fetch.c`).

## D-022 Repo-Layout: Projekt-Repo ist der Feed

* Status: **entschieden** (2026-09-04), **abgelöst** (siehe Übersicht)
* Das Paket liegt unter `neanderfunk-nodeplacer/` im Projekt-Repo.
  OpenWrt-Feeds suchen rekursiv nach `Makefile`s, das Repo kann also direkt
  als `GLUON_SITE_FEEDS`-Feed eingebunden werden. Docs, Skizzen und Tests
  bleiben außerhalb des Paketverzeichnisses.
* Die Alternative (Paket in eulenfunk/packages einpflegen) war für die
  Auslieferung zunächst offen; **entschieden durch D-028**: Feed ist
  `Neanderfunk/packages`, nicht `eulenfunk/packages`.

## D-023 Aufruf des C-Helfers per os.execute mit Ausgabedatei

* Status: **entschieden** (2026-09-04)
* `gluon.util.subprocess.popen` gibt es erst ab Gluon 2023.x, nicht in
  v2021.1.x. Für den Backport ruft das Lua-Hauptprogramm den Helfer deshalb
  per `os.execute('nodeplacer-fetch > /tmp/nodeplacer.body')` auf und
  dekodiert den Wait-Status (Lua 5.1 liefert `exit << 8`).
* stderr des Helfers geht durch (micrond-Log), stdout nur in die Datei.

## D-024 Abbruch bei laufendem Autoupdater

* Status: **entschieden** (2026-09-04; ersetzt den ersten Vorschlag "keine
  Prüfung")
* Der Autoupdater lockt per `flock(2)` und hält den Lock über den exec von
  sysupgrade hinweg. luaposix kann flock-Locks nicht testen (nur
  fcntl-Locks, die davon unabhängig sind).
* Umsetzung: Das Lua-Hauptprogramm liest `/proc/[0-9]*/comm` und bricht
  still ab, wenn ein Prozess `autoupdater` oder `sysupgrade` heißt. Damit
  sind beide Phasen abgedeckt (Download/Prüfung und das eigentliche
  Flashen).
* Zusätzlich stoppt `gluon-autoupdater` micrond in `download.d`, sodass
  nodeplacer während eines Updates ohnehin nicht mehr gestartet wird.

## D-025 Quellen des Autoupdaters aus dem zu Gluon passenden Feed-Stand

* Status: **entschieden** (2026-09-04, nach einem Build-Fehler)
* Die zuerst übernommene `uclient.c` aus dem `main`-Branch des
  packages-Feeds benutzt `uclient_new_ssl_context()` (HTTPS-Support), das in
  libuclient von OpenWrt 23.05 (2023-04-13) nicht existiert: Linker-Fehler
  beim Build für Gluon 2023.2.x.
* Übernommen wird deshalb der Stand des Feeds, den Gluon v2023.2.x pinnt
  (`PACKAGES_GLUON_COMMIT` d75722c, `admin/autoupdater/src`). Die Dateien
  `uclient.c`/`uclient.h` sind dort ohne SSL; `hexutil.c`, `manifest.c`,
  `util.c` sind zwischen 2023.2 und main identisch.
* Für v2025.1 (neuere libuclient, HTTPS-Mirrors) könnte später wieder die
  SSL-fähige Variante verwendet werden; nodeplacer-Mirrors sind bis dahin
  `http://` (check_site erzwingt das). Stand 20.12.2026: nicht umgesetzt,
  `nodeplacer-fetch` hat kein TLS.

## D-026 Multi-Domain deutlich zurückgestellt

* Status: **entschieden** (2026-09-04), **abgelöst** (siehe Übersicht)
* Bis zum ersten finalen Release wird nur mit Single-Domain-Firmware
  gearbeitet und getestet (Methode `firmware`). Multi-Domain-Firmware und
  damit die Methode `domain` kommen erst danach; dafür sind mehrere externe
  Dinge zu klären, unter anderem "nodeplacer funktioniert in der Praxis".
* Der `domain`-Codepfad bleibt im Paket (klein, an `gluon-switch-domain`
  delegiert), gilt aber als **ungetestet** und wird im README so
  gekennzeichnet. Kein Multi-Domain-Testimage, kein qemu-Test dafür.
* Nachtrag 2026-11-20: Mit dem Multi-Image (2025.1) hat der `domain`-Pfad
  einen Labortest in einer x86-64-VM bestanden, hin und zurück (TESTING.md,
  Protokoll 2026-11-20), am selben Tag auch an einem echten Testgerät
  (WS-AP3825i, eigenes WAN). Seitdem wird er im Feld benutzt.

## D-027 Release wartet auf Änderungen im Buildsystem

* Status: **entschieden** (2026-09-04), **erledigt** (siehe Übersicht)
* Kein Release, keine Feed-Einbindung und keine Änderung an den
  Site-Templates, bevor die nötigen Änderungen im Buildsystem gemacht sind.
  Die Release-Schritte aus DESIGN/TESTING bleiben als Liste stehen, werden
  aber erst nach Freigabe angegangen.

## D-028 Entwicklung außerhalb des Feeds, Teilmenge im Community-Feed

* Status: **entschieden** (2026-09-04), **abgelöst**: seit 18.09.2026 wird
  das Paket direkt im Feed gepflegt
* Das **gesamte** Projekt lag in einem eigenen, nicht öffentlichen
  Entwicklungs-Repo.
* In den Community-Feed `Neanderfunk/packages`, damals Branch `v2023.2.x`,
  wanderte nur die veröffentlichte Teilmenge, eingebettet als Verzeichnis
  `neanderfunk-nodeplacer/`, weil OpenWrt-Feeds ein Paket je Verzeichnis
  erwarten:
  * `neanderfunk-nodeplacer/` (das Paket) nach `neanderfunk-nodeplacer/`
  * `docs/` nach `neanderfunk-nodeplacer/docs/`
  * die Projekt-`README.md` nach `neanderfunk-nodeplacer/docs/PROJEKT.md`,
    damit sie weder die Feed-`README.md` noch die Paket-`README.md`
    verdrängt.
* Synchronisation mit einem Skript: ein Commit je Lauf, nur das
  Paketverzeichnis wird angefasst, die Historie des Feeds wird nicht
  umgeschrieben. Kein Force-Push, kein `filter-branch` auf dem Feed.
* Verworfen: ein eigenes abgeleitetes Repo mit gefilterter Historie.
* Wichtig: Dateien im Feed zu haben, ist noch **kein** Release. Solange
  keine Site ihren `modules`-Commit hochzieht und `nodeplacer` in
  `image-customization.lua` listet, ändert sich an keinem Build etwas
  (siehe D-027).

## D-029 Community-Präfix im Paketnamen

* Status: **entschieden** (2026-09-04)
* Das Paket heißt `neanderfunk-nodeplacer`, das Projektverzeichnis
  `neanderfunk-nodeplacer`.
* Grund: Die Herkunft soll am Namen ablesbar sein. Die übrigen Pakete des
  Feeds (`eulenfunk-*`, `gluon-*`) werden demnächst ebenfalls umbenannt,
  das aber später und nicht im Rahmen dieses Projekts.
* **Unverändert bleiben die Laufzeitnamen**, weil sie das Ding benennen und
  nicht das Distributionspaket, und weil sie schon auf Knoten getestet sind:
  `/usr/sbin/nodeplacer`, `/usr/sbin/nodeplacer-fetch`,
  `/etc/config/nodeplacer`, der site.conf-Block `nodeplacer`,
  `/usr/lib/lua/nodeplacer/`, `/usr/lib/micron.d/nodeplacer`,
  `/tmp/nodeplacer.state` und der Dateiname `nodeplacer.manifest`.
  Einzige Ausnahme: Der respondd-Provider heißt
  `/usr/lib/respondd/neanderfunk-nodeplacer.so`, weil `gluon.mk` ihn nach
  `PKG_NAME` benennt; das Feld in nodeinfo bleibt `software.nodeplacer`.
  Dasselbe Muster benutzen andere Community-Pakete (z. B.
  `ffac-ssid-changer` mit kurzen Laufzeitpfaden).

## D-030 Keys und Threshold der Ziel-Domain in der Steuerdatei, Trust Anchor

* Status: **entschieden** (2026-09-04); der Default des Thresholds bei neu
  angelegter Branch-Section ist **abgelöst** durch D-032
* Drei Eigenschaften der Ziel-Domain sind **unabhängig** voneinander und
  werden in der Steuerdatei einzeln angegeben, wenn sie abweichen:
  Branch-Name (`branch=`), Keys (`pubkey=`) und Mindestzahl gültiger
  Signaturen (`good_signatures=`). Default ist jeweils der Wert des Knotens;
  innerhalb der eigenen Community steht deshalb nur `mirror=` in der Zeile.
* Anlass: Eine fremde Community kann ihre Firmware mit anderen Keys und
  einem anderen Threshold freigeben. Neanderfunk verlangt drei Signaturen,
  andere verlangen zwei; mit dem lokalen Threshold würde das fremde
  `stable.manifest` grundlos abgelehnt.
* Behobener Fehler: Bisher wurden mitgelieferte Keys nur benutzt, wenn die
  Branch-Section lokal fehlte. Bei gleichem Branch-Namen, dem Normalfall,
  wurden sie stillschweigend ignoriert.
* Alles bleibt RAM-only (D-012): `uci set` ohne `commit`, Wirkung für genau
  einen Autoupdater-Lauf, nach dem Reboot weg.
* Schutz vor Unsinn: Der Threshold muss eine positive Zahl sein und darf die
  Zahl der wirksamen Keys nicht überschreiten. Fehlt der Threshold bei einer
  neu angelegten Branch-Section, gilt die Zahl der übergebenen Keys (heute:
  die eigene Vertrauensstufe, D-032).
* **Trust Anchor:** Bei diesem Eingriff sind es zu 100 Prozent die
  Signaturen unter `nodeplacer.manifest`, weil damit fast beliebige Dinge
  gemacht werden können. Die eingebackenen Firmware-Keys wirken hier nicht
  mehr als zweiter Anker. Wer `nodeplacer.good_signatures` in der site.conf
  setzt, bestimmt damit das gesamte Sicherheitsniveau des Verfahrens.

## D-031 Keys und Threshold für die Steuerdatei kommen aus dem aktiven Autoupdater-Branch

* Status: **entschieden** (2026-09-04)
* Die Steuerdatei wird mit den Keys **und** der Mindestzahl Signaturen des
  Branches geprüft, auf dem der Knoten laut Flash steht
  (`autoupdater.settings.branch`, dann `autoupdater.<branch>.pubkey` und
  `.good_signatures`).
* Begründung: Wer eine Firmware für diesen Knoten freigeben darf, darf ihn
  auch verschieben. Ein Knoten auf `stable` mit drei geforderten Signaturen
  verlangt drei auch für die Steuerdatei; einer auf `broken` mit einer
  verlangt eine.
* `nodeplacer.good_signatures` und `nodeplacer.pubkeys` in der site.conf
  sind damit **optionale Overrides** und in der Regel nicht sinnvoll. Der
  Override gewinnt, wenn er gesetzt ist; das ist getestet.
* Vorher war `nodeplacer.good_signatures` Pflicht in der site.conf, während
  die Keys schon auf den Branch zurückfielen. Das war unsymmetrisch und
  hätte bei einem Knoten im `broken`-Branch einen unpassenden Threshold
  erzwungen.
* Fail closed: Fehlt der aktive Branch in der Autoupdater-Konfiguration und
  steht auch nichts in der site.conf, bricht `nodeplacer-fetch` mit
  Konfigurationsfehler ab, statt einen Threshold zu raten.
* Klarstellung (2026-09-04): Das `branch=` in einer Firmware-Zeile der
  Steuerdatei hat **keinen** Einfluss auf diesen Threshold.
  `nodeplacer-fetch` verifiziert die Steuerdatei komplett, bevor er auch nur
  eine Zeile daraus parst; er kennt zu diesem Zeitpunkt keine Einträge, nur
  den Kopf. Maßgeblich ist ausschließlich der Branch, auf dem der Knoten
  laut Flash gerade läuft (`autoupdater.settings.branch`). `branch=` im
  Eintrag sagt dem später aufgerufenen Autoupdater nur, unter welchem Namen
  er die Firmware am **neuen** Mirror sucht (`<mirror>/<branch>.manifest`);
  das ist ein völlig getrennter Vorgang mit eigener Signaturprüfung durch
  den Autoupdater selbst (siehe Abschnitt 3.2 in DESIGN.md).
* Es gilt der Wert des **aktiven** Branches. Ein Maximum über alle
  konfigurierten Branches ist ausdrücklich nicht gemeint.

## D-032 Threshold für die Zielfirmware folgt der eigenen Vertrauensstufe, nicht dem Namen des Ziel-Branches

* Status: **entschieden** (2026-09-04, echter Bug auf dem Testknoten
  gefunden und behoben)
* Fehler: Ohne `good_signatures=` im Eintrag fiel der Threshold für die
  Zielfirmware bisher auf `autoupdater.<zielbranch>.good_signatures`
  zurück, sofern der Branch-Name lokal schon existierte. Auf dem Testknoten
  (aktiver Branch `broken`, dort Threshold 1, `nodeplacer.good_signatures=2`
  als Override) führte das dazu, dass ein Umzug mit Ziel-Branch `stable` den
  dort schon konfigurierten, aber für diesen Vorgang völlig unbeteiligten
  Threshold 3 verlangte, statt der 2, mit denen die Steuerdatei selbst
  gerade erfolgreich geprüft worden war.
* Korrektur: Standardwert des Thresholds für die Zielfirmware ist jetzt die
  eigene aktuelle Vertrauensstufe des Knotens, exakt derselbe Wert, der
  schon zur Prüfung von `nodeplacer.manifest` diente
  (`nodeplacer.good_signatures` als Override, sonst der Threshold des
  **aktiven** Autoupdater-Branches, D-031). Wer eine Steuerdatei mit N
  Signaturen unterschreiben kann, darf den Knoten auch auf eine mit N
  Signaturen versehene Firmware schicken, unabhängig vom Namen des
  Ziel-Branches. `good_signatures=` im Eintrag bleibt ein expliziter
  Override obendrauf.
* Klargestellt: `branch=` im Eintrag beeinflusst **nur**, unter welchem
  Namen der später aufgerufene Autoupdater die Firmware am neuen Mirror
  sucht (`<mirror>/<branch>.manifest`); es hat nichts mit diesem Threshold
  zu tun (siehe Klarstellung in D-031).
* Auf dem Testknoten nachgewiesen: Mit dem Fix wurde ein echtes, nur mit
  zwei Signaturen versehenes `stable.manifest` einer Ziel-Domain akzeptiert
  (Log: "2 signatures required", nicht mehr 3).

## D-033 Kein UCI-Rückstand nach einem Lauf ohne Flash

* Status: **entschieden** (2026-09-04)
* Zusätzlich zum Fehler in D-032 fiel auf: Weder ein `-n`-Trockenlauf noch
  ein fehlgeschlagener echter Lauf setzten das UCI-Delta der
  Autoupdater-Branch-Section zurück. Ein überschriebener (zu niedriger oder
  fremder) Threshold oder eine Key-Liste blieb bis zum nächsten Reboot
  aktiv und hätte in der Zwischenzeit auch den regulären, per Cron
  laufenden Autoupdater beeinflusst, obwohl gar keine Firmware installiert
  wurde.
* Korrektur: Der Autoupdater läuft jetzt in beiden Fällen (`-n` und echt)
  als Kindprozess (`os.execute`, also fork+exec+wait) statt per `exec()`.
  Bei einem echten, erfolgreichen Lauf rebootet die Maschine ohnehin, bevor
  irgendein Lua-Code danach liefe; das Delta wird beim nächsten Boot ganz
  normal frisch aus dem Flash gelesen. In jedem anderen Fall (Fehlschlag
  oder `-n`, das definitionsgemäß nie flasht) kehrt die Kontrolle zurück,
  und `uci:revert('autoupdater', <branch>)` verwirft genau das Delta dieser
  einen Section, ohne zusätzliche Einträge in `uci changes` zu
  hinterlassen.
* Verworfen: alte Werte manuell merken und per `uci:set()` zurückschreiben
  (erster Vorschlag). Funktional gleichwertig, aber `uci:revert()` ist
  einfacher, weniger fehleranfällig und hinterlässt kein Journal.
* Auf dem Testknoten nachgewiesen: Nach einem erzwungenen Fehlschlag
  (unerreichbarer Zielmirror) stand `autoupdater.stable.good_signatures`
  wieder auf dem Wert im Flash, `uci changes autoupdater` zeigte keine
  `stable.*`-Einträge mehr.

## D-034 Config-Mode-Web-UI als eigenes, optionales Paket

* Status: **entschieden** (2026-09-04), Paketaufteilung durch D-039
  **abgelöst**
* Anlass: Der Schalter `disable` soll sich auch im Config-Mode setzen
  lassen, nicht nur per UCI.
* Neues Paket `neanderfunk-web-nodeplacer`, analog zu
  `ff-ap-timer`/`ff-web-ap-timer`: Der Kern (`neanderfunk-nodeplacer`)
  bleibt ohne Dependency auf `gluon-web-admin` installierbar, das Web-Modul
  ist optional und hängt zusätzlich von `+gluon-web-admin
  +neanderfunk-nodeplacer` ab.
* Platzierung (der einfachere Weg): ein eigener Tab "Nodeplacer" auf der
  bestehenden Seite "Advanced settings" (`admin`-Menü von
  `gluon-web-admin`), Gewicht 85, gedacht als "direkt nach 'Automatic
  updates' (80)". Kein neues Untermenü, keine Änderung an einem fremden
  Paket nötig: Jedes Feature dort registriert nur seinen eigenen
  `entry({"admin", "<name>"}, ...)`. In der Praxis liegt auf dem
  Testknoten noch ein Tab "Taster" (fremdes Paket, Gewicht dazwischen) vor
  Nodeplacer; erwartbar und harmlos, die relative Position zu "Automatische
  Updates" stimmt.
* Die UI zeigt eine positive Checkbox "Enabled" (nicht "Disable"),
  invertiert beim Schreiben auf `nodeplacer.settings.disable`, konsistent
  mit jedem anderen Tab auf dieser Seite (`gluon-web-autoupdater` macht es
  für `enabled` identisch, nur ohne Inversion, weil dessen UCI-Key schon
  positiv heißt).
* Vorbild für die Form/Section/Flag-API: das Modell von
  `gluon-web-autoupdater` (Apache-2.0), strukturell nachgebaut, kein Text
  übernommen.
* Vor der visuellen Bestätigung nur indirekt geprüft: Host-Test mit einem
  Form/Section/Flag/uci-Stub für die Default- und Schreiblogik, echter
  `opkg install` auf dem Testknoten für Dateiablage und Auflösung der
  Dependencies, `loadfile()` auf dem Lua-Interpreter des Ziels für die
  Syntax, luacheck fehlerfrei. Die eigentliche Rendering- und
  Interaktions-Pipeline war ungetestet, weil Gluons Config-Mode in einem
  eigenen Boot-Modus mit eigenem uhttpd läuft
  (`/lib/gluon/setup-mode/rc.d/S50uhttpd`), der nur nach explizitem
  (Re-)Start in diesen Modus erreichbar ist; ein zusätzlicher Reboot des
  Testknotens dafür war nicht vorgesehen.
* **Visuell bestätigt (Screenshot, 2026-09-05):** Tab "Nodeplacer"
  erscheint korrekt unter "Erweiterte Einstellungen", Titel,
  Beschreibungstext und Checkbox-Label sind aus der de.po übersetzt
  ("Aktiviert", Häkchen gesetzt = disable=0), das Formular rendert wie die
  übrigen Tabs (Zurücksetzen/Speichern). Damit ist D-034 vollständig
  verifiziert, nicht mehr nur per Code-Review.
* Das Sync-Skript glich damals beide Paketverzeichnisse ab
  (`neanderfunk-nodeplacer`, `neanderfunk-web-nodeplacer`).

## D-035 Optionales target=<site_code> als "schon da"-Kurzschluss

* Status: **entschieden** (2026-09-04)
* Leitlinie: `target` soll angegeben werden, um Schleifen zu verhindern,
  bleibt aber optional. Ohne `target` nimmt man das Risiko wiederholter
  Umzüge in Kauf; möglich sein muss es trotzdem.
* Anlass: Die Methode `domain` hat einen Kurzschluss ("Ziel-Domain =
  aktuelle Domain -> nichts tun"), die Methode `firmware` hatte keinen. Da
  `--force-version` den Versionsvergleich bewusst übergeht (die
  Zielfirmware trägt nach einem Umzug meist dieselbe Releasenummer), kann
  der Knoten ohne weitere Angabe "muss noch wechseln" nicht von "hat schon
  gewechselt, die Zeile ist nur noch nicht entfernt" unterscheiden.
* Neuer, optionaler Key `target=<site_code>` im Firmware-Eintrag. Vor jeder
  Aktion (vor dem UCI-Delta, vor dem Aufruf des Autoupdaters) vergleicht
  `nodeplacer` ihn mit `gluon.site.site_code()` des Knotens; bei
  Übereinstimmung endet der Lauf sofort (mit Logzeile), sonst geht es
  normal weiter.
* Nicht Pflicht: Bei einem Umzug in eine fremde Community (D-020) ist der
  exakte `site_code` der Ziel-Domain nicht immer bekannt, oder es gibt
  keinen in diesem Sinne. Ohne `target` bleibt der bestehende
  Versuchszähler (D-012: 3 Versuche in 7 Tagen, rollend) die einzige Bremse
  gegen wiederholtes, unnötiges Flashen: kein unendlicher Loop, aber auch
  kein sauberes "nichts zu tun".
* `target` für `firmware` und `target` für `domain` heißen bewusst gleich
  (beide meinen "wo soll der Knoten danach stehen"), haben aber
  unterschiedliche Wertebereiche: bei `domain` ein Domain-Code
  (Multi-Domain, operativ genutzt für `gluon-switch-domain`), bei
  `firmware` ein Site-Code (Single-Domain, rein zur Selbstprüfung). Eine
  Kollision in der Parser-Implementierung ist ausgeschlossen, da beide
  Methoden getrennte Key-Tabellen haben.

## D-036 Manifest-Linter als eigenständiges Python-3-Skript

* Status: **entschieden** (2026-09-04)
* Anlass: Auf dem Firmwareserver soll sich die Gültigkeit einer
  `nodeplacer.manifest` vor dem Signieren prüfen lassen, mit Exit-Code und
  möglichst ohne Dependencies.
* `lint-nodeplacer-manifest.py`, reine Python-3-Standardbibliothek (`re`,
  `sys`, `datetime`, `argparse`), keine Dependencies, läuft auf jedem
  halbwegs aktuellen Firmwareserver ohne Installation.
* Bildet die Regeln von `nodeplacer-fetch` (C: FORMAT/DATE/EXPIRES, Limits
  für Zeilen und Body) und `nodeplacer.manifest` (Lua: Eintragssyntax,
  `only_keys`, Pflichtfelder) von Hand nach. Es gibt keine gemeinsame
  Quelle zwischen Lua und Python, die Regeln müssen bei Änderungen an
  beiden Stellen gepflegt werden.
* Eine bewusste Abweichung: Der Linter prüft zusätzlich die Länge der
  Pubkeys (64 Hexzeichen = 32 Byte), was `manifest.lua` selbst nicht tut.
  Ein zu kurzer Key wird dort nicht abgelehnt, sondern erst viel später
  beim Laden in eine 32-Byte-UCI-Struktur beim Autoupdater stillschweigend
  verworfen, genau die Art Fehler, die ein Linter vor dem Signieren abfangen
  soll.
* Abgleich gegen den echten Lua-Parser (die Testdatei der Lua-Host-Tests
  durch beide Parser gejagt): Jede von `manifest.lua` akzeptierte Zeile
  bleibt fehlerfrei, jede abgelehnte erzeugt einen Fehler, bis auf die
  dokumentierte Abweichung bei der Länge der Pubkeys.
* Exit-Codes: 0 kein Fehler (Warnungen möglich), 1 mindestens ein Fehler
  (nicht signieren), 2 Aufruffehler (Datei nicht lesbar o. Ä.). Das
  entspricht der üblichen Linter-Konvention (shellcheck, yamllint).
* Bleibt ein reines Entwicklungs- und Serverwerkzeug und liegt **nicht** im
  Feed.

## D-037 `firmware` auch auf Multi-Domain-Firmware erlaubt

* Status: **entschieden** (2026-09-04)
* Beantwortet die letzte offene Design-Frage aus DESIGN.md Abschnitt 14:
  Ein Knoten mit Multi-Domain-Firmware darf per `firmware`-Eintrag auf ein
  anderes Image umgezogen werden, auch wenn ein reiner Domainwechsel (ohne
  Flash, ohne Reboot) möglich wäre.
* Umsetzung: `nodeplacer` prüft zu Beginn des `firmware`-Zweigs, ob
  `/lib/gluon/domains/` existiert, und schreibt in dem Fall eine Logzeile
  ("this is multi-domain firmware; installing another image via 'firmware'
  instead of switching domains locally"). Keine Blockade, keine Rückfrage:
  Wer die Steuerdatei signiert hat, weiß, warum der schwerere Weg gewählt
  wurde (z. B. um das Multi-Domain-Image ganz zu verlassen).
* Ungetestet wie der gesamte `domain`-Pfad, solange Multi-Domain
  zurückgestellt ist (D-026): kein Multi-Domain-Testimage vorhanden.
  (Überholt: siehe Übersicht.)

## D-038 Backport v2021.1.x zurückgestellt bis zu ausreichender Praxiserfahrung

* Status: **entschieden** (2026-09-05), **überholt**: Port im Branch
  `v2021.1.x` seit 04.10.2026
* Kein Backport-Build und keine v2021.1.x-spezifischen Anpassungen, bevor
  nodeplacer einen vollen Test und echten Produktiveinsatz mit mindestens
  12 Einsätzen an Feldknoten (nicht nur Testknoten) hinter sich hat. Grund:
  Das Paket ist noch in Bewegung (D-030 bis D-037 kamen alle nach dem
  ersten Produktivtest zustande); jede Änderung müsste sonst doppelt
  gepflegt werden, ohne dass klar ist, welcher Teil des Designs noch
  wackelt.
* Bleibt auf der Roadmap (README/D-002 nennen v2021.1.x weiterhin als
  Ziel), nur die Reihenfolge ändert sich: erst Reife zeigen, dann
  zurückportieren.
* Vorarbeit bleibt gültig: Der Quelltextvergleich in TESTING.md
  (gluon-switch-domain, Autoupdater-Optionen, check_site-API, respondd
  identisch bzw. kompatibel in v2021.1.2) ist die Grundlage für den
  Backport.

## D-039 Config-Mode-Paket wieder in neanderfunk-nodeplacer zusammengelegt

* Status: **entschieden** (2026-09-05)
* Anlass: ein Paket statt zwei; ob es den Tab im Config-Mode gibt, soll nur
  noch per site.conf einstellbar sein.
* Revidiert die Paketaufteilung aus D-034: `neanderfunk-web-nodeplacer`
  entfällt komplett, dessen Dateien (Controller, Modell, `i18n/de.po`)
  wandern zurück in `neanderfunk-nodeplacer/`.
* Der Makefile-Dependency-Trick, mit dem D-034 den Kern von
  `gluon-web-admin` freihalten wollte, ist damit aufgegeben:
  `neanderfunk-nodeplacer` hängt jetzt unbedingt von `+gluon-web-admin` ab.
  Trade-off bewusst zugunsten von "ein Paket, eine Sache zu pflegen"
  entschieden.
* Neu: `nodeplacer.config_mode` in der site.conf, optional, Boolean,
  Default `true`. Der Controller (`config-mode/controller/admin/nodeplacer.lua`)
  liest ihn zur Laufzeit via `site.nodeplacer.config_mode(true)` und
  registriert den Tab nur, wenn der Wert nicht `false` ist. Damit bleibt für
  Communities, die den Tab nicht wollen, dieselbe Wahlfreiheit wie vorher
  durch das separate Paket, nur als Konfigurationsschalter statt als
  Installationsentscheidung.
* `site.nodeplacer.config_mode(true)` ist sicher, auch wenn `nodeplacer` in
  der site.conf komplett fehlt: Das C-Modul von `gluon.site` propagiert eine
  interne "none"-Markierung durch beliebig tiefe Verkettungen und liefert
  bei einem abschließenden Aufruf mit Argument dieses Argument als Default
  zurück (verifiziert im Quelltext von `gluon-core/src/site.c`,
  `gluon_site_index`/`gluon_site_call`). Keine vorherige
  `site.nodeplacer() ~= nil`-Prüfung nötig, obwohl `510-nodeplacer` aus
  historischen Gründen (dort: um im Negativfall zusätzlich aufzuräumen) eine
  hat.
* `check_site.lua`: `nodeplacer.config_mode` optional, Boolean.
* Das Sync-Skript entfernte `neanderfunk-web-nodeplacer` beim nächsten Lauf
  einmalig aus dem Feed und glich danach nur noch `neanderfunk-nodeplacer`
  ab.

## D-040 CONFLICTS ohne "+"

* Status: **entschieden** (2026-09-06)
* Fehler: `CONFLICTS:=+gluon-hoodselector` war wirkungslos. Das führende `+`
  ist DEPENDS-Syntax; OpenWrt entfernt es nur dort.
* Beleg aus `include/package-ipkg.mk` (openwrt-23.05):
  `strip_deps=$(strip $(subst +,,$(filter-out @%,$(1))))` wird über
  `filter_deps` **ausschließlich** auf `DEPENDS` angewandt
  (`IDEPEND_$(1):=$$(call filter_deps,$$(DEPENDS))`), während `CONFLICTS`
  unverändert durchgereicht wird:
  `$$(call addfield,Conflicts,$$(call mergelist,$(CONFLICTS))`.
  Im Control-File stand also `Conflicts: +gluon-hoodselector`. Ein Paket
  dieses Namens gibt es nicht, der Konflikt hat nie gegriffen. Beide Pakete
  ließen sich gleichzeitig in ein Image nehmen, obwohl sie sich
  widersprechen (beide entscheiden über die Domain eines Knotens).
* Behoben: `CONFLICTS:=gluon-hoodselector`.
* **Dieselbe Vorlage ist upstream kaputt:** Gluons eigenes
  `package/gluon-hoodselector/Makefile` schreibt
  `CONFLICTS:=+gluon-config-mode-domain-select`. `gluon-logging` macht es
  dagegen richtig (`CONFLICTS:=gluon-web-logging`). Von dort stammt die
  falsche Schreibweise vermutlich.
* Merke für alle Makefiles dieses Projekts: Das `+` gehört nur in
  `DEPENDS`. In `CONFLICTS` und `PROVIDES` steht der reine Paketname.

## D-041 Branch-Override vor gluon-reconfigure verwerfen

* Status: **entschieden** (2026-09-12)
* Anlass: Der Autoupdater-Branch für einen `firmware`-Umzug steht nur im
  UCI-Delta (D-012/D-033). Committet während des Laufs jemand anderes (ein
  nacktes `uci commit`, `uci commit autoupdater` oder ein
  `gluon-reconfigure`, dessen `001-reset-uci` als Erstes alles committet),
  landet er im Flash. Site-Branches schreibt `500-autoupdater` beim nächsten
  Reconfigure neu; ein nur aus der Steuerdatei bekannter Branch bliebe mit
  dessen Mirrors, Keys und Threshold stehen und wäre im Config-Mode
  auswählbar. Dasselbe Muster wie beim ssid-changer und ap-timer im Feed
  (selten, aber billig zu verhindern).
* Umsetzung: `nodeplacer` schreibt vor dem Delta den Branch-Namen nach
  `/tmp/nodeplacer.autoupdater-override` und entfernt die Datei in
  `restore()`. Das neue `/lib/gluon/upgrade/000-nodeplacer` läuft vor `001`
  und verwirft bei vorhandener Datei genau das Delta dieser Section
  (`uci revert autoupdater.<branch>`). Der schon laufende Autoupdater hat
  seine Konfiguration gelesen und ist nicht betroffen.
* Ergänzend verweigert die `uci`-Hülle von `neanderfunk-banner` in
  interaktiven Shells ein nacktes `uci commit` bzw. `uci commit
  autoupdater`, solange die Datei existiert.

## D-042 Installiert heißt aktiv: Voreinstellungen ohne Site-Block

* Status: **entschieden** (2026-09-12)
* Leitlinie: Hat die Site keinen `nodeplacer`-Block, ist das Paket aber im
  Image, dann ist nodeplacer mit den Voreinstellungen aktiv.
* Bisher: Ohne `nodeplacer`-Block blieb das Paket untätig (keine Mirrors,
  kein Cron), respondd meldete trotzdem `enabled`, der Config-Mode zeigte
  den Tab. `check_site.lua` verlangte die Mirrors sogar zwingend.
* Jetzt ist der ganze Block optional. Fehlt ein Wert, gilt die
  Voreinstellung, aufgelöst zur Laufzeit vom aktiven Autoupdater-Branch:
  * Keys und Threshold wie bisher (D-031),
  * **Mirrors neu**: die Mirrors dieses Branches. Die Steuerdatei liegt dann
    neben dem Firmware-Manifest: `<autoupdater-mirror>/nodeplacer.manifest`,
    also je Branch-Verzeichnis (bei Neanderfunk je Domain) eine Datei.
  * `disable` 0, Cron immer eingerichtet, Config-Mode-Tab wie bisher per
    `config_mode` (Voreinstellung an).
* Zur Laufzeit statt beim Upgrade aufgelöst, damit ein Branch-Wechsel im
  Config-Mode (der kein Reconfigure auslöst) sofort gilt.
* `nodeplacer-fetch` lud die Autoupdater-Konfiguration dabei zweimal in
  denselben UCI-Kontext (Mirrors, dann Keys); das zweite `uci_load()`
  scheitert. Behoben über `uci_lookup_package()`.
* Am WDR3600 geprüft (nur RAM-Deltas): Der Rückfall greift, ohne jede
  Mirror-Quelle Exit 1 mit klarer Meldung.

## D-043 Antwort ohne "---" ist keine Steuerdatei

* Status: **entschieden** (2026-09-12, Folge von D-042)
* Manche Webserver beantworten jeden Pfad mit 200 und einer HTML-Seite
  (firmware.ffnef.de unter `/firmware/stable/.../sysupgrade/`). Das wurde
  als Steuerdatei mit 0 gültigen Signaturen abgelehnt (Exit 3) und wäre mit
  den Voreinstellungen aus D-042 auf jedem Knoten stündlich ins Log
  gegangen.
* Jetzt: Fehlt die Zeile `---` ganz, gilt der Mirror als "keine
  Steuerdatei" (Exit 2, leise, nächster Mirror). Eine echte Steuerdatei ohne
  Signaturen hat den Trenner und wird weiter abgelehnt.

## D-044 Mirrors je Domain

* Status: **entschieden** (2026-11-18); `pubkeys`/`good_signatures`
  **geändert** durch D-045
* Im Multi-Domain-Image erreicht jede Domain ihren Mirror unter der eigenen
  ULA (`http://[<ULA>::733]/firmware/nodeplacer`). Mit `in_site` ging nur
  ein gemeinsamer Mirror für alle Domains.
* Jetzt: `nodeplacer.mirrors` ist `in_domain`. Gluons check_site verbietet
  den Key damit im Multi-Image in der site.conf; jede Domain trägt ihre
  ganze Liste (Gluon führt Listen elementweise zusammen, eine Site-Liste
  plus Domain-Liste wäre also ohnehin falsch). Single-Domain bleibt bei der
  site.conf. `good_signatures`, `pubkeys`, `disable` und `config_mode`
  bleiben `in_site`.
* Zur Laufzeit ändert sich nichts: `510-nodeplacer` liest über
  `gluon.site` (Site und aktive Domain zusammengeführt) und schreibt
  `nodeplacer.settings.mirror`, das `nodeplacer-fetch` liest. Nach
  `gluon-switch-domain` (auch der nodeplacer-Methode `domain`) läuft beim
  Reboot `gluon-reconfigure` und damit 510 mit der neuen Domain.

## D-045 Keys und Threshold auch in der Domain-Datei

* Status: **entschieden** (2026-11-20; Konzept HVB-Ortung im Packages-Repo,
  docs/konzept-hvb-ortung.md 4.5, E1 bis E3)
* Anlass: Knoten in der Halteverbots-Defaultdomain `25_hvb` sollen mit einem
  eigenen Key und einer Unterschrift verschoben werden können, ohne drei
  Release-Unterschriften. Der Key liegt beim Ortungsdienst.
* `nodeplacer.pubkeys` und `nodeplacer.good_signatures` dürfen jetzt in der
  site.conf **oder** in der Domain-Datei stehen (check_site ohne
  `in_site`). Zur Laufzeit ersetzt eine Liste aus der Domain die der Site
  ganz (`merge_json` in libgluonutil führt nur Objekte zusammen). In
  `25_hvb` gilt dann nur der HVB-Key.
* **Oberes Limit (E3):** Setzt die Domain `good_signatures`, schreibt
  `510-nodeplacer` den kleineren Wert aus Domain und Threshold des
  laufenden Autoupdater-Branches. Eine Domain kann die Hürde für ihren Key
  also senken, nie über den Branch heben.
* **Nur `domain` (E2):** Setzt die aktive Domain-Datei `pubkeys` oder
  `good_signatures`, lehnt `nodeplacer` Zeilen der Methode `firmware` ab.
  Nach D-032 hätte dieselbe Vertrauensstufe sonst auch für einen
  Firmwarewechsel gereicht. Gelesen wird bei jedem Lauf direkt aus
  `/lib/gluon/domains/<domain>.json`, nicht aus uci.
* Ziel gleich eigener Domain: wie bisher stiller Abbruch (Zeile veraltet).
* Nach dem Verschieben läuft beim Reboot `gluon-reconfigure`, die neue
  Domain hat die Werte nicht, es gelten wieder Site und Branch.
* Mirrors bleiben `http://`: `nodeplacer-fetch` hat kein TLS.
