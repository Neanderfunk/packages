# How-to: einen Knoten umziehen

Kurzanleitung für Admins. Die vollständige Beschreibung des Formats steht in
[MANIFEST-FORMAT.md](MANIFEST-FORMAT.md), die Begründungen in
[DESIGN.md](DESIGN.md) und [DECISIONS.md](DECISIONS.md).

> **Stand:** Die Methode `domain` (Multi-Domain-Firmware) ist seit 20.11.2026
> in einer x86-64-VM und an einem echten Gerät hin und zurück getestet und
> wird seitdem im Feld benutzt; die Mirrors der Ziel-Domain werden übernommen,
> der Schleifenschutz greift ([TESTING.md](TESTING.md)). Die Methode
> `firmware` ist seit 18.09.2026 an echter Hardware getestet. Der
> Communitywechsel (Fall 3) ist ungetestet.

## In drei Sätzen

Du legst eine signierte Textdatei `nodeplacer.manifest` (die Steuerdatei)
auf eure Firmware-Mirrors. Darin steht je Zeile, welcher Knoten wohin soll.
Die Knoten holen sie stündlich ab, und wer gemeint ist, zieht um.

**Was du brauchst:** die `node_id` des Knotens, das Ziel (Domain-Code oder
Mirror-URL der Ziel-Domain) und die Keys, mit denen eure Knoten
`nodeplacer.manifest` akzeptieren.

> **Lege die Steuerdatei auf einen Mirror, der öffentlich erreichbar ist,
> mindestens über IPv4.** Dann erübrigt sich die ganze Bastelei mit ULA,
> Domain-Präfixen und wechselnden Adressen. Ein Name, der von überall
> auflöst, und ein Server, der von überall antwortet: Mehr braucht es nicht,
> und weniger führt zu Fehlern, die erst mitten im Umzug auffallen. Warum das
> mehr als Bequemlichkeit ist, steht unter
> [Communitywechsel](#communitywechsel-warum-eine-zwischenfirmware).

Die `node_id` ist die primäre MAC ohne Doppelpunkte. Am Knoten:

```sh
lua -e 'print(require"gluon.util".node_id())'
```

oder aus der Karte (`nodes.json`, Feld `nodeinfo.node_id`).

## Fall 1: Andere Domain im selben Image

Der Normalfall bei Multi-Domain-Firmware: Die Ziel-Domain ist im Image
enthalten, der Knoten wechselt per `gluon-switch-domain` und rebootet, ohne
Flash. Die Zeile nennt nur den Domain-Code:

```
FORMAT=1
DATE=2026-09-17 08:00:00+00:00
EXPIRES=2026-10-01 08:00:00+00:00
# Knoten zieht von 21_dias nach 02_met
80afcacfc55c domain target=02_met
---
<Signaturen>
```

`target=` ist hier der Domain-Code, wie er unter `/lib/gluon/domains/`
liegt. Steht der Knoten schon in dieser Domain, tut er nichts.

## Fall 2: Andere Domain, eigenes Image

Die Methode `firmware` installiert das Image der Ziel-Domain über den
regulären Autoupdater. Das braucht es bei Single-Domain-Firmware oder wenn
der Knoten ein anderes Image bekommen soll. Alles außer dem Mirror bleibt
gleich: Branch, Keys und Threshold sind dieselben, also stehen sie nicht in
der Zeile.

```
80afcacfc55c firmware mirror=http://firmware.example.org/firmware/stable/02_met/sysupgrade target=nef-02_met
```

**`target=` immer angeben.** Bei `firmware` ist es der `site_code`, den der
Knoten nach dem Umzug trägt. Ohne ihn kann der Knoten nicht unterscheiden, ob
er noch umziehen muss oder längst umgezogen ist und die Zeile nur noch
dasteht; er würde bei jedem Lauf erneut flashen (D-035).

## Signieren und ablegen

```sh
gluon/contrib/sign.sh <secret> mein.manifest   # je Maintainer einmal
# dann als nodeplacer.manifest auf die Mirrors legen
```

Signiert wird wie ein Autoupdater-Manifest. Einen Linter, der die Datei
**vor** dem Signieren prüft, gibt es außerhalb des Feeds (D-036).

## Fall 3: Andere Community

Hier weichen mehr Dinge ab als der Mirror. Gib nur an, was anders ist:

| Ziel-Domain weicht ab in | nötige Angabe |
|---|---|
| nur Mirror | keine, nur `mirror=` |
| Branch-Name (`stable` heißt dort anders) | `branch=` |
| Keys | `pubkey=` je Key |
| Zahl geforderter Signaturen | `good_signatures=` |

```
80afcacfc55f firmware mirror=http://fw.example.org/stable/sysupgrade branch=stable good_signatures=2 pubkey=<hex1> pubkey=<hex2> pubkey=<hex3>
```

**Bevor du das tust, lies den nächsten Abschnitt.** Ein Communitywechsel ist
kein größerer Domainwechsel, sondern eine andere Aufgabe, und er verlangt
laut D-020 ein zwischen beiden Communities abgestimmtes Verfahren. Knoten
ohne Absprache in eine fremde Domain zu schieben, ist ausdrücklich
ausgeschlossen.

## Communitywechsel: warum eine Zwischenfirmware

**Das Problem:** Sysupgrade behält die UCI-Konfiguration. Nach dem Flash der
fremden Firmware stehen im Flash weiterhin die Einstellungen der **alten**
Community:

* Autoupdater-Branch-Namen, Mirror-URLs und Keys,
* Hostnamen-Präfix und andere Werte aus der alten `site.conf`,
* Konfiguration von Paketen, die es in der Zielfirmware gar nicht gibt,
* Mesh-VPN-Einstellungen, die auf die alte Infrastruktur zeigen.

Die Zielfirmware schreibt beim Upgrade nur die Keys neu, für die sie selbst
ein Upgrade-Skript mitbringt. Alles andere bleibt stehen. Im schlimmsten Fall
landet der Knoten in der neuen Community, findet aber **keinen zu seinem
Branch-Namen passenden Abschnitt** mehr. Dann holt er keine Updates mehr ab
und ist aus der Ferne nicht mehr einzufangen.

**Die Lösung, die sich eingebürgert hat:** Die Zielcommunity baut eine
einmalige **Zwischenfirmware**. Deren einzige Aufgabe ist aufräumen:

1. Sie konvertiert oder löscht die UCI-Keys der alten Community.
2. Sie setzt ihre **eigenen** Autoupdater-URLs, Branch-Namen und Keys.
3. Beim nächsten regulären Autoupdater-Lauf holt sich der Knoten damit
   **selbständig** die reguläre Firmware der Zielcommunity.

nodeplacer zeigt also auf die **Zwischenfirmware**, nicht auf die reguläre.
Danach übernimmt der Autoupdater, und niemand muss den Knoten ein zweites Mal
anfassen.

Vorbilder für solche Migrationspakete gibt es: `ffac-change-autoupdater` und
`neanderfunk-migrate-updatebranch`.

> **Ungetestet.** Dieser Weg ist die Empfehlung aus D-020, nicht ein an
> Geräten erprobtes Verfahren. Wer ihn zuerst geht, sollte mit einem
> einzelnen Knoten anfangen, zu dem man selbst Zugang hat.

**Zwei Dinge, die dabei leicht übersehen werden:**

**Die Mirrors gehören auf eine öffentlich erreichbare Adresse, mindestens
über IPv4.** Das ist der eine Punkt, an dem ein Umzug unrettbar schiefgehen
kann.

Gemessen am 18.09.2026: Aus einer anderen Domain heraus ist die ULA-Adresse
der Ausgangs-Domain **nicht** erreichbar (`Operation not permitted`), die
öffentliche Adresse dagegen schon. ULA-Präfixe sind an die Domain gebunden,
und genau die wechselt ja gerade. Auch die öffentliche IPv6 des Knotens ist
nach dem Umzug eine andere.

Steht in der Steuerdatei nur ein ULA-Mirror, trägt er den Hinweg. Danach
erreicht der Knoten den Mirror nicht mehr, auf dem die nächste Anweisung für
ihn läge. Er kann sich **nicht selbst befreien**, und es hilft nur noch ein
Besuch vor Ort.

Ein Mirror unter einem öffentlich auflösenden Namen mit **IPv4**-Adresse
erspart die gesamte Überlegung: Er ist vor, während und nach dem Umzug
derselbe, unabhängig von Domain, Präfix und davon, ob der Knoten am Zielort
überhaupt schon IPv6 hat. IPv6 zusätzlich anzubieten, ist gut; sich
**allein** darauf zu verlassen, ist genau der Fallstrick.

> **Der Testlauf vom 18.09.2026 ist hier kein Vorbild.** Dort lag die
> Steuerdatei auf einem netzinternen Server, der nur über IPv6 erreichbar war,
> schlicht weil im Testbed kein Schreibzugriff auf einen Webserver mit
> öffentlicher IPv4 zur Verfügung stand. Deshalb musste beim Rückweg von Hand
> auf die öffentliche IPv6-Adresse umgestellt werden. Im Betrieb macht man
> das nicht nach, sondern legt die Datei gleich richtig ab.

**Ein toter Mirror kostet Zeit.** `nodeplacer-fetch` probiert die Mirrors der
Steuerdatei in zufälliger Reihenfolge. Ist einer nicht erreichbar, wartet er
über 2 Minuten auf den TCP-Timeout, bevor der nächste drankommt. Nicht
erreichbare Mirrors also aus der Liste nehmen.

**Der Rückweg braucht eine neue Steuerdatei am neuen Ort.** Das
Upgrade-Skript `510-nodeplacer` schreibt Mirrors, Keys und Threshold bei
**jedem** Upgrade neu, aus der `site.conf` und der aktiven Domain. Nach dem
Umzug gelten also die Werte der Ziel-Domain. Für den Rückweg braucht es eine
neue Zeile in einer neuer datierten Steuerdatei, und zwar auf den Mirrors der
Domain, in der der Knoten jetzt ist.

## Nach dem Umzug: was normal ist

Aus dem Testlauf vom 18.09.2026 (Mi 4A, `21_dias` → `48_rdvw` → zurück, beide
Richtungen über den regulären Cron, Methode `firmware`):

| Beobachtung | Einordnung |
|---|---|
| Knoten antwortet auf seiner alten Adresse nicht mehr | **normal.** Die öffentliche IPv6 hängt an der Domain und wechselt mit ihr. Über die `node_id` in der Karte nachsehen, nicht die alte Adresse anpingen. |
| SSH meldet `Host key verification failed` | **normal**, neue Adresse. Der Host-Key selbst überlebt den Wechsel: Fingerprint gegen den alten Eintrag prüfen, dann eintragen. |
| Zwischen Cron-Lauf und erreichbarem Knoten vergehen ~3 Minuten | normal (Download, Flash, Reboot). |
| Bis zu einer Stunde passiert nichts | **normal.** Der Cron läuft stündlich zu einer **zufälligen** Minute, und die wird bei **jedem** Upgrade neu gewürfelt. Im Testlauf: 45 → 55 → 43. |
| Hostname, SSH-Keys, Mesh-VPN unverändert | so gewollt, die Konfiguration bleibt erhalten. |

## Stolpersteine

**`DATE` nicht in die Zukunft legen.** Der Knoten verwirft eine Steuerdatei
mit Zukunftsdatum, solange seine Uptime unter 600 s liegt
(`clock seems to be incorrect`). Bei Uhrenversatz zwischen Buildhost und
Knoten passiert das schneller als gedacht. **Datiere die Datei ein paar
Stunden zurück**, dann kann es nicht auftreten.

Ein *Wartefenster* gibt es dagegen nicht: nodeplacer ruft den Autoupdater
mit `-f` auf und überspringt dessen Wahrscheinlichkeitsrechnung. Eine frisch
datierte Steuerdatei bleibt also nicht deswegen liegen.

**Ein neueres Datum gewinnt, ein älteres wird ignoriert.** Der Knoten merkt
sich das Datum der zuletzt angewandten Steuerdatei und nimmt nur Dateien mit
gleichem oder neuerem Datum an. Wer eine Korrektur nachschiebt, muss sie
**neuer** datieren als die fehlerhafte.

**Gegen Test-Builds im Branch `broken` braucht es `good_signatures=1`.** Der
Threshold ist bewusst die **eigene** Vertrauensstufe des Knotens (meist 3)
und nicht die des Ziel-Branches, auch dann, wenn lokal ein
`autoupdater.broken` mit `good_signatures=1` konfiguriert ist (D-032). Ein
einmal signiertes Test-Image wird sonst mit
`only carried 1 valid signatures, 3 are required` abgelehnt. Im
Produktivbetrieb zwischen zwei stable-Domains tritt das nicht auf.

**Ein HTTP 200 beweist nicht, dass die Datei da ist.** Manche Mirrors
beantworten jeden Pfad mit 200 und einer HTML-Seite. Prüfe den **Inhalt**:
Ein Autoupdater-Manifest beginnt mit `BRANCH=`, eine Steuerdatei mit
`FORMAT=`.

```sh
curl -s "$URL" | head -3        # nicht: -o /dev/null -w '%{http_code}'
```

**Der Branch-Name muss zum Mirror passen.** Ein Test-Build im Branch `broken`
liefert `broken.manifest`, kein `stable.manifest`. Fehlt `branch=`, nimmt der
Knoten seinen eigenen Branch und sucht dann die falsche Datei.

## Trocken testen

nodeplacer lädt und prüft dabei alles, flasht aber nicht:

```sh
nodeplacer -n
```

Erwartete Ausgabe am Ende (Methode `firmware`):
`Aborting successful upgrade because simulation was requested`, Exit 0. Ein
Trockenlauf verbucht **keinen** Versuch, du kannst ihn beliebig oft
wiederholen.
