# neanderfunk-nodeplacer

**Branch v2021.1.x (Sackgasse, OpenWrt 19.07):** Port des Pakets aus
v2025.1.x. Einzige Änderung: `bit32` gibt es in OpenWrt 19.07 nicht, `bit`
aus luabitop hat dasselbe `bor()` (DEPENDS +luabitop). Alles andere
(Autoupdater `--force-version`, libuclient/libecdsautil/libubox/libuci/
libgluonutil, gluon-switch-domain, util.node_id/log/get_uptime/glob) gibt es
in Gluon 2021.1. Geprüft auf einem TL-WR841N v9 (24111111sta): nodeplacer-fetch
und das respondd-Modul gegen das Staging-Verzeichnis von 2021.1 gebaut; fetch
findet auf den stable-Mirrors kein Manifest (rc 2), ein vollständiger Run von
nodeplacer endet still, respondd meldet `software.nodeplacer.enabled`; alle
Dateien in luasrc bestehen luasrcdiet 1.0.0.

Verschiebt einzelne Gluon-Knoten in eine andere Domain derselben Community,
gesteuert über ein signiertes Manifest auf den Servern der Community.

Die Knoten holen einmal pro Stunde `<mirror>/nodeplacer.manifest`. Das
Manifest hat den Rahmen des Autoupdater-Manifests (Header, Body, `---`,
Signaturen) und wird mit denselben Tools und Keys signiert (`contrib/sign.sh`,
`ecdsasign`).

Das Paket trägt das Präfix der Community; Programm, Konfiguration und
Manifest heißen einfach `nodeplacer`.
Ein Knoten, der seine eigene Node-ID im geprüften Body findet, wechselt:

* `domain`: Multi-Domain-Firmware, die Ziel-Domain ist im Image enthalten.
  Nutzt `gluon-switch-domain <ziel>` (Reboot). In der Sackgasse gibt es nur
  Single-Domain-Images, hier kommt also nur `firmware` vor.
* `firmware`: installiert das Image der Ziel-Domain über den regulären
  Autoupdater (`autoupdater -f --force-version -b <branch> <mirror...>`).
  Branch-Name, Signier-Keys (`pubkey=`) und Signatur-Threshold
  (`good_signatures=`) der Ziel-Domain sind voneinander unabhängig. Fehlt der
  Threshold, gilt die aktuelle Vertrauensstufe dieses Knotens, also dieselbe,
  mit der er gerade `nodeplacer.manifest` geprüft hat, und nicht der Wert,
  der lokal zufällig unter dem Namen des Ziel-Branches steht; der kann zu
  einem Branch gehören, auf dem der Knoten gerade gar nicht läuft. Overrides
  stehen im uci-Delta und sind nach dem Reboot weg; ebenso jede Änderung aus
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

```lua
nodeplacer = {
  -- optional; Vorgabe: die Mirrors des Autoupdater-Branches
  mirrors = {
    'http://firmware.example.org/nodeplacer',
    'http://[2001:db8::1]/nodeplacer',
  },
  -- Optionale Overrides, normalerweise weggelassen: Ohne sie wird die
  -- Steuerdatei mit Keys und Threshold des Autoupdater-Branches geprüft,
  -- auf dem der Knoten läuft; wer eine Firmware freigeben darf, darf ihn
  -- also auch verschieben.
  -- pubkeys = { '<hex>', '<hex>' },
  -- good_signatures = 2,
  -- optional, Vorgabe 0; Knotenbetreibende können
  -- nodeplacer.settings.disable=1 setzen
  -- disable = 0,
},
```

Mirrors sind schlichtes `http://`: `nodeplacer-fetch` hat kein TLS, die
Signaturen schützen den Inhalt.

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

Die vollständige Formatbeschreibung steht in `docs/MANIFEST-FORMAT.md` neben dieser Datei.

## Auf einem Knoten mit opkg installieren

`opkg install neanderfunk-nodeplacer_*.ipk` funktioniert, aber das postinst
lässt `check_site.lua` gegen die `site.json` des Knotens laufen; hat die
keinen `nodeplacer`-Block, meldet opkg postinst-Status 1. Die Dateien werden
trotzdem installiert. Im Image-Build läuft die Prüfung zur Build-Zeit.

## Dateien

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

## Lizenz

BSD-2-Clause. `src/uclient.c`, `src/hexutil.c`, `src/util.c` und
`src/manifest.c` sind aus dem Gluon-Autoupdater abgeleitet
(https://github.com/freifunk-gluon/packages, `admin/autoupdater`).
