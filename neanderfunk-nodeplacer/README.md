# neanderfunk-nodeplacer

Verschiebt einzelne Gluon-Knoten in eine andere Domain derselben Community,
gesteuert über ein signiertes Manifest auf den Servern der Community. Gedacht
für Knoten, die in der falschen Domain stehen und von ihren Betreibenden nicht
umgestellt werden.

![Die Community schreibt ein Manifest und signiert es, es liegt auf einem Webserver. Der Knoten holt es stündlich, prüft Signaturen, seine Node-ID und die Zahl der Versuche. Erst dann schaltet er die Domain um oder installiert die Firmware der Ziel-Domain.](docs/bilder/ablauf.svg)

Verweise wie D-041 meinen Einträge in [docs/DECISIONS.md](docs/DECISIONS.md).

Die Knoten holen einmal pro Stunde `<mirror>/nodeplacer.manifest`. Das
Manifest hat den Rahmen des Autoupdater-Manifests (Header, Body, `---`,
Signaturen) und wird mit denselben Tools und Keys signiert (`contrib/sign.sh`,
`ecdsasign`).

Ein Knoten, der seine Node-ID im geprüften Body findet, wechselt je nach
Methode in seiner Zeile:

* `domain`: Multi-Domain-Firmware, die Ziel-Domain ist im Image enthalten.
  Nutzt `gluon-switch-domain <ziel>` (Reboot).
* `firmware`: installiert das Image der Ziel-Domain über den regulären
  Autoupdater (`autoupdater -f --force-version -b <branch> <mirror...>`).
  Branch-Name, Signier-Keys (`pubkey=`) und Mindestzahl gültiger Signaturen
  (`good_signatures=`) der Ziel-Domain sind voneinander unabhängig. Fehlt
  `good_signatures`, gilt der Threshold, mit dem dieser Knoten gerade
  `nodeplacer.manifest` geprüft hat, und nicht der Wert, der lokal zufällig
  unter dem Namen des Ziel-Branches steht; der kann zu einem Branch gehören,
  auf dem der Knoten gerade gar nicht läuft. Die vorübergehenden Overrides
  (Branch, Mirrors, Keys) stehen im uci-Delta und sind nach dem Reboot weg; ebenso jede Änderung aus
  einem Versuch, der nicht mit einem echten Flash endet (ein Dry Run oder ein
  gescheiterter echter Versuch).

Wer das Manifest signieren kann, kann einen Knoten auf fast jede Firmware
schicken. Die Signatur unter `nodeplacer.manifest` ist deshalb der einzige
Trust Anchor dieses Mechanismus.

Für einen Versuch wird nichts in den Flash geschrieben; der State liegt in
`/tmp`. Höchstens 3 Versuche je 7 Tage und Ziel (gleitendes Fenster). Auch
ein gluon-reconfigure während eines Firmware-Wechsels speichert den
vorübergehenden Branch-Override des Autoupdaters nicht: `000-nodeplacer`
verwirft ihn, bevor `001-reset-uci` committet (D-041).

## site.conf

Der ganze Block ist optional: Ein installiertes Paket ist aktiv (D-042). Jeder
fehlende Wert richtet sich nach dem Autoupdater-Branch, auf dem der Knoten
läuft: dessen Mirrors (das Manifest liegt dann neben dem Firmware-Manifest,
`<autoupdater-mirror>/nodeplacer.manifest`), dessen Keys und dessen
Threshold.

Auf einer Multi-Domain-Firmware gehört `mirrors` in die
Domain-Konfigurationen (`domains/<code>.conf`, jede Domain mit ihrer
vollständigen Liste, etwa mit der eigenen ULA zuerst), nicht in die
site.conf; Gluons check_site lehnt es dort ab. Die übrigen Keys gelten für
die ganze Site. `510-nodeplacer` liest bei jedem `gluon-reconfigure` die
zusammengeführte Site und die aktive Domain, ein Domainwechsel bringt also
die Mirrors der neuen Domain mit.

```lua
nodeplacer = {
  -- optional; Vorgabe: die Mirrors des Autoupdater-Branches
  mirrors = {
    'http://firmware.example.org/nodeplacer',
    'http://[2001:db8::1]/nodeplacer',
  },
  -- Optionale Overrides, normalerweise weggelassen: Ohne sie wird das
  -- Manifest mit Keys und Threshold des Autoupdater-Branches geprüft,
  -- auf dem der Knoten läuft; wer eine Firmware freigeben darf, darf ihn
  -- also auch verschieben.
  -- pubkeys = { '<hex>', '<hex>' },
  -- good_signatures = 2,
  -- optional, Vorgabe 0; Knotenbetreibende können
  -- nodeplacer.settings.disable=1 setzen
  -- disable = 0,
},
```

`pubkeys` und `good_signatures` dürfen auch in einer Domain-Datei stehen
(D-045), für eine Domain, deren Knoten mit einem eigenen Key verschoben
werden sollen, etwa eine Default-Domain, in der Knoten nicht bleiben sollen.
Eine Liste aus der Domain ersetzt die Liste der Site als Ganzes. In der
Domain gesetzt, ist `good_signatures` ein oberes Limit (es gilt der kleinere
Wert aus ihm und dem Threshold des laufenden Autoupdater-Branches), und der
Knoten nimmt dann nur noch die Methode `domain` an, nie `firmware`. Mirrors
sind schlichtes `http://`: `nodeplacer-fetch` hat kein TLS, die Signaturen
schützen den Inhalt.

## Manifest

```
FORMAT=1
DATE=2026-09-04 12:00:00+02:00
EXPIRES=2026-10-02 12:00:00+02:00
# Kommentare sind erlaubt und werden mitsigniert
80afcacfc55c domain target=ffnef21dias
80afcacfc55d firmware branch=stable mirror=http://firmware.example.org/firmware/stable/21_dias/sysupgrade mirror=http://[2001:db8::1]/firmware/stable/21_dias/sysupgrade target=nef-21_dias
80afcacfc55e firmware mirror=http://fw.other-community.example/stable/sysupgrade good_signatures=2 pubkey=<hex> pubkey=<hex> pubkey=<hex>
---
<signature>
<signature>
```

`target` ist bei `domain` der Domain-Code (oder ein Alias), bei `firmware` der
`site_code` nach dem Umzug. Die vollständige Formatbeschreibung steht in
[docs/MANIFEST-FORMAT.md](docs/MANIFEST-FORMAT.md).

## Auf einem Knoten nachinstallieren

Bis Gluon 2025.1 ging `opkg install neanderfunk-nodeplacer_*.ipk`, aber das postinst
lässt `check_site.lua` gegen die `site.json` des Knotens laufen, und opkg
meldet dabei postinst-Status 1. Die Ursache ist offen: Laut `check_site.lua`
sind alle Felder optional, am fehlenden `nodeplacer`-Block allein liegt es
also nicht. Die Dateien werden trotzdem installiert. Mit apk (ab Gluon 2026.1,
`apk add --allow-untrusted <datei>.apk`) ist es noch nicht ausprobiert. Im Image-Build läuft die Prüfung zur Build-Zeit.

## Dateien

Das Paket trägt das Präfix der Community; Programm, Konfiguration und
Manifest heißen einfach `nodeplacer`.

| Pfad | Zweck |
|---|---|
| `/usr/sbin/nodeplacer` | Lua, Policy: Vorbedingungen, Parsen, Plausibilität, State, Aktion |
| `/usr/sbin/nodeplacer-fetch` | C, aus dem Autoupdater abgeleitet: Download, Prüfung von Signatur und Header, gibt den geprüften Body aus |
| `/usr/lib/lua/nodeplacer/manifest.lua` | Parser für Body und Datum |
| `/usr/lib/lua/nodeplacer/state.lua` | Versuchszähler in `/tmp/nodeplacer.state` |
| `/lib/gluon/upgrade/510-nodeplacer` | schreibt `/etc/config/nodeplacer` aus der site.conf, legt den Cron-Job an |
| `/usr/lib/micron.d/nodeplacer` | stündlicher Run zu einer zufälligen Minute, dazu 0 bis 29 s zufällige Verzögerung |
| `/usr/lib/respondd/neanderfunk-nodeplacer.so` | `nodeinfo.software.nodeplacer`: aktiv, Ziel, Versuche, Datum des letzten Manifests |

## Exit-Codes von nodeplacer-fetch

| Code | Bedeutung |
|---|---|
| 0 | geprüft, Body auf stdout |
| 1 | Konfigurationsfehler |
| 2 | auf keinem Mirror ein Manifest (der Normalfall) |
| 3 | Manifest gefunden, aber abgelehnt (Signaturen, FORMAT, DATE/EXPIRES, abgelaufen); kein weiterer Mirror wird versucht |

## Fehlersuche auf einem Knoten

```
nodeplacer-fetch            # gibt den geprüften Body oder einen Fehler aus
nodeplacer                  # ein Policy-Run, loggt ins Syslog
cat /tmp/nodeplacer.state   # Versuche
uci set nodeplacer.settings.disable=1 && uci commit nodeplacer   # Opt-out der Betreibenden
```

## Reichweite

Nur innerhalb derselben Community. Knoten in eine Domain einer anderen
Community zu verschieben, braucht ein zwischen beiden Communities
abgestimmtes Verfahren (Anmeldung in der Ziel-Domain, eine
Migrations-Firmware, die mit der übrig gebliebenen uci-Konfiguration
zurechtkommt, Timing). Siehe `docs/DESIGN.md`, Abschnitt 15.

## Stand

Bisher gegen die Site-Konfiguration von Neanderfunk entwickelt und getestet.
Rückmeldungen und PRs aus anderen Communities sind willkommen. Ein Backport
nach v2021.1.x ist zurückgestellt (D-038).

`domain` ist am 20.11.2026 mit einem Multi-Domain-Image getestet, hin und
zurück in einer x86-64-VM und auf einem echten Testgerät
([docs/TESTING.md](docs/TESTING.md)), und seitdem auch im Feld benutzt
([docs/matrix-domainwechsel.md](../docs/matrix-domainwechsel.md)). Bis
18.09.2026 außerhalb des Feeds entwickelt, seitdem hier gepflegt.

## Platzbedarf

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 12 KB im squashfs (xz).
- **RAM, dauerhaft:** nicht der Rede wert: Das respondd-Modul hat 4 bis 5 KB Code und kaum festen Speicher.
- **RAM, kurzzeitig:** stündlich `nodeplacer` (Lua, 0,4 MB eigener Speicher, 2,1 MB samt Lua) und `nodeplacer-fetch` (C, 0,1 MB).

## Lizenz

BSD-2-Clause. `src/uclient.c`, `src/hexutil.c`, `src/util.c` und
`src/manifest.c` sind aus dem Gluon-Autoupdater abgeleitet
(https://github.com/freifunk-gluon/packages, `admin/autoupdater`).
