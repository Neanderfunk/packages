# Format der Steuerdatei (FORMAT=1)

Die Steuerdatei `nodeplacer.manifest` folgt dem Aufbau des
Autoupdater-Manifests: Kopfzeilen als `KEY=VALUE`, dann Nutzdatenzeilen, dann
eine Zeile `---`, dann Signaturen. Alles vor `---` wird zeilenweise (jede
Zeile plus `\n`) in SHA256 gehasht; das ist exakt der Bereich, den
`gluon/contrib/sign.sh` signiert.

## Beispiel

```
FORMAT=1
DATE=2026-09-04 12:00:00+02:00
EXPIRES=2026-10-04 12:00:00+02:00
COMMENT=Umzug nach 21_dias, Ticket 123
80afcacfc55c domain target=21_dias
80afcacfc55d firmware branch=stable mirror=http://firmware.example.org/firmware/stable/21_dias/sysupgrade mirror=http://[2001:db8::1]/firmware/stable/21_dias/sysupgrade target=nef-21_dias
80afcacfc55e firmware mirror=http://firmware.example.org/firmware/stable/21_dias/sysupgrade target=nef-21_dias
---
2f0c...signatur1...
9a44...signatur2...
```

## Kopfzeilen

| Key | Pflicht | Bedeutung |
|---|---|---|
| `FORMAT` | ja | Formatversion, aktuell `1`. Unbekannte Versionen: Abbruch. |
| `DATE` | ja | Erstellungszeit, RFC-3339-artig wie im Autoupdater (`YYYY-MM-DD HH:MM:SS+HH:MM`). Der Knoten wendet keine Steuerdatei an, deren `DATE` älter ist als das der zuletzt angewandten. |
| `EXPIRES` | ja | Ablaufzeit, gleiches Format. Danach wird die Datei ignoriert. Begrenzt Replay. |
| `COMMENT` | nein | Freitext für Menschen; wird vom Knoten ignoriert, aber mitsigniert. |
| `WINDOW` | nein, reserviert | Zeitfenster `HH-HH` (Ortszeit des Knotens), in dem Aktionen ausgeführt werden. In FORMAT=1 nicht ausgewertet. |

Unbekannte Kopfzeilen (`^[A-Z_]+=`) werden ignoriert, damit spätere
Formatversionen abwärtskompatibel Felder ergänzen können, solange `FORMAT`
gleich bleibt.

## Nutzdatenzeilen

```
<node_id> <methode> <key>=<wert> [<key>=<wert> ...]
```

Durch Whitespace getrennte Token. Die ersten beiden sind positional: Node-ID
(12 Hex-Zeichen, primäre MAC ohne Doppelpunkte, wie `gluon.util.node_id()`)
und Methode. Alle weiteren Token sind `key=wert`, in beliebiger Reihenfolge.
Ein Key darf wiederholt werden und bildet dann eine Liste in Reihenfolge des
Auftretens (`mirror=... mirror=...`). Werte enthalten kein Whitespace (URLs
mit Leerzeichen sind ohnehin nicht zulässig, Prozent-Kodierung ist erlaubt).
Ein unbekannter Key, ein Token ohne `=` oder ein fehlender Pflicht-Key macht
die **ganze Zeile ungültig**; der Knoten loggt das und tut nichts. Diese
Strenge ist Absicht: Bei Handpflege soll ein Tippfehler zu "nichts passiert"
führen, nicht zu "etwas anderes passiert".

### Methode `domain`

```
<node_id> domain target=<domain_code>
```

| Key | Pflicht | Bedeutung |
|---|---|---|
| `target` | ja | Domain-Code; muss als `/lib/gluon/domains/<code>.json` in der Firmware existieren. |

Nur bei Multi-Domain-Firmware ausführbar. Steht der Knoten schon in der
Ziel-Domain, tut er nichts.

### Methode `firmware`

```
<node_id> firmware mirror=<url> [mirror=<url> ...] [branch=<name>]
                   [pubkey=<hex> ...] [good_signatures=<n>] [target=<site_code>]
```

| Key | Pflicht | Wiederholbar | Bedeutung |
|---|---|---|---|
| `mirror` | ja | ja | Autoupdater-Mirror der Ziel-Domain (Basis-URL, unter der `<branch>.manifest` und die Images liegen). Reihenfolge = Reihenfolge, in der der Autoupdater sie probiert (er mischt Mirrors von der Kommandozeile nicht). |
| `branch` | nein | nein | Autoupdater-Branch auf dem Zielserver. Fehlt er, gilt der aktuelle `autoupdater.settings.branch` des Knotens. |
| `pubkey` | nein | ja | Keys, mit denen das Firmware-Manifest der Ziel-Domain geprüft wird. Fehlt der Key, gelten die Keys des Knotens. |
| `good_signatures` | nein | nein | Wie viele gültige Signaturen das Firmware-Manifest der Ziel-Domain tragen muss. Fehlt der Key, gilt die aktuelle Vertrauensstufe des Knotens (D-032), also derselbe Wert, mit dem `nodeplacer.manifest` selbst schon geprüft wurde. Ein Wert, der lokal zufällig unter dem Namen des Ziel-Branches konfiguriert ist, zählt **nicht**. |
| `target` | **nein, aber dringend empfohlen** | nein | Der `site_code`, den der Knoten nach dem Umzug tragen sollte (z. B. `nef-02_met`). Ist er angegeben, prüft der Knoten ihn **vor** jeder Aktion gegen seinen eigenen aktuellen `site_code`; stimmen sie überein, ist nichts zu tun, derselbe Kurzschluss wie bei der Methode `domain` (siehe D-035). |

### Branch, Keys und Threshold sind unabhängig

Die drei Angaben beschreiben drei Eigenschaften der Ziel-Domain, die einzeln
gleich oder anders sein können. Der Normalfall innerhalb einer Community ist,
dass alle drei gleich bleiben; dann steht nur `mirror` in der Zeile.

| Ziel-Domain weicht ab in | nötige Angabe |
|---|---|
| nichts (gleiche Community) | keine, nur `mirror` |
| Branch-Name | `branch=` |
| Keys | `pubkey=` (so oft wie nötig) |
| Mindestzahl Signaturen | `good_signatures=` |

Beispiel für eine fremde Community, die ihre Firmware mit zwei von drei
eigenen Keys freigibt, während der Knoten selbst drei fordert:

```
80afcacfc55f firmware mirror=http://fw.example.org/stable/sysupgrade good_signatures=2 pubkey=<hex1> pubkey=<hex2> pubkey=<hex3>
```

`target=` fehlt hier bewusst: Bei einer fremden Community ist der genaue
`site_code` der Ziel-Domain oft nicht bekannt (D-020, D-035). Ist er bekannt,
gehört er auch hierher, aus demselben Grund wie im Normalfall unten.

Was der Knoten damit macht:

* Er schreibt die Werte **nur ins UCI-Delta** (`/tmp/.uci`) der
  Autoupdater-Branch-Section, ruft den Autoupdater auf und vergisst alles
  beim Reboot. Die Konfiguration im Flash bleibt unangetastet.
* Angegeben wird nur, was abweicht. Was fehlt, bleibt auf dem Wert des
  Knotens; das gilt auch, wenn der Branch lokal schon existiert.
* Existiert der Branch lokal nicht, sind `pubkey`-Angaben Pflicht. Fehlt
  dann `good_signatures`, gilt auch hier die eigene Vertrauensstufe des
  Knotens (D-032).
* Nennt die Zeile selbst mehr `good_signatures` als `pubkey=`, ist sie
  ungültig. Ist der wirksame Threshold erst zur Laufzeit größer als die Zahl
  der wirksamen Keys (etwa die eigene Vertrauensstufe 3 bei zwei
  übergebenen Keys), bricht nodeplacer ab und startet den Autoupdater nicht.

**Trust Anchor:** Wer Keys und Threshold setzen darf, kann einen Knoten auf
nahezu beliebige Firmware zeigen lassen. Der einzige Trust Anchor ist damit
die Signatur unter `nodeplacer.manifest` selbst (D-030).

### Warum `target` bei `firmware` dringend empfohlen ist (D-035)

`--force-version` (siehe DESIGN.md 3.2) übergeht den Versionsvergleich
absichtlich, weil Ziel- und Ausgangsfirmware bei einem Umzug meist die
gleiche Releasenummer tragen. Dadurch kann der Knoten allein aus Branch und
Mirror-URL **nicht** unterscheiden, ob er noch wechseln muss oder den Wechsel
schon vollzogen hat und die Zeile in der Steuerdatei nur noch nicht entfernt
wurde. Ohne `target` wiederholt er den Vorgang deshalb, begrenzt nur durch
den Versuchszähler (D-012, drei Versuche pro sieben Tage, rollend): kein
unendlicher Loop, aber auch kein sauberes "nichts zu tun".

`target` macht dieses "schon da" explizit und beendet den Lauf, bevor
irgendetwas an UCI oder dem Autoupdater angefasst wird. Es bleibt
**optional**, weil bei einem Umzug in eine fremde Community (D-020) der
genaue `site_code` der Ziel-Domain nicht immer bekannt ist; in dem Fall
greift weiterhin nur der Versuchszähler als Bremse.

### Warum `key=wert` statt Positionsfeldern oder Kommalisten (D-018)

* Eine Mirror-Liste in einer Zeile braucht ein Listenformat. Optionen:
  positional (`... stable URL URL URL`), kommagetrennt
  (`mirrors=URL,URL,URL`) oder wiederholter Key (`mirror=URL mirror=URL`).
* Der wiederholte Key gewinnt: Er bleibt lesbar (ein Mirror pro Token),
  braucht kein Trennzeichen, das in URLs vorkommen könnte (Komma ist in URLs
  erlaubt), die Reihenfolge der Keys ist egal, er ist später erweiterbar
  (neue Keys), und Tippfehler sind erkennbar (unbekannter Key -> Zeile
  ungültig).
* Positionsfelder scheitern, sobald ein optionales Feld (branch) vor der
  Liste steht und wer die Datei schreibt, es weglässt.

### Zeilenlänge

Vier Mirrors zu je etwa 95 Zeichen plus Node-ID und Keys ergeben etwa 450
Zeichen. Das Zeilenlimit des Autoupdater-Parsers (512) ist in
`nodeplacer-fetch` auf 2048 angehoben. Eine Zeile pro Knoten bleibt Pflicht;
die Zeile mit derselben Node-ID zu wiederholen, ist kein
Fortsetzungsmechanismus (die erste Zeile gewinnt).

## Zeilen, die der Knoten ignoriert

* Leerzeilen und Zeilen, die mit `#` beginnen (Kommentare; werden trotzdem
  mitgehasht, sind also signiert).
* Nutzdatenzeilen für andere Node-IDs.
* Nach dem ersten Treffer für die eigene Node-ID wird nicht weitergesucht;
  doppelte Einträge sind ein Fehler in der Datei, der erste gewinnt.

## Signaturen

* Nach `---` je Zeile eine Hex-Signatur, erzeugt mit `ecdsasign` über den
  Teil vor `---` (genau wie `contrib/sign.sh` es tut).
* Keys und Threshold kommen aus dem **aktiven Autoupdater-Branch** des
  Knotens, also aus `autoupdater.<settings.branch>.pubkey` und
  `.good_signatures` (D-031). Wer eine Firmware für den Knoten freigeben
  darf, darf ihn auch verschieben. Auf einem Knoten im Branch `stable` mit
  drei geforderten Signaturen braucht die Steuerdatei also drei.
* `nodeplacer.pubkeys` und `nodeplacer.good_signatures` in der site.conf
  überschreiben das, sind aber selten sinnvoll.
* Beide dürfen auch in einer Domain-Datei stehen (D-045), für eine Domain,
  deren Knoten mit einem eigenen Key verschoben werden sollen. Eine Liste
  aus der Domain ersetzt die der Site. `good_signatures` aus der Domain ist
  ein oberes Limit (es gilt der kleinere Wert aus ihm und dem Threshold des
  laufenden Autoupdater-Branches), und der Knoten nimmt dann nur noch die
  Methode `domain` an.

## Dateiname auf dem Server

```
<mirror>/nodeplacer.manifest
```

404 heißt "nichts zu tun" und ist der Normalfall; ebenso eine Antwort ohne
Zeile `---`, etwa die HTML-Seite eines Servers, der jeden Pfad mit 200
beantwortet (D-043).

Gedacht ist eine Datei für die ganze Community (D-010), die alle Knoten
lesen. Auf Multi-Domain-Firmware steht die Mirror-Liste seit D-044 in jeder
Domain-Datei; bei Neanderfunk zeigen die Listen aller Domains auf dieselbe
Datei, einmal über einen öffentlichen Namen und einmal über die ULA der
jeweiligen Domain.

Ohne `mirrors` (D-042) sucht der Knoten auf den Mirrors seines
Autoupdater-Branches, also neben dem Firmware-Manifest:
`<autoupdater-mirror>/nodeplacer.manifest`. Dann gibt es eine Datei je
Branch-Verzeichnis.

## Pflege von Hand (D-017)

1. Datei editieren: Kopfzeilen anpassen (`DATE` auf jetzt, `EXPIRES` auf
   z. B. vier Wochen später), Knotenzeilen ergänzen oder entfernen, alte
   Signaturen unter `---` löschen.
2. Prüfen, **bevor** signiert wird. Dafür gibt es den Linter
   `lint-nodeplacer-manifest.py` (D-036; Exit-Code 0 = in Ordnung, 1 =
   Fehler gefunden, nicht signieren); er liegt nicht im Feed.
3. Signieren, so oft wie nötig, mit dem Firmware-Werkzeug:
   `gluon/contrib/sign.sh <secret> nodeplacer.manifest`
   (jeder Maintainer einmal; hängt je eine Signaturzeile an).
4. Auf alle Mirrors legen.
5. Einträge entfernen, sobald der Knoten in der Ziel-Domain angekommen ist;
   spätestens `EXPIRES` räumt auf.

Jede Änderung am Teil vor `---` macht alle bestehenden Signaturen ungültig;
das ist gewollt.

## Größe

Die Datei enthält nur Ausnahmefälle und wird nach dem Umzug von Hand
bereinigt. Annahme (D-021): nie mehr als 100 Zeilen, in der Regel unter 10.
Eine Zeile ist 30 bis 500 Bytes, die Datei also höchstens etwa 50 KB. Sie
wird komplett im RAM gehalten. `nodeplacer-fetch` begrenzt den Teil vor
`---` hart auf 256 KB und Zeilen auf 2048 Zeichen. Der ganze Download darf je
Mirror höchstens 2 Minuten dauern, danach kommt der nächste Mirror dran.

## Warum nicht JSON?

* `sign.sh` und `ecdsasign` arbeiten zeilenbasiert; JSON müsste kanonisiert
  werden, sonst bricht die Signatur bei Neuformatierung.
* Maintainer kennen das Autoupdater-Manifest; das neue Format sieht vertraut
  aus und lässt sich mit `cat`, `grep` und `sign.sh` bearbeiten.
* Der Parser in Lua ist trivial (`line:match`), kein jsonc-Umweg.
