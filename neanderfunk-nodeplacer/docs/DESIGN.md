# Design: nodeplacer

Dieses Dokument beschreibt den Ist-Zustand des Pakets (Stand 20.12.2026,
Branch `v2025.1.x`). Entscheidungen mit Begründung und ihre Geschichte
stehen in [DECISIONS.md](DECISIONS.md).

## 1. Problem

Ein Knoten läuft in einer Domain, in die er nicht gehört: falsche Firmware
geflasht, Umzug der Knotenbetreibenden, Neuzuschnitt von Domains,
Knotenbetreibende nicht erreichbar. Die Community möchte ihn **gezielt und
einzeln** in die richtige Domain bringen, ohne physischen Zugriff und ohne
die Knotenbetreibenden zu brauchen.

Bestehende Mittel greifen nicht:

* hoodselector braucht Geokoordinaten und Multi-Domain und entscheidet
  dezentral; er lässt sich nicht für einen einzelnen Knoten übersteuern.
* scheduled-domain-switch verschiebt ganze Domains, nicht einzelne Knoten.
* Der Autoupdater kennt nur "gleiche Domain, neuere Version".

## 2. Grundidee

Der Knoten holt regelmäßig eine **signierte Steuerdatei**
(`nodeplacer.manifest`) von einem Server der eigenen Community, prüft die
Signaturen mit den schon vorhandenen Autoupdater-Keys und schaut, ob er
selbst darin adressiert ist. Wenn ja, führt er den beschriebenen Wechsel
aus.

Die Steuerdatei übernimmt bewusst das Format des Autoupdater-Manifests
(Kopfzeilen, Nutzdaten, `---`, Signaturen), damit Signierwerkzeuge
(`contrib/sign.sh`, `ecdsasign`), Keys und Denkweise der Maintainer
unverändert weiterverwendet werden können.

## 3. Betriebsmodi

Die Firmware kann Single-Domain oder Multi-Domain sein; die Steuerdatei kann
pro Knoten eine von zwei Methoden anweisen.

### 3.1 Methode `domain` (nur Multi-Domain-Firmware)

Ziel ist eine Domain, die in der installierten Firmware enthalten ist. Seit
20.11.2026 getestet und im Feld benutzt.

1. Prüfen: `/lib/gluon/domains/<ziel>.json` existiert, `<ziel>` ungleich
   `gluon.core.domain` (sonst ist nichts zu tun).
2. `gluon-switch-domain <ziel>` aufrufen. Das setzt `switch_domain`,
   committet und rebootet; beim Boot wendet gluon-core den Wechsel an.
3. Kein eigenes Herumschreiben an `gluon.core.domain`, kein eigenes
   `gluon-reconfigure`.

Ist die Ziel-Domain nicht in der Firmware enthalten, ist dieser Weg
unmöglich; die Steuerdatei muss dann die Methode `firmware` verwenden. Der
Knoten lehnt eine unpassende Anweisung mit Logmeldung ab.

### 3.2 Methode `firmware` (Single-Domain, auch Multi-Domain möglich)

Ziel ist eine andere Firmware derselben Community, deren Image auf dem
Autoupdate-Server der Ziel-Domain liegt.

**"Schon da"-Kurzschluss (D-035):** optionales `target=<site_code>` im
Eintrag. Stimmt es mit `gluon.site.site_code()` des Knotens überein, endet
der Lauf sofort, still bis auf eine Logzeile, noch vor dem UCI-Delta und dem
Aufruf des Autoupdaters. Ohne `target` kann der Knoten "muss noch wechseln"
nicht von "hat schon gewechselt" unterscheiden, weil `--force-version`
(Punkt 3 unten) den Versionsvergleich bewusst umgeht; der Versuchszähler
(D-012) begrenzt dann die Wiederholungen, ersetzt aber kein sauberes "nichts
zu tun". `target` ist deshalb dringend empfohlen, bleibt aber optional für
Umzüge in eine fremde Community, deren `site_code` nicht bekannt ist (D-020).

1. Mirrors der Ziel-Domain kommen aus der Steuerdatei.
2. Branch: aus der Steuerdatei, sonst der aktuelle
   `autoupdater.settings.branch`.
3. Keys und Threshold: aus der lokalen UCI-Branch-Section `<branch>`, soweit
   die Steuerdatei nichts anderes angibt (Abweichungen siehe unten). Was
   abweicht, kommt ins UCI-Delta. Existiert die Section lokal nicht, sind
   `pubkey=`-Angaben Pflicht.
4. Aufruf des regulären Autoupdaters mit Overrides auf der Kommandozeile:

   ```
   autoupdater -f --force-version -b <branch> <mirror1> [<mirror2> ...]
   ```

   * `-f` ignoriert `enabled=0` und die Update-Wahrscheinlichkeit.
   * `--force-version` erlaubt eine gleiche oder ältere Versionsnummer.
   * Mirrors auf der Kommandozeile ersetzen die konfigurierten.
5. Der Autoupdater prüft das Firmware-Manifest der Ziel-Domain, lädt das
   Image, prüft Hash und `sysupgrade --test`, flasht und rebootet. Der dafür
   geltende Threshold ist die eigene aktuelle Vertrauensstufe des Knotens,
   nicht ein Wert, der zufällig lokal unter dem Namen des Ziel-Branches
   konfiguriert ist (D-032, siehe unten).
6. Nach dem Boot schreibt die neue Firmware ihre eigenen Mirrors und Keys aus
   ihrer site.conf nach UCI. `settings.branch` bleibt erhalten.

Abweichungen der Ziel-Domain (D-030): Branch-Name, Keys und Mindestzahl
Signaturen sind drei unabhängige Eigenschaften. Die Steuerdatei gibt nur an,
was abweicht:

| Ziel-Domain weicht ab in | Key in der Steuerdatei | Wirkung |
|---|---|---|
| nichts | keiner | Branch, Keys und Threshold des Knotens gelten |
| Branch-Name | `branch=` | anderer Name der Section, Dateiname und `BRANCH=`-Wert |
| Keys | `pubkey=` | überschreibt `pubkey` der Branch-Section im Delta |
| Threshold | `good_signatures=` | überschreibt `good_signatures` im Delta |

**Default des Thresholds (D-032):** Ohne `good_signatures=` im Eintrag ist
der Threshold **nicht** der Wert, der zufällig schon lokal unter dem Namen
des Ziel-Branches konfiguriert ist (der kann von einem Branch stammen, auf
dem der Knoten gerade gar nicht läuft, also veraltet oder unpassend sein).
Maßgeblich ist stattdessen die eigene aktuelle Vertrauensstufe des Knotens:
derselbe Wert, der schon `nodeplacer.manifest` selbst prüfte (Override
`nodeplacer.good_signatures`, sonst der Threshold des **aktiven**
Autoupdater-Branches, D-031). Wer eine Steuerdatei mit N Signaturen
unterschreiben kann, darf den Knoten auch auf eine Firmware schicken, die nur
N Signaturen trägt, unabhängig davon, welchen Branch-Namen die Firmware dort
verwendet.

Alles davon landet **nur im UCI-Delta** (`uci set` ohne `commit`, also
`/tmp/.uci`). libuci wendet das Delta beim Laden an, der Autoupdater sieht
die Werte, nach dem Reboot sind sie weg. Das gilt auch, wenn die
Branch-Section lokal schon existiert (D-030).

Sonderfälle:

* Branch existiert lokal nicht: `pubkey=` ist Pflicht, sonst Abbruch.
* Threshold größer als die Zahl der wirksamen Keys: Abbruch mit Logmeldung,
  bevor der Autoupdater startet.
* Ein Lauf, der nicht mit einem echten Flash endet (ein `-n`-Trockenlauf
  oder ein fehlgeschlagener echter Lauf: Mirror nicht erreichbar,
  Firmware-Manifest ungenügend signiert, `sysupgrade --test` scheitert),
  hinterlässt **keine** Spur im UCI-Delta (D-033): Der Autoupdater läuft als
  Kindprozess, und `uci:revert()` setzt die Branch-Section danach exakt auf
  den Stand im Flash zurück. Ohne das würde ein überschriebener, zu
  niedriger Threshold bis zum nächsten Reboot auch für den regulären, per
  Cron laufenden Autoupdater gelten.
* Läuft während des Firmware-Wechsels ein `gluon-reconfigure`, verwirft
  `000-nodeplacer` den vorübergehenden Branch-Override, bevor
  `001-reset-uci` committet (D-041).
* Wechsel auf eine Firmware mit anderem Major-Compat (sehr alte Knoten):
  `sysupgrade --test` scheitert, der Autoupdater bricht ab. Solche Knoten
  brauchen einen Zwischenschritt (erst Update in der alten Domain).
* Setzt die aktive Domain-Datei eigene Keys oder einen eigenen Threshold
  (D-045), lehnt der Knoten die Methode `firmware` ab.

### 3.3 Verhalten je Firmware-Typ

| Firmware | `domain` | `firmware` |
|---|---|---|
| Single-Domain | abgelehnt (keine Domains) | ja |
| Multi-Domain, Ziel enthalten | ja (bevorzugt, kein Flash) | möglich, mit Hinweis im Log (D-037) |
| Multi-Domain, Ziel nicht enthalten | abgelehnt | ja |

## 4. Steuerkanal

### 4.1 Abruf

* Mirrors: `nodeplacer.mirrors`, auf Multi-Domain-Firmware in jeder
  Domain-Datei (D-044), auf Single-Domain-Firmware in der site.conf. Fehlt
  die Angabe, nimmt der Knoten die Mirrors seines Autoupdater-Branches
  (D-042).
* Dateiname: `<mirror>/nodeplacer.manifest`. Gedacht ist eine Datei für die
  ganze Community (D-010). Sie enthält nur die Ausnahmefälle und hat nie
  mehr als 100 Zeilen (D-021). Sie wird von Hand gepflegt und signiert
  (D-017); eine Datei pro Quell-Domain wäre für Menschen mehr Arbeit ohne
  Nutzen bei einer Handvoll Einträgen.
* Mirrors werden zufällig durchprobiert; der erste erfolgreiche Download mit
  gültigen Signaturen gewinnt. Ein Mirror ohne Datei (404) ist kein Fehler,
  sondern "nichts zu tun".
* Rhythmus: stündlich zu einer zufälligen Minute (wie der
  Autoupdater-Fallback), Cron-Datei `/usr/lib/micron.d/nodeplacer`, erzeugt
  vom Upgrade-Skript.

### 4.2 Signaturprüfung

* Verfahren wie im Autoupdater: alles vor `---` zeilenweise hashen, Zeilen
  danach sind Signaturen, n-of-m gegen die Keys.
* **Keys und Threshold für die Steuerdatei kommen aus dem aktiven
  Autoupdater-Branch** (D-031), also aus `autoupdater.<settings.branch>`:
  Wer eine Firmware für diesen Knoten freigeben darf, darf ihn auch
  verschieben. Läuft der Knoten auf `stable` mit drei geforderten
  Signaturen, braucht auch die Steuerdatei drei; läuft er auf `broken` mit
  einer, genügt eine.
* `nodeplacer.pubkeys` und `nodeplacer.good_signatures` in der site.conf
  sind optionale Overrides und in aller Regel nicht sinnvoll. Sie sind für
  den Fall gedacht, dass eine Community die Befugnis zum Umzug bewusst anders
  fassen will als die Firmware-Freigabe. Beide dürfen auch in einer
  Domain-Datei stehen (D-045); dann ersetzt die Liste der Domain die der
  Site, `good_signatures` der Domain ist ein oberes Limit (der kleinere Wert
  aus ihm und dem Threshold des laufenden Autoupdater-Branches), und der
  Knoten nimmt nur noch die Methode `domain` an.
* Fehlt der aktive Branch in der Autoupdater-Konfiguration und ist auch
  nichts überschrieben, bricht `nodeplacer-fetch` ab (fail closed).
* Umsetzung über **libecdsautil**, das wegen des Autoupdaters auf jedem
  Knoten liegt. Download, Hashen und Prüfung erledigt `nodeplacer-fetch`, ein
  kleiner C-Helfer, der aus der Codebasis des Autoupdaters abgeleitet ist
  (D-015). Er gibt nur verifizierte Nutzdaten an das Lua-Hauptprogramm
  weiter.
* Bei zu wenigen gültigen Signaturen: Abbruch mit Logmeldung, keine Aktion,
  der nächste Mirror wird **nicht** probiert (ein manipulierter Mirror darf
  nicht durch Wiederholung "gewinnen"; ein defekter Mirror wird ohnehin beim
  nächsten Lauf durch die Zufallsauswahl umgangen).

### 4.3 Inhalt der Steuerdatei

Siehe [MANIFEST-FORMAT.md](MANIFEST-FORMAT.md). Kurzfassung:

```
FORMAT=1
DATE=2026-09-04 12:00:00+02:00
EXPIRES=2026-10-04 12:00:00+02:00
80afcacfc55c domain target=21_dias
80afcacfc55d firmware branch=stable mirror=http://firmware.example.org/firmware/stable/10_wlf/sysupgrade mirror=http://[2001:db8::1]/firmware/stable/10_wlf/sysupgrade target=nef-10_wlf
---
<signatur>
<signatur>
```

## 5. Ablauf auf dem Knoten (ein Lauf)

Zweiteilung (D-015): Der C-Helfer holt und verifiziert, Lua entscheidet.

```
[Lua: /usr/sbin/nodeplacer]
lock holen (sonst exit)
disable-Schalter pruefen (uci nodeplacer.settings.disable) -> exit
setup-mode aktiv? -> exit
autoupdater oder sysupgrade laeuft (/proc-Scan)? -> exit (D-024)
nodeplacer-fetch aufrufen, stdout einsammeln

    [C: nodeplacer-fetch, aus autoupdater.c/uclient.c/manifest.c]
    UCI lesen: nodeplacer.settings.mirror, good_signatures, pubkey
      (Fallback: Mirrors, Keys und Threshold von autoupdater.<settings.branch>)
    mirrors mischen
    fuer mirror in mirrors:
        <mirror>/nodeplacer.manifest laden (404/fehler -> naechster mirror)
        zeilen bis --- hashen, signaturen danach sammeln
        n-of-m pruefen (zu wenig -> exit 3, kein weiterer mirror)
        kopf pruefen (FORMAT, DATE, EXPIRES)
        verifizierten nutzdatenteil auf stdout, exit 0
    exit 2 (keine steuerdatei gefunden)

kopf und zeilen parsen (manifest.lua)
eintrag fuer eigene node_id suchen (keiner -> exit 0, "nicht adressiert")
DATE nicht aelter als das zuletzt angewandte, sonst exit
nicht bereits 3 Versuche fuer dieses ziel im rollenden 7-Tage-Fenster
plausibilitaet: ziel != aktuell, methode passt zur firmware
versuch in /tmp/nodeplacer.state vermerken
aktion ausfuehren (gluon-switch-domain | autoupdater ...)
```

Warum der C-Helfer auch den Kopf prüft: `DATE`/`EXPIRES` liegen im
signierten Teil; die Prüfung ist im C-Code (`parse_rfc3339`) vorhanden. Lua
bekommt nur Steuerdateien, die formal gültig und nicht abgelaufen sind.

## 6. Sicherheit

* Schutz vor fremder Steuerung: ausschließlich signierte Steuerdateien,
  Mindestzahl der Signaturen aus der Firmware (nicht aus der Steuerdatei).
  Ein Angreifer mit Kontrolle über einen Mirror kann nur alte, echte
  Steuerdateien ausliefern.
* Replay: `EXPIRES` (Pflicht, empfohlen Wochen, nicht Monate) begrenzt, wie
  lange eine alte Steuerdatei wirkt. Zusätzlich merkt sich der Knoten das
  `DATE` der zuletzt angewandten Steuerdatei und wendet ältere nicht an.
* Ohne `pubkey=` kann die Methode `firmware` nur auf Images zeigen, die der
  Autoupdater mit den lokalen Keys akzeptiert.
* Keys und Threshold in der Steuerdatei (3.2) sind der Punkt, an dem sie
  Vertrauen ausweitet. Wer sie unterschreiben kann, kann einen Knoten auf
  nahezu beliebige Firmware zeigen lassen. Damit ist die Signatur unter
  `nodeplacer.manifest` der einzige Trust Anchor dieses Eingriffs (D-030).
  Begrenzt wird der Schaden nur dadurch, dass die Werte im RAM stehen und
  für genau einen Autoupdater-Lauf gelten, und dadurch, wie hoch der
  Threshold für die Steuerdatei in der Firmware steht.
* `disable`-Schalter für die Knotenbetreibenden (UCI und Config-Mode-Tab
  "Nodeplacer", D-039). Der Knoten liegt in der Verantwortung seiner
  Betreibenden; die Community darf ihn verschieben, aber die Betreibenden
  sollen es unterbinden können.

## 7. Robustheit

* **Ping-Pong** zwischen Domains: Nach einem Wechsel lädt der Knoten die
  Steuerdatei über die Mirrors seiner **neuen** Domain. Solange dort kein
  Eintrag für ihn steht, passiert nichts. Wird er dort zurückadressiert,
  greift der Zustandsspeicher: pro Ziel höchstens 3 Versuche in 7 Tagen,
  danach Stillstand mit Logmeldung (nodeinfo zeigt das an).
* **Fehlgeschlagener Firmware-Wechsel** (Mirror down, Image fehlt,
  `sysupgrade --test` scheitert): Der Autoupdater bricht ab, abort.d-Hooks
  starten Dienste neu, der Knoten bleibt in der alten Domain und versucht es
  beim nächsten Lauf erneut, bis das Versuchslimit greift.
* **Stromausfall während des Reboots** bei `domain`: gluon-core wendet
  `switch_domain` beim nächsten Boot an (committet). Kein eigener Zustand
  nötig.
* **Zeitfenster**: keins; den Zeitpunkt steuern die Admins über das
  Veröffentlichen der Steuerdatei. Ein optionales `WINDOW=`-Kopffeld ist als
  Erweiterung reserviert.
* **Nicht gleichzeitig mit dem Autoupdater**: Vor jeder Aktion wird `/proc`
  nach Prozessen `autoupdater` und `sysupgrade` durchsucht; läuft einer,
  bricht nodeplacer still ab (D-024). Zusätzlich stoppt gluon-autoupdater
  micrond in download.d.
* **hoodselector**: out of scope (D-011). Nur `CONFLICTS` im Makefile, damit
  der Build ein Zusammenbauen verhindert.

## 8. Konfiguration

Der ganze Block ist optional (D-042): Ein installiertes Paket ist aktiv, mit
Mirrors, Keys und Threshold des Autoupdater-Branches als Defaults. Auf
Multi-Domain-Firmware stehen die Mirrors in der Domain-Datei (D-044):

```lua
-- domains/<code>.conf
nodeplacer = {
  mirrors = {
    'http://firmware.example.org/firmware/nodeplacer',
    'http://[2001:db8::1]/firmware/nodeplacer',
  },
},
```

In der site.conf (für die ganze Site):

```lua
nodeplacer = {
  -- optionale Overrides, normalerweise weglassen: ohne sie gelten
  -- Keys und Threshold des aktiven Autoupdater-Branches (D-031)
  -- pubkeys = { '<hex>', '<hex>' },
  -- good_signatures = 2,
  -- optional, Default 0:
  -- disable = 0,
  -- optional, Default true: Config-Mode-Tab anzeigen (D-039)
  -- config_mode = true,
},
```

`pubkeys` und `good_signatures` dürfen auch in einer Domain-Datei stehen
(D-045, siehe 4.2).

`check_site.lua` prüft: `mirrors` als Array von `^http://` (`in_domain`,
D-044; `nodeplacer-fetch` hat kein TLS, die Signaturen schützen den Inhalt),
`good_signatures` als Zahl und, falls `pubkeys` gesetzt ist,
`<= #pubkeys`, `disable` als 0/1 oder Boolean und `config_mode` als Boolean
(beide `in_site`).

## 9. UCI und Zustand auf dem Knoten

`/etc/config/nodeplacer` (Flash, nur vom Upgrade-Skript und von den
Knotenbetreibenden geschrieben):

```
config nodeplacer 'settings'
    option disable '0'          # aus site.conf beim Upgrade gesetzt, falls nicht vorhanden
    list mirror 'http://...'    # aus Site/Domain, wird bei jedem Upgrade neu geschrieben
    option good_signatures '2'  # nur wenn Site/Domain es vorgibt, sonst nicht gesetzt
    list pubkey '<hex>'         # dito
```

`settings.disable` ist die einzige Option, die die Knotenbetreibenden
ändern und die über Upgrades hinweg erhalten bleibt (das Upgrade-Skript
setzt sie nur, wenn sie fehlt, analog zu `autoupdater.settings.enabled`).

Der Zustand eines Wechselversuchs liegt **ausschließlich im RAM** (D-012):

* UCI-Delta unter `/tmp/.uci` (uci set/save ohne commit) für die
  Autoupdater-Branch-Section, nur bei der Methode `firmware`.
* `/tmp/nodeplacer.state` (key=value): `target`, `attempts`,
  `first_attempt` (Uptime beim ersten Versuch), `last_date` (`DATE` der
  zuletzt angewandten Steuerdatei). Versuchslimit 3 in 7 Tagen als
  rollendes Fenster; ein Reboot setzt zurück.

## 10. Sichtbarkeit (respondd/nodeinfo)

Ein respondd-Provider (wie `gluon-autoupdater/src/respondd.c`) liefert in
`nodeinfo.software.nodeplacer`: `enabled`, `target`, `attempts`,
`last_manifest_date`. Damit sieht man auf der Karte, welche Knoten
hängengeblieben sind.

## 11. Paket-Layout

```
neanderfunk-nodeplacer/            # Paket, DEPENDS u. a. +gluon-web-admin (D-039)
  Makefile                         # BuildPackageGluon + cmake.mk, DEPENDS, CONFLICTS hoodselector
  README.md
  check_site.lua
  docs/                            # diese Doku
  files/etc/config/nodeplacer      # leere settings-Section
  i18n/                            # Übersetzungen des Config-Mode-Tabs
  luasrc/
    lib/gluon/upgrade/000-nodeplacer      # verwirft einen vorübergehenden Branch-Override (D-041)
    lib/gluon/upgrade/510-nodeplacer      # UCI aus Site/Domain, Cron-Datei mit Zufallsminute
    lib/gluon/config-mode/controller/admin/nodeplacer.lua  # Tab-Eintrag, site.conf-gesteuert (D-039)
    lib/gluon/config-mode/model/admin/nodeplacer.lua       # das Formular (disable-Schalter)
    usr/sbin/nodeplacer                   # Hauptprogramm (Lua): Lock, Fetch, Parse, Zustand, Aktion
    usr/lib/lua/nodeplacer/manifest.lua   # Parser + Datum (ohne Seiteneffekte, auf dem Host testbar)
    usr/lib/lua/nodeplacer/state.lua      # Versuchszähler in /tmp/nodeplacer.state
  src/
    CMakeLists.txt
    fetch.c                               # main: UCI, Mirrors, Download, Verify, Ausgabe
    manifest.c/.h                         # aus autoupdater, angepasst: FORMAT/DATE/EXPIRES, Body-Puffer
    uclient.c/.h, hexutil.c/.h, util.c/.h # aus autoupdater (util.c gekürzt)
    respondd.c                            # nodeinfo.software.nodeplacer
```

`510-nodeplacer` legt zur Laufzeit `/usr/lib/micron.d/nodeplacer` an.
Sortierung des Upgrade-Skripts: nach `500-autoupdater` (es liest dessen
UCI-Branch-Sections), daher `510`.

## 12. Serverseite (bewusst nicht Teil des Projekts, D-017)

* Eine Datei `nodeplacer.manifest` je Mirror, von Hand editiert, von Hand mit
  `gluon/contrib/sign.sh` signiert (gleiche Keys wie die Firmware).
* Keine Automatisierung im Paket. Der Ablauf für Menschen steht in
  MANIFEST-FORMAT.md.

## 13. Gluon-Versionen

* v2025.1.x: Branch `v2025.1.x` dieses Feeds, hier wird gepflegt.
  Mirror-Schemata bleiben bei `http://`, `nodeplacer-fetch` hat kein TLS.
* v2021.1.x: Port im Branch `v2021.1.x` seit 04.10.2026. Einzige Änderung:
  `bit` aus luabitop statt `bit32`. `gluon-switch-domain`,
  Autoupdater-Optionen, check_site-API und respondd sind kompatibel.
* Entwickelt wurde das Paket ursprünglich gegen v2023.2.x; dafür wird im
  Feed nicht mehr gebaut.

## 14. Offene Fragen

Keine offenen Design-Fragen; frühere Punkte sind in
[DECISIONS.md](DECISIONS.md) entschieden.

## 15. Grenzen: Registrierung und Fremd-Domains

Begriff: "Fremd-Domain" heißt hier eine Domain einer **anderen Community in
einer anderen Region**, nicht eine andere Domain derselben Community. Umzüge
zwischen den eigenen Domains (z. B. `10_wlf` nach `21_dias`) sind der
Normalfall von nodeplacer.

nodeplacer ist für Umzüge **innerhalb einer Community** gebaut (gleiche
Keys, gleicher Firmware-Server, gleiche site.conf-Familie). Neanderfunk hat
keine fastd-Key- oder Knotenregistrierung (D-019).

Für alles darüber hinaus gilt:

* **Registrierung in der Ziel-Domain.** Hat die Ziel-Domain eine
  Peer-Registrierung (fastd-Keys, WireGuard-Whitelist, Zertifikate), muss
  der Knoten dort **vor** dem Umzug eingetragen sein. nodeplacer prüft das
  nicht; der Knoten käme sonst ohne VPN an.
* **Fremde Firmware und alte Konfiguration.** Sysupgrade behält UCI. Nach dem
  Flash einer fremden Firmware bleiben Hostnamen-Präfix, Branch-Namen,
  Einstellungen von Zusatzpaketen und alles, was Upgrade-Skripte nicht
  überschreiben, aus der alten site.conf erhalten. Die Zielfirmware muss
  damit umgehen; in vielen Fällen wird die Ziel-Community eine
  Migrations-Firmware bauen müssen (D-020).
* **Abgestimmtes Verfahren.** Ein Umzug in eine fremde Domain ist nur mit
  einem zwischen beiden Communities vereinbarten Ablauf zulässig: Keys,
  Zielfirmware, Zeitpunkt, Ansprechpartner. Knoten ohne Absprache in eine
  fremde Domain zu schieben, soll nicht nur technisch scheitern, sondern ist
  ausgeschlossen. nodeplacer erzwingt das nicht (die Signaturen der eigenen
  Maintainer entscheiden).
