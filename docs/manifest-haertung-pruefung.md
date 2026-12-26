# Prüfung: feindliche Manifest-Responses

Diese Prüfung gehört ab jetzt zu jedem Testlauf, der den Weg eines Manifests
zum Knoten berührt. Sie zeigt, dass `autoupdater` und `nodeplacer-fetch`
feindliche Antworten eines Mirrors schnell abweisen und gültige Manifeste
weiter annehmen. Das Skript dazu läuft am Knoten und sagt selbst OK oder
FEHLER:

```sh
ssh root@<knoten> sh -s < scripts/manifest-haertung-test.sh
```

Auf einem frischen Testbuild, der neuer ist als der Mirror, zusätzlich die
Gegenprobe gegen die echten Mirrors:

```sh
{ echo GEGENPROBE=1; cat scripts/manifest-haertung-test.sh; } | ssh root@<knoten> sh -s
```

Mit Gluon 2026.1 zusätzlich der tröpfelnde Mirror. Das dauert rund
12 Minuten und ist deshalb abschaltbar:

```sh
{ echo TROPF=1; cat scripts/manifest-haertung-test.sh; } | ssh root@<knoten> sh -s
```

Das Skript startet ein zweites `uhttpd` nur auf `[::1]`, legt die Testdaten
unter `/tmp` ab und räumt beides am Ende weg. Es flasht nichts und ändert
keine uci. Es läuft unverändert auf 2025.1 und auf der Sackgasse (2021.1).

## Warum

Die Mirrors sprechen meist reines HTTP. Signaturen schützen den Inhalt eines
Manifests, nicht den Weg dorthin. Wer auf dem Pfad sitzt oder einen Mirror
übernimmt, kann ohne gültige Signatur antworten, was er will. Vor der Härtung
hielt das einen Knoten minutenlang beschäftigt, im Speicher wie auf der CPU.

Die Härtung im Autoupdater kommt als Patch aus `gluon-patches-fixes`
(`gluon-packages-autoupdater-reject-hostile-manifest.patch`, für die
Sackgasse Paketpatch 102 in `gluon-patches-fixes-2021`). `nodeplacer-fetch`
hatte dieselben Prüfungen schon vorher, mit strengeren Grenzen.

## Wann prüfen

- Bei jedem Build, der `autoupdater`, `libuclient`, den Härtungs-Patch oder
  `nodeplacer-fetch` ändert.
- Bei jedem Update von Gluon oder OpenWrt, auch wenn die Patches dabei
  sauber angewendet werden.
- Vor jedem Release, für beide Linien. Mindestens auf einem Gerät mit wenig
  RAM (32 MB) und auf einem größeren.
- Wenn sich das Manifest selbst ändert: mehr Signaturen, neue Felder, mehr
  Modelle. Dann zusätzlich die echten Größen gegen die Grenzen abgleichen
  (Tabelle unten).

## Kriterien

Jeder Fall außer `tropf` muss nach wenigen Sekunden enden (das Skript setzt 60 s als
Grenze). Ohne Härtung lief eine überlange Zeile oder eine endlose Response
bis zum Timeout von 300 s.

| Fall | Testdaten | autoupdater | nodeplacer-fetch |
| --- | --- | --- | --- |
| `lang` | eine Zeile mit 3000 Zeichen | abgewiesen (`Response rejected by the receiver`) | `not a manifest` |
| `sigs` | 100 Signaturzeilen | abgewiesen | `not a manifest` |
| `endlos` | Response ohne Ende (CGI) | abgewiesen nach 1 MiB | `not a manifest` nach 256 KiB vor `---` |
| `html` | HTML-Seite ohne `---` | eigene Meldung `is not a manifest` | `not a manifest` |
| `muell` | 10 Zeilen kein Hex nach `---` | eine Sammelmeldung `10 unparsable line(s)` | ebenso |
| `tropf` (nur mit `TROPF=1`) | jede Sekunde eine kurze Zeile, ohne Ende, danach `muell` | nach 10 Minuten `Download took too long`, dann der nächste Mirror | dasselbe nach 2 Minuten |
| Gegenprobe | erst `endlos`, dann die echten Mirrors | weiter zum nächsten Mirror, Manifest gültig | |

Dazu, außerhalb des Skripts:

- `autoupdater -n` gegen die konfigurierten Mirrors geht auf jedem
  Testgerät durch, also kein `no usable mirror found` und keine Warnung zu
  Signaturen.
- Freier RAM nach dem Lauf etwa wie davor.

## Grenzen und echte Größen

| | autoupdater | nodeplacer-fetch | echt (Dezember 2026) |
| --- | --- | --- | --- |
| Zeilenlänge | 512 Zeichen | 2048 Zeichen | 267 Zeichen |
| ganze Response | 1 MiB | 320 KiB | 176 KB (stable-Manifest einer Domain), 56 KB (Multidomain) |
| Teil vor `---` | | 256 KiB | |
| Signaturen | 64 | 64 | 4 (stable), 1 (broken) |
| Dauer des Downloads (Gluon 2026.1) | 10 Minuten | 2 Minuten je Mirror | |

Die Dauer hatte bis zum 26.12.2026 keine Grenze: Der Timeout von 300 s gilt
nur für die Pause zwischen zwei Reads. Ein Mirror, der jede Sekunde eine kurze
Zeile schickt, hielt den Lauf und das Lock beliebig lange fest. Bei
`nodeplacer` endete damit jeder weitere Lauf an seinem Lock.

Kommt ein echtes Manifest in die Nähe einer Grenze, gehört die Grenze
überprüft, bevor das Manifest ausgeliefert wird.

## Positivprobe

Auf einem Knoten ohne Härtung muss das Skript FEHLER melden. Nur dann weiß
man, dass es eine fehlende Härtung überhaupt erkennt. Am 21.12.2026 auf
einem TL-WR841N v9 mit der Sackgasse 24112325sackgasse, also noch ohne den
Paketpatch 102:

- `lang` und `endlos` liefen bis zur Grenze von 60 s.
- `muell` loggte jede Zeile einzeln.
- `html` meldete `only carried 0 valid signatures` statt `is not a manifest`.
- `sigs` brauchte 184 s: Der alte Autoupdater prüfte alle 100 Signaturen
  gegen alle Schlüssel, und ein SIGTERM brach das nicht ab. Die Obergrenze
  für Signaturen schützt also auch vor Rechenlast, nicht nur vor
  Speicherbedarf.
- `nodeplacer-fetch` bestand alle Fälle.

Für `tropf` am 26.12.2026 auf einem ZyXEL EX400 mit 26122617bro (2026.1),
noch ohne die Frist: Beide Programme hingen bis zur verkürzten Grenze des
Skripts von 80 s am tröpfelnden Mirror, das Skript meldete FEHLER. Alle
anderen Fälle waren OK.

`nodeplacer-fetch` mit der Frist lief bisher nur am PC gegen einen
Testserver: Abbruch nach 120 s, danach nahm es das gültige Manifest vom
zweiten Mirror an. Der Lauf am Gerät steht für beide Programme aus.

## Ergebnis 20./21.12.2026

Testbuild 26122009bro (2025.1) auf neun Testgeräten per `flash`.

- `autoupdater -n` gegen den echten stable-Mirror: auf allen neun gültig.
- Skript auf ZyXEL NWA55AXE und TP-Link TL-WR1043ND v2 (32 MB, etwa 5 MB
  frei), jeweils mit Gegenprobe: alle elf Fälle OK. Der Autoupdater brauchte
  für jeden abgewiesenen Fall 1,0 bis 3,4 s, `nodeplacer-fetch` 0,1 bis
  0,7 s. Auf dem TL-WR1043ND v2 blieb der freie RAM gleich.

## Was die Prüfung nicht abdeckt

- Einen Mirror, der gültig signierte, aber unerwünschte Manifeste
  ausliefert. Dagegen hilft nur die Signaturschwelle.
- Den Download des Images selbst. Dessen Größe und sha256 stehen im
  signierten Manifest.
- TLS: Es hält einen Angreifer auf dem Pfad fern, ändert aber nichts am
  Parser.
