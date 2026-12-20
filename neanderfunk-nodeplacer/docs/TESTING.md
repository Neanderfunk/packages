# Tests

## Stand

Stand 20.12.2026. Darunter die Protokolle in zeitlicher Reihenfolge; sie
beschreiben jeweils den damaligen Stand (Gluon v2023.2.x, Single-Domain bis
in den November 2026).

| Prüfgegenstand | getestet am | wo | offen |
|---|---|---|---|
| Lua-Policy (`nodeplacer`) | 2026-09-04 | x86-64-VM | |
| C-Helfer `nodeplacer-fetch`, respondd | 2026-09-04 | x86-64-VM | |
| Methode `firmware`, echter Flash | 2026-09-04, 2026-09-14 | x86-64-VMs, Serienimage | |
| Methode `firmware` an echter Hardware | 2026-09-18 | Xiaomi Mi 4A Gigabit | |
| Keys und Threshold (D-030 bis D-033) | 2026-09-04 | x86-64-VM | |
| Config-Mode-Tab (D-034, D-039) | 2026-09-05 | Testknoten, Screenshot | |
| Methode `domain` im Multi-Image | 2026-11-20 | x86-64-VM, WS-AP3825i | |
| Keys und Threshold aus der Domain (D-045) | 2026-11-20 | x86-64-VM, Stub | check_site im Build, echte Signatur mit dem Key des Ortungsdienstes |
| Methode `domain` an Feldknoten | seit 2026-11 im Feld benutzt | [matrix-domainwechsel](../../docs/matrix-domainwechsel.md) | |
| Communitywechsel mit Zwischenfirmware | | | ungetestet |

## Host-Tests

`tests/run.sh` im Entwicklungs-Repo (braucht lua5.1). Prüft `manifest.lua` (Parser, strikte
key=wert-Validierung, Datumsparser) und `state.lua` (rollendes
Versuchsfenster, Replay-Schutz, Datei-Roundtrip).

## Ursprünglicher Testknoten (09/2026)

x86-64-VM (qemu), Gluon v2023.2.5+, Site `nef-21_dias`, Single-Domain,
235 MB RAM. Zugriff und Hilfsskripte (`scripts/`, Testschlüssel unter
`keys/`) lagen im Entwicklungs-Repo.

Vorhanden auf dem Knoten: libecdsautil, libuclient, libuci, libubox, lua
5.1, luaposix, simple-uci, gluon-switch-domain, uclient-fetch. Nicht
vorhanden: `ecdsautil`-CLI (wie erwartet), Toolchain.

### Aufbau

* `scripts/node-push.sh` kopiert `luasrc/` an die echten Pfade und führt
  `510-nodeplacer` aus.
* `scripts/node-fetch-stub.lua` ersetzt `nodeplacer-fetch`, solange der
  C-Helfer nicht gebaut ist: lädt per uclient-fetch, gibt den Teil vor
  `---` **ohne Signaturprüfung** aus.
* Manifest lokal unter `/lib/gluon/status-page/www/nodeplacer/` (uhttpd-
  Home), Mirror `http://[::1]/nodeplacer`, UCI nur per `uci set` ohne Commit.

### Protokoll 2026-09-04 (Lua-Policy mit Stub)

| Fall | Ergebnis |
|---|---|
| Trockenlauf `firmware`, Ziel `10_wlf` stable | ok: autoupdater -n holt `stable.manifest` von firmware.ffnef.de, prüft 3 Signaturen mit den vorhandenen Pubkeys, lädt 20,6 MiB, Hash und `sysupgrade --test` ok, Abbruch wegen Simulation. Laufzeit 2,5 s. |
| Nicht adressiert | still, Exit 0 |
| `domain` auf Single-Domain-Firmware | abgelehnt, Log "firmware has no domains" |
| Ungültige Zeilen (doppelter branch, unbekannter Key, positional target) | je eine Logzeile, keine Aktion |
| 3 Versuche im Fenster | "waiting", keine Aktion |
| Manifest älter als zuletzt angewandt | ignoriert |
| `disable=1` | still, Exit 0 |
| Branch unbekannt, keine Pubkeys | abgelehnt |
| Branch unbekannt, Pubkeys im Manifest | Branch-Section nur im UCI-Delta (`uci changes`), `/etc/config/autoupdater` unverändert; autoupdater liest das Delta |
| Zweite Instanz | "another instance is running" |
| `autoupdater` bzw. `sysupgrade` läuft (Prozess-Scan) | "autoupdater is running, not touching anything" bzw. sysupgrade, Exit 0 |
| `-n` räumt `/tmp/firmware.bin` auf, kein Zustand geschrieben | ok, "no-action run finished, autoupdater exit 0" |

Hinweis: Die Meldungen "error downloading manifest: Connection failed"
des regulären Autoupdaters im Log sind Normalzustand; meist ist nur einer
der vier konfigurierten Mirrors erreichbar.

Hinweis zum Prozess-Scan-Test: `cp /bin/sleep /tmp/autoupdater` taugt
nicht, weil `sleep` ein busybox-Applet ist und die Kopie mit dem Namen
`autoupdater` sofort mit "applet not found" endet. Stattdessen `/usr/bin/lua`
kopieren und damit schlafen.

### Damals noch nicht getestet

Alle Punkte sind inzwischen erledigt, siehe [Stand](#stand).

* `domain`-Pfad (in der VM und an einem Testgerät bestanden am 2026-11-20,
  seitdem im Feld).
* Echter Flash in eine andere Domain (ohne `-n`). Der Trockenlauf zeigt,
  dass alles bis unmittelbar vor `sysupgrade` funktioniert.
* C-Helfer `nodeplacer-fetch` (Signaturprüfung, Kopfprüfung, Exit-Codes):
  braucht den Gluon-Build.
* respondd-Provider.
* check_site.lua und 510 mit echtem `nodeplacer`-Block in site.conf.

## Build-Umgebung für den C-Helfer und ein Testimage

* Gluon v2023.2.6 in einem lokalen Baum, `make update` gelaufen.
* `site/` = `https://firmware.ffnef.de/stable/21_dias.key/site` (site.conf,
  site.mk, modules, i18n, image-customization.lua) plus:
  * `modules`: Feed `nodeplacer` = lokaler Checkout des Entwicklungs-Repos
    (Commit in `PACKAGES_NODEPLACER_COMMIT`, nach Änderungen am Paket
    nachziehen und `make update` bzw. `git -C packages/nodeplacer pull`;
    der Feed-Alias heißt `nodeplacer`, das Paket darin
    `neanderfunk-nodeplacer`).
  * `image-customization.lua`: `'neanderfunk-nodeplacer'` in der Paketliste.
  * `site.conf`: Block `nodeplacer = { mirrors = {...}, good_signatures = 3 }`.
* Build im Gluon-Container (`contrib/docker`). Grund: Ubuntu 26.04 auf dem
  Host liefert `install`, `ls`, `sort`, `date`, `stat` aus uutils, `find` ist
  bfs und `grep` ist ugrep; der OpenWrt-Prereq-Check lehnt schon `install`
  ab.
* Der Container-Build braucht `--build-arg TARGETOS=linux --build-arg
  TARGETARCH=amd64`, sonst 404 beim editorconfig-checker-Download.

### Protokoll 2026-09-04, zweiter Teil: C-Helfer und respondd auf dem Knoten

Paket `nodeplacer_0.1-1_x86_64.ipk` (13 KB, damals noch ohne
Community-Präfix) aus dem Container-Build per
`opkg install` eingespielt. Postinst meldet Status 1, weil `check_site.lua`
gegen die site.json des Knotens läuft, die noch keinen `nodeplacer`-Block
hat; im Imagebuild läuft der Check zur Bauzeit. Dateien sind vollständig
installiert.

Signaturtests mit drei Testschlüsseln (`keys/test-sign-*`), Pubkeys per
`uci add_list nodeplacer.settings.pubkey` (Delta, kein Commit), Manifeste
mit `scripts/sign-test-manifest.sh` signiert:

| Fall | Ergebnis |
|---|---|
| 3 von 3 Signaturen gültig | Body auf stdout, Exit 0 |
| `good_signatures=4` bei 3 Schlüsseln | "only 3 valid public keys, but 4 signatures required", Exit 1 |
| Pubkey-Fallback auf Autoupdater-Branch (falsche Schlüssel) | "0 valid signatures, 3 are required", Exit 3 |
| Mirror liefert 404 | "no manifest found on any mirror", Exit 2 |
| Mirrors auf der Kommandozeile, erster 404 | zweiter Mirror wird genommen, Exit 0 |
| `EXPIRES` in der Vergangenheit | "expired", Exit 3 |
| `FORMAT=2` | "unsupported FORMAT", Exit 3 |
| `EXPIRES` fehlt | "missing DATE or EXPIRES", Exit 3 |
| Ein Byte im Body nach dem Signieren geändert | 0 gültige Signaturen, Exit 3 |
| `DATE` in der Zukunft (Uhr des Knotens) | Warnung "clock seems to be incorrect", bei Uptime > 600 s weiter (wie Autoupdater) |
| Kompletter Trockenlauf `nodeplacer -n` mit echtem Helfer, signiertem Manifest, Ziel 10_wlf | Autoupdater lädt und prüft das 10_wlf-Image, Abbruch wegen Simulation, Image aufgeräumt, kein Zustand geschrieben |
| respondd | `nodeinfo.software.nodeplacer` = `{"enabled":true}` bzw. mit `target`, `attempts`, `last_manifest_date` aus `/tmp/nodeplacer.state` |

Damit sind alle Bausteine einzeln und im Zusammenspiel auf dem Knoten
verifiziert. Offen bleibt der echte Flash (ohne `-n`) und der
`domain`-Pfad (Multidomain-Image).

### Protokoll 2026-09-04, dritter Teil: Imagebuild und lokaler End-to-End-Flash in qemu

* Imagebuild x86-64 im Container: `gluon-nef-21_dias-26090405npt-x86-64`
  (factory .img.gz/.vdi/.vmdk, sysupgrade .img.gz, `stable.manifest`).
  Hinweis im Log "recursive dependency detected ... babeld" stammt aus
  dem OpenWrt-Feed und ist unabhängig von nodeplacer.
* Factory-Image lokal in qemu (KVM, 256 MB, zwei virtio-NICs im
  Usermode-Netz, serielle Konsole per Telnet-Socket). Achtung: die VM wählt sich über Tunneldigger real ins Mesh
  der Domain ein; nach dem Test herunterfahren.
* Nach dem ersten Boot: `510-nodeplacer` hat `mirror` (beide Einträge aus
  site.conf), `good_signatures=3`, `disable=0` geschrieben und
  `/usr/lib/micron.d/nodeplacer` mit Zufallsminute angelegt. WAN ist eth1.
* Lokaler Manifest- und Firmware-Server: `python3 -m http.server 8080` auf
  dem Host, aus dem Gast als 10.0.2.2 erreichbar. Serviert
  `nodeplacer.manifest` (Testschlüssel, Eintrag für Node-ID 525400123456,
  `branch=nptest`, `pubkey=` x3) und `fw/nptest.manifest` (Kopie des
  gebauten `stable.manifest` mit `BRANCH=nptest`, mit Testschlüsseln
  signiert) plus das Sysupgrade-Image.
* Trockenlauf `nodeplacer -n`: Branch `nptest` unbekannt, Section mit den
  Manifest-Pubkeys nur im UCI-Delta, Autoupdater holt `nptest.manifest`
  vom Host, prüft 3 Signaturen, lädt und prüft das Image, Abbruch.
* **Echter Lauf `nodeplacer`**: Autoupdater flasht, Gast bootet neu.
  Danach: gleiche Release (gleiches Image, gewollt), `authorized_keys`
  erhalten (Konfiguration überlebt sysupgrade), keine `nptest`-Section
  mehr, kein `/tmp/nodeplacer.state`, `nodeplacer.settings` wieder aus
  site.conf (Testschlüssel und lokaler Mirror aus dem Delta sind weg),
  Cronjob neu angelegt.

Damit ist der Firmware-Pfad vollständig nachgewiesen, ohne den
Testknoten anzufassen. Ein echter Domainwechsel des Testknotens (21_dias
nach 10_wlf über firmware.ffnef.de) ist mit Testschlüsseln im UCI-Delta
jederzeit möglich, braucht aber eine Freigabe.

### Protokoll 2026-09-04, vierter Teil: echter Domainwechsel des Testknotens

Zweiter Testknoten (x86_64-VM in einem Heimnetz, Gluon v2023.2.5, Release
25122513sta, Site `nef-21_dias`, mit Backup).

* `nodeplacer_0.1-1_x86_64.ipk` per opkg installiert (Postinst-Status 1
  wegen fehlendem site.conf-Block, wie dokumentiert).
* Einstellungen nur im UCI-Delta: Testschlüssel als `pubkey`,
  `good_signatures=3`, Mirror `http://[::1]/nodeplacer`. Signiertes
  Manifest lokal auf uhttpd:
  `<node_id> firmware branch=stable mirror=http://firmware.ffnef.de/firmware/stable/10_wlf/sysupgrade mirror=http://[<ULA>::733]/...`
* Trockenlauf `nodeplacer -n`: ok, Branch `stable` existiert lokal, daher
  keine Autoupdater-Änderung; das 10_wlf-Manifest wurde mit den echten
  Community-Schlüsseln des Knotens geprüft.
* **Echter Lauf `nodeplacer`**: Autoupdater flasht das 10_wlf-Image,
  Knoten bootet neu (SSH-Sitzung bricht wie erwartet ab, Rückkehr nach
  etwa zwei Minuten).
* Danach: Site-Code `nef-10_wlf`, Release 25122513sta, Hostname
  unverändert, SSH-Schlüssel erhalten, Autoupdater-Mirrors jetzt die
  von 10_wlf (aus der neuen site.conf), nodeplacer nicht mehr installiert
  (nicht Teil der 10_wlf-Firmware), kein Zustand, keine UCI-Delta-Reste.

Ergebnis: erster echter, serverseitig gesteuerter Domainwechsel eines
Knotens innerhalb der Community. Rückweg nach 21_dias funktioniert
identisch (Manifest mit 21_dias-Mirror).

### Lint

* luacheck 1.1.0 im Container: 0 Warnungen nach zwei Korrekturen
  (Variablen-Shadowing, leerer if-Zweig).
* shellcheck 0.9.0: nur Info-Hinweise (SC2012/2013/2016/2295) in den
  Hilfsskripten, keine Fehler.

### Backport-Check v2021.1.x (nur Quelltextvergleich, kein Build)

Vorhanden in v2021.1.2: `gluon.util` `glob`, `get_uptime`, `node_id`,
`readfile`, `log`, `contains`; `gluon-switch-domain`; micron.d-Cron;
`simple-uci` `get_bool`; `gluon.mk` mit `BuildPackageGluon` und
`GluonCheckSite`; respondd-Provider-API; Autoupdater-Optionen `-f`,
`--force-version`, `-b`, Mirrors als Argumente; `uclient.c` fast identisch.
Zu prüfen beim Backport: `alternatives()` in check_site (in 2021.1 evtl.
nicht vorhanden, dann `disable` nur als Zahl prüfen), OpenWrt 19.07
libuclient/CMake-Version für den C-Helfer.

### Nachtrag 2026-09-04: Umbenennung auf neanderfunk-nodeplacer

Paketname mit Community-Präfix (D-029). Geprüft nach der Umbenennung:

* `make update` und Paketbau im Container erfolgreich,
  `neanderfunk-nodeplacer_0.1-1_x86_64.ipk`. Wichtig: der Paket-Modus
  braucht vorher Gluons `config`-Target, sonst wird zwar kompiliert und
  nach staging installiert, aber kein ipk erzeugt (die alte
  `openwrt/.config` kannte den neuen Paketnamen noch nicht).
* Installation des umbenannten ipk auf dem Testknoten: alle Dateien am
  richtigen Platz. Einzige Änderung an den Laufzeitpfaden: der
  respondd-Provider heißt jetzt
  `/usr/lib/respondd/neanderfunk-nodeplacer.so`, weil `gluon.mk` ihn nach
  `PKG_NAME` benennt. Inhalt und Feldname (`nodeinfo.software.nodeplacer`)
  bleiben gleich; respondd lädt alle Module des Verzeichnisses.
  Danach wieder deinstalliert, der Knoten ist unverändert.

### Rückweg 2026-09-04: 10_wlf zurück nach 21_dias mit dem umbenannten Paket

Gleicher Ablauf wie der Hinweg, diesmal mit
`neanderfunk-nodeplacer_0.1-1_x86_64.ipk` und einem Manifest, das auf die
21_dias-Mirrors zeigt. Ergebnis: Site-Code wieder `nef-21_dias`, Hostname
und SSH-Schlüssel erhalten, Autoupdater-Mirrors wieder die von 21_dias,
Gateway der Domain 21 im Mesh, keine UCI-Reste, kein Zustand in `/tmp`.
Der Knoten lässt sich also in beide Richtungen verschieben.

Betriebshinweise vom Knoten: busybox dort kennt weder `setsid` noch
`nohup`; um `nodeplacer` über das Ende der SSH-Sitzung hinaus laufen zu
lassen, genügt `(nodeplacer > /tmp/np-run.log 2>&1 &)`. Der Reboot nach
dem Flash dauert rund zehn Sekunden, die VM ist also sehr schnell
wieder da.

### Protokoll 2026-09-04: Zielschlüssel und Zielschwelle (D-030)

Auf dem Testknoten in `nef-21_dias` (lokal: Branch `stable`, fünf
Community-Schlüssel, Schwelle 3), alle Läufe mit `-n`, also ohne Flash.
Manifest lokal per uhttpd, mit den drei Testschlüsseln signiert.

| Fall | Manifest-Eintrag | Ergebnis |
|---|---|---|
| T1 | nur `mirror=` | kein Delta, 5 Schlüssel / 3 Signaturen, Autoupdater prüft und lädt das echte 21_dias-Image |
| T2 | `good_signatures=2` | Delta nur `good_signatures='2'`, Schlüssel bleiben lokal, Lauf erfolgreich |
| T3 | `good_signatures=99` | Abbruch vor dem Autoupdater, **kein Delta** |
| T4 | ein fremder `pubkey=` | Abbruch (1 Schlüssel, Schwelle 3), **kein Delta** |
| T5 | drei Testschlüssel, `good_signatures=3` | Delta ersetzt die Schlüsselliste, Autoupdater lehnt das echte Manifest mit "0 valid signatures, 3 are required" ab |
| T6 | drei Testschlüssel, `good_signatures=1` | Delta setzt Schlüssel und Schwelle, Autoupdater lehnt ab ("0 valid signatures, 1 are required") |

T5 und T6 sind der eigentliche Nachweis: der Autoupdater prüft mit den
Schlüsseln aus dem Manifest, nicht mehr mit denen des Knotens. Früher
wurden mitgelieferte Schlüssel bei bekanntem Branch ignoriert, das echte
Manifest wäre durchgegangen.

`/etc/config/autoupdater` blieb in allen Läufen unverändert (Schwelle
dort weiterhin 3). Wichtig war die Reihenfolge im Code: erst prüfen, dann
ins Delta schreiben. In einer Zwischenfassung wurde zuerst geschrieben,
dadurch blieb nach T3 und T4 ein halb angewendetes Delta liegen, das bis
zum nächsten Reboot auch den regulären Autoupdater des Knotens hätte
scheitern lassen.

Nach dem Test: Paket deinstalliert, UCI zurückgesetzt, Manifeste und
Firmware-Datei entfernt, Knoten unverändert in `nef-21_dias`.

### Protokoll 2026-09-04: Vertrauensanker aktiver Autoupdater-Branch (D-031)

Auf dem Testknoten in `nef-21_dias`. Lokal: aktiver Branch `stable` mit
Schwelle 3, Branch `broken` mit Schwelle 1, je fünf Community-Schlüssel.
Als Schlüssel für die Steuerdatei die drei Testschlüssel per UCI-Delta,
zwei Manifeste, eines mit drei und eines mit einer Signatur. Geprüft mit
`nodeplacer-fetch`, also ohne jeden Flash.

| Fall | Konfiguration | Manifest | Erwartet | Ergebnis |
|---|---|---|---|---|
| A | nichts in site.conf, Branch `stable` | 3 Signaturen | angenommen | exit 0 |
| A | dito | 1 Signatur | abgelehnt | exit 3, "only carried 1 valid signature" |
| B | Branch im Delta auf `broken` (Schwelle 1) | 1 Signatur | angenommen | exit 0 |
| C | Override `good_signatures=1`, Branch `stable` | 1 Signatur | angenommen | exit 0 |
| C | ohne Override, Branch `stable` | 1 Signatur | abgelehnt | exit 3 |
| D | weder Schlüssel noch Schwelle gesetzt | 3 Testsignaturen | abgelehnt | exit 3, "0 valid signatures" (es gelten die Community-Schlüssel) |
| E | aktiver Branch existiert nicht | beliebig | Konfigurationsfehler | exit 1, "no autoupdater branch configured to take the keys and the signature threshold from" |

B ist der Nachweis für die Regel: derselbe Knoten, dasselbe Manifest,
nur der aktive Branch anders, und die Schwelle folgt. C zeigt, dass das
Override gewinnt, wenn es gesetzt ist. E zeigt das Verhalten fail closed.

Danach Paket deinstalliert, UCI zurückgesetzt, Knoten unverändert.

### Protokoll 2026-09-04: Zielschwelle folgt eigenem Vertrauensniveau (D-032/D-033)

Anlass: auf einem Testknoten (aktiver Branch `broken`, dort Schwelle 1;
`nodeplacer.good_signatures=2` als Override) wurde ein realer Umzug nach
`02_met` (Zielbranch `stable`, lokal mit fünf Schlüsseln und Schwelle 3
konfiguriert, aber gerade nicht aktiv) fälschlich abgelehnt: der Autoupdater
verlangte 3 Signaturen für das Zielmanifest, obwohl die Steuerdatei selbst
schon mit 2 als ausreichend akzeptiert worden war.

Nach dem Fix, alles mit `nodeplacer -n`:

| Test | Aufbau | Ergebnis |
|---|---|---|
| Erfolg | echtes, live signiertes `nodeplacer.manifest`, Ziel `02_met` stable | `branch stable: 5 pubkeys, 2 signatures required` (statt 3), Autoupdater akzeptiert das nur zweifach signierte `stable.manifest` von 02_met, lädt und prüft das Image |
| Nach dem Erfolg | `uci get autoupdater.stable.good_signatures` | `3` (Flash-Wert, sauber restauriert), `uci changes autoupdater` ohne `stable.*` |
| Echter Fehlschlag | Testschlüssel als Override, Ziel-Mirror `http://[::1]/nichts-hier` (404) | Steuerdatei akzeptiert (2/2 Testsignaturen), Autoupdater scheitert ("no usable mirror found", exit 1) |
| Nach dem Fehlschlag | `uci get autoupdater.stable.good_signatures` | `3`, `uci changes autoupdater` ohne `stable.*` |

Nebenbefund beim Testen: `opkg remove` erzeugt auf diesem Image erneut
Whiteouts (hier bewusst zum Deinstallieren am Testende, nicht durch ein
Buildscript). Manuell entfernt,
Knoten am Ende wieder ohne jede nodeplacer-Spur, `nef-21_dias`, 0 offene
UCI-Änderungen.

### Meilenstein 2026-09-04: erster Domainwechsel über den echten Produktions-Build

Nach dem Pin-Bump im regulären Build (Feed-Commit `104991a`, D-032/D-033
enthalten) hat ein Knoten über diesen Produktionsbuild erfolgreich die Domain
gewechselt. Das ist der erste Nachweis außerhalb der Container-Testbuilds
und Testknoten: das ganze Zusammenspiel aus
Site-Templates, Feed-Pin, gebautem Image und `nodeplacer` funktioniert im
regulären Build-Prozess.

### Protokoll 2026-09-04: neanderfunk-web-nodeplacer (Config-Mode-Tab)

* Build im Container: beide Pakete (`neanderfunk-nodeplacer`,
  `neanderfunk-web-nodeplacer`) kompilieren, inkl. i18n (`en`, `de` als
  `.lmo`). `build-x86-container.sh package` musste dafür angepasst
  werden: `{clean,compile}`-Klammer-Erweiterung funktioniert nicht unter
  dash/busybox ash (`/bin/sh` im Container), beide Ziele jetzt einzeln
  ausgeschrieben.
* Host-Test `tests/test_web_nodeplacer.lua` (Form/Section/Flag/uci-Stub):
  Default invertiert korrekt (`disable` unset/`0` -> Checkbox an,
  `disable=1` -> Checkbox aus), Schreiben in beide Richtungen korrekt,
  `Form:write()` committet `nodeplacer`. luacheck: 0 Warnungen in allen
  9 Dateien (inkl. neuer `config-mode*`- und `controller`-Globals in
  `.luacheckrc`).
* `opkg install` beider ipks auf dem Testknoten: alle Dateien des
  Web-Pakets am richtigen Platz (`config-mode/controller`,
  `config-mode/model`, `web/i18n/*.de.lmo`), `loadfile()` auf dem
  Ziel-Lua-Interpreter (derselbe, der es im Betrieb ausführt) parst das
  Modell fehlerfrei. Das Kernpaket meldete den bereits dokumentierten,
  harmlosen Postinst-Fehler (aktuelle site.json des Knotens hat gerade
  keinen `nodeplacer`-Block, weil der Knoten inzwischen selbstständig
  nach `02_met` verschoben wurde) - Dateien werden trotzdem installiert.
* Rendern/Absenden des Formulars war zu diesem Zeitpunkt noch nicht
  getestet, siehe Nachtrag unten.
* Danach beide Pakete deinstalliert, Whiteouts und Testdateien entfernt,
  Knoten ohne offene UCI-Änderungen (aktueller Site-Code: `nef-02_met`,
  Ergebnis des in der Zwischenzeit real erfolgten Domainwechsels über
  den Produktionsbuild, nicht durch diesen Test verändert).

### Bestätigung 2026-09-04: D-035 auf dem Produktionsbuild

Nach Pin-Bump auf den D-035-Commit, echter Lauf auf dem Testknoten (bereits
in `nef-02_met`, Manifest weiterhin mit einer Zeile für diesen Knoten,
jetzt mit `target=nef-02_met`):

```
nodeplacer: already at the target site (nef-02_met), nothing to do
```

Kein Flash, keine UCI-Änderung. Der zuvor beobachtete Reflash-Loop (altes
Szenario ohne `target=`) tritt mit dem Fix nicht mehr auf. Bestätigt auf
dem echten Produktionsbuild, nicht nur im Container-Test.

### Nachtrag 2026-09-05: Config-Mode-Tab visuell bestätigt

Ein Screenshot des echten Config-Mode (nur über einen eigenen Boot-Modus
mit eigenem uhttpd erreichbar, siehe oben) zeigt: Tab "Nodeplacer" erscheint auf
der "Erweiterte Einstellungen"-Seite, zwischen "Taster" (fremdes Paket) und
"Firmware aktualisieren"; Titel, Beschreibungstext und Checkbox-Label
("Aktiviert") sind korrekt aus der `de.po` übersetzt, Häkchen gesetzt
entspricht `disable=0`. Formular mit "Zurücksetzen"/"Speichern" wie die
übrigen Tabs auf der Seite. Damit ist D-034 vollständig verifiziert.

### Nachtrag 2026-09-05: Pakete zusammengelegt (D-039)

`neanderfunk-web-nodeplacer` entfällt, seine Dateien liegen jetzt in
`neanderfunk-nodeplacer/` (Config-Mode-Controller/Modell, `i18n/de.po`).
Das Paket hängt jetzt unbedingt von `+gluon-web-admin` ab; ob der Tab im
Config-Mode erscheint, steuert `nodeplacer.config_mode` in site.conf
(Default `true`). Alle Protokolleinträge oben, die noch von einem
separaten Web-Paket sprechen, beschreiben den damaligen Stand korrekt -
nur die Paketgrenze hat sich seither verschoben, die getesteten
Verhaltensweisen (Rendering, Übersetzung, Schreiblogik) sind unverändert
gültig. Host-Tests (`tests/test_web_nodeplacer.lua`, jetzt gegen den
neuen Pfad) und luacheck laufen grün.

### Protokoll 2026-09-14: Signaturschwelle aus der site.conf, echter Domainwechsel im Serienimage

Anlass (RC 2023.2.6): noch einmal belegen, dass nodeplacer auch mit
weniger Signaturen arbeitet und dass zu wenige abgewiesen werden. Ohne
eigenen Build, mit dem vorhandenen Serienimage
`gluon-nef-21_dias-26091411bro-x86-64` (Feed 377c7f5).

Aufbau:
* QEMU/KVM, 256 MB, zwei virtio-NICs im Usermode-Netz, **eigene MACs**
  `02:4e:50:14:09:01/02` (node_id `024e50140901`, nicht die QEMU-Vorgabe),
  Mesh-VPN aus (`gluon.mesh_vpn.enabled=0`): der Gast war
  nie im echten Mesh.
* site.json im Overlay des Gasts geändert, dann `gluon-reconfigure`:
  Autoupdater-Branch `nptest` (Mirror auf dem Test-Mirror, die drei
  Testschlüssel, `good_signatures=2`), im `nodeplacer`-Block
  Mirror auf den Test-Mirror und `good_signatures=2` (21_dias hat dort
  sonst Mirror firmware.ffnef.de/firmware/nodeplacer und 3), aktiver Branch
  `nptest`.
* Test-Mirror: uhttpd auf einer Labor-VM, Port 8081, nur aus dem
  Labornetz erreichbar. Ziel: das Serienimage `gluon-nef-48_rdvw-26091411bro-x86-64-sysupgrade`
  mit eigenem `nptest.manifest`. Signiert mit `ecdsautil` aus dem
  Gluon-Container; dazu ein vierter, fremder Schlüssel.
* Steuerdatei: `024e50140901 firmware branch=nptest
  mirror=http://<test-mirror>:8081/nptest/48_rdvw target=nef-48_rdvw`.

Ergebnis:

| Fall | Steuerdatei | Ziel-Manifest | Ergebnis |
| --- | --- | --- | --- |
| a1 | 1 gültige Signatur | - | abgewiesen: "only carried 1 valid signatures, 2 are required", nodeplacer-fetch Exit 3 |
| a2 | 1 gültige Signatur und 1 mit fremdem Schlüssel | - | abgewiesen, ebenso 1 gültige gezählt |
| c | 2 gültige | 1 gültige | Steuerdatei angenommen ("branch nptest: 3 pubkeys, 2 signatures required"), Autoupdater lehnt das Ziel-Manifest ab (1 von 2) - dieselbe Schwelle, D-032 |
| b, `-n` | 2 gültige | 2 gültige | Image geladen, sysupgrade-Prüfung bestanden, "Aborting successful upgrade because simulation was requested", Dienste wieder an |
| b | 2 gültige | 2 gültige | **Domainwechsel**: Autoupdater flasht, nach dem Neustart `site_code` nef-48_rdvw, Release 26091411bro aus 48_rdvw |
| Autoupdater allein | - | 1 bzw. 2 gültige (Branch `nptest`) | 1: "only carried 1 valid signatures, 2 are required"; 2: angenommen (Trockenlauf) |

Nach dem Wechsel: Konfiguration erhalten (Hostname, Mesh-VPN aus),
`/tmp/nodeplacer*` leer, `nodeplacer.settings` aus der site.conf von 48_rdvw
(eigener Mirror, 3 Signaturen) - die Test-Mirror und -Schwelle standen nur in
der geänderten site.json von 21_dias. Die Branch-Section `nptest` und
`autoupdater.settings.branch=nptest` blieben dagegen stehen: die hatte der
Testaufbau selbst per `gluon-reconfigure`/`uci commit` ins Flash
geschrieben, und Gluon lässt nicht aus der Site stammende Branches beim
Update stehen. Kein Nodeplacer-Rückstand (seine Overrides stehen nur im
Delta, D-012/D-033).

Damit belegt: Die Schwelle kommt aus der site.conf (hier 2 statt der 3 von
stable), weniger gültige Signaturen - auch mit einer zusätzlichen fremden -
werden abgewiesen, und dieselbe Schwelle gilt für das Firmware-Manifest der
Zieldomain.

### Protokoll 2026-11-20: Methode `domain` im Multi-Image (Labor)

Erster Test des `domain`-Pfads (D-026) an einem echten Multi-Image.

Aufbau:
* x86-64-VM im Labor, Image `26111912bro` (Multi-Image), Start in `21_dias`,
  Branch stable.
* Drei eigene ecdsautils-Testschlüssel. Auf der VM nur als uci-Delta:
  `nodeplacer.settings.pubkey` (drei Stück) und `mirror`.
  `good_signatures` 3 kam aus der Site.
* Steuerdatei `<node_id> domain target=<code>`, zurückdatiert, mit dem
  Linter (D-036) geprüft.

Ergebnis:

| Schritt | Ergebnis |
| --- | --- |
| `nodeplacer -n`, Ziel `19_agi` | "would switch to domain 19_agi (no-action)" |
| echter Lauf `21_dias` -> `19_agi` | `gluon-switch-domain`, ein Neustart. Danach Domain `19_agi`, Präfixe und Gateway von 19 über mesh-vpn, Hostname unverändert |
| `510-nodeplacer` nach dem Wechsel | `mirror` auf die Werte der Zieldomain gesetzt, `pubkey`-Delta weg, Cron-Minute neu gewürfelt, keine offenen uci-Änderungen |
| alte Steuerdatei (Ziel `19_agi`) in `19_agi` | Schleifenschutz: Ende still mit rc 0, ohne Logzeile |
| `19_agi` -> `21_dias` mit neuer datierter Datei | wie der Hinweg, zurück in `21_dias` mit Gateway von 21 |

Beobachtungen:
* `nodeplacer-fetch` mischt die konfigurierten Mirrors (gewollt). Ein nicht
  erreichbarer Mirror kostet dann über 2 min TCP-Timeout, bevor der
  nächste drankommt (in HOWTO.md aufgenommen).
* Ein Mirror auf einem Server, der selbst ein Bein im Mesh einer Domain hat,
  war aus einer anderen Domain über seine öffentliche IPv6 nicht
  erreichbar: Er schickte die Antworten über sein Mesh-Interface zurück.
  Der Rückweg ging über IPv4 und das WAN. Das stützt die
  HOWTO-Empfehlung "Mirror öffentlich, mindestens über IPv4".
* Jede Stunde schrieb `nodeplacer-fetch` "no manifest on any of the 2
  mirrors" als `daemon.err` ins Log (micrond schreibt stderr eines Jobs als
  err). Seit 20.12.2026 gibt `/usr/sbin/nodeplacer` diese Zeile bei Exit 2
  als `user.info` ins Syslog weiter, alle anderen Meldungen des Helfers
  bleiben err. Geprüft am NWA55AXE (26122000bro, Bind-Mount): ohne Terminal
  `user.info`, im Terminal auf dem Bildschirm, Exit 0.

### Protokoll 2026-11-20, zweiter Teil: Methode `domain` an echter Hardware

Gerät: Extreme WS-AP3825i (Testknoten), `26111912bro`, eigenes WAN, keine
Mesh-Nachbarn. Schlüssel und Mirrors wie in der VM (drei
eigene Testschlüssel, nur uci-Delta).

* `21_dias` -> `19_agi` -> `21_dias`, jeweils etwa 2,5 min vom Start bis SSH
  an der neuen Adresse.
* In `19_agi`: Gateway von 19, IPv4 ging. `510-nodeplacer` hatte die Mirrors
  auf die von 19 gesetzt, `pubkey`-Delta weg, keine offenen uci-Änderungen.
* Alte Steuerdatei in `19_agi`: still, rc 0.
* Rückweg mit einer neuer datierten Datei, per IPv4 über das WAN. Zurück
  in `21_dias`: Gateway von 21, Mirrors von 21, neue Cron-Minute.

Damals offen: der `domain`-Pfad an Feldknoten (seitdem im Feld benutzt).

### Protokoll 2026-11-20, dritter Teil: Schlüssel und Schwelle aus der Domain (D-045)

Gluon-x86-VM (Multi-Key 26111816bro, Domain `25_hvb`, Branch `stable`
mit `good_signatures` 3), geänderte `510-nodeplacer` und `nodeplacer`
eingespielt. `nodeplacer-fetch` durch einen Stub ersetzt, der den
Manifest-Rumpf ohne Signaturprüfung ausgibt; Läufe mit `-n`. Die
Domain-Datei wurde je Fall umgeschrieben, als HVB-Schlüssel diente der
echte Pubkey des Ortungsdienstes.

| Fall | Ergebnis |
|---|---|
| Domain ohne Schlüssel/Schwelle, Zeile `firmware` | wie bisher: Weg zum Autoupdater (hier "branch ... not configured"), keine neue Sperre |
| Domain `pubkeys={HVB}`, `good_signatures=1`, eigene Mirrors | uci: Schwelle 1, nur der HVB-Pubkey, Domain-Mirror |
| dazu Zeile `firmware` | abgelehnt: "the domain sets its own keys or threshold, only the method "domain" is accepted", rc 1 |
| dazu Zeile `domain target=21_dias` | "would switch to domain 21_dias (no-action)", rc 0 |
| dazu Zeile `domain target=25_hvb` | still, rc 0 |
| Domain `good_signatures=5` (über Branch 3) | uci: Schwelle 3 (Obergrenze) |
| Domain nur `good_signatures=1`, ohne pubkeys | uci: Schwelle 1, Schlüssel aus dem Branch; `firmware` abgelehnt |
| Domain-Datei zurück | uci wieder wie vorher |

Nicht getestet: check_site im Build (Pfad ohne in_site/in_domain wie in
Gluons eigenen check_site-Dateien), echte Signaturprüfung mit dem
HVB-Schlüssel (kommt mit der Steuerdatei des Ortungsdienstes).

