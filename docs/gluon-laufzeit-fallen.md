Gluon zur Laufzeit: Fallen für Shell-Pakete
==========================================

Fallen, auf die wir beim Schreiben von Shell- und Lua-Paketen für Gluon 2025.1
(OpenWrt 24.10) gestoßen sind. Begonnen beim Build von neanderfunk-domainhelper
0.11 am 22.11.2026, geprüft auf einem M60 (mediatek, DSA), einem NWA50AX Pro
(ein LAN-Port) und einem TL-WR1043ND v2 (ath79, swconfig, Switch AR8327).
Spätere Abschnitte nennen ihr eigenes Gerät und Datum.

Werkzeuge, die im Image fehlen
------------------------------

Die busybox unserer Images ist knapp konfiguriert. Nicht da waren (M60,
22.11.2026):

| fehlt | Ersatz |
|---|---|
| `od` | `hexdump -v -e '16/1 "%02x " "\n"' <datei>` |
| `xxd` | `hexdump` wie oben |
| `bridge` (iproute2) | `brctl` (busybox): `brctl showmacs <bridge>` zeigt die Weiterleitungstabelle mit Port-Nummer |
| `pkill` | `ps w` nach Muster filtern und `kill` je PID; `pgrep` ist da |
| `nft` | `ebtables-tiny` (siehe unten) |

Vor dem Einsatz eines Werkzeugs auf dem Zielgerät mit `command -v`
nachsehen. Ein Skript, das ein fehlendes Werkzeug in einer Pipe benutzt,
läuft ohne Fehlermeldung weiter: Die Pipe liefert dann einfach nichts.

busybox `awk`
-------------

Keine GNU-Erweiterungen: `strtonum`, `xor`, `and` aus gawk fehlen bzw. sind
nicht verlässlich (`Call to undefined function`). Bitoperationen und
Hex-Umrechnung in der Shell: `$((0x$b ^ 2))`, `printf '%x'`.

busybox `sort`
--------------

busybox `sort` kennt in unseren Images (ohne `FEATURE_SORT_BIG`) nur
`-n -r -u -s -z`. Alles andere wird **ohne
Fehlermeldung ignoriert**:

- `-t` und `-k`: Die Ausgabe ist nicht nach dem gewünschten Feld sortiert.
  Den Sortierschlüssel deshalb vorn in die Zeile schreiben.
- `-o <datei>`: Die Ausgabe geht auf stdout, die Datei bleibt, wie sie war.
  Stattdessen

  ```sh
  sort -u "$f" > "$f.s" && mv "$f.s" "$f"
  ```

busybox `ash`: kein neuer Prozess heißt Abbruch
-----------------------------------------------

Lässt sich kein Prozess starten (Speichermangel), liefert das Kommando keinen
Rückgabewert. ash bricht das ganze Skript mit `can't fork` ab (Exit 2), auch
bei `&` und `$( )`. Ein `if ! sleep 3` fängt das nicht.

- Nur ein `trap … EXIT` läuft dann noch. Er muss mit Builtins auskommen:
  `echo`, `printf`, `read`, `kill`, `[`. `sleep`, `date`, `uci`, `sync`,
  `reboot` und `flock` sind eigene Prozesse.
- Ein Signal ohne eigenen Trap beendet die Shell, **ohne** dass der EXIT-Trap
  läuft.
- `[ … ] || cmd &` schickt die ganze Zeile in den Hintergrund und startet
  immer einen Prozess, auch wenn die Bedingung zutrifft. Stattdessen `if`.

Fertige Bausteine dafür: `nf_reboot_log` und `nf_reboot_hard` in
[neanderfunk-common](../neanderfunk-common/README.md).

Sperren vererben sich
---------------------

Ein Skript, das seine Sperre über einen Deskriptor hält (`exec 200<"$0"`,
`flock -n 200`), gibt ihn an jedes Kind weiter. Bleibt ein Kind hängen, bleibt
die Sperre bis zu dessen Ende. Steckt es im Kernel fest (Zustand D, etwa `iw`
an einem verklemmten Radio), hilft auch `kill -9` nicht, und das Skript läuft
bis zum Reboot nie wieder. Kinder, die hängen können, deshalb mit `200>&-`
starten und auf sie nur mit Zeitgrenze warten. Ein `wait` ohne PID wartet auch
auf das hängende.

Prozessname von Skripten
------------------------

`/proc/<pid>/comm` enthält bei Shell-Skripten unter OpenWrt 24.10 den Namen
des Skripts (`sysupgrade`), unter 19.07 nur `sh` (TL-WR841N v9, 22.12.2026).
Wer beide Linien bedient, sucht Skripte in `/proc/<pid>/cmdline`. Dort steht
der Pfad als eigenes Argument (`/sbin/sysupgrade`). Nicht nach dem bloßen Wort
suchen: Mirror-Adressen enden ebenfalls auf `/sysupgrade`.

Wird gerade geflasht?
---------------------

Der Autoupdater ersetzt sich per `exec` durch sysupgrade, mit derselben PID.
Danach ruft niemand mehr `abort.d` auf. Geschrieben wird erst, wenn PID 1
nicht mehr `procd` heißt (`/proc/1/comm`), sondern `upgraded`. Endet
sysupgrade und PID 1 ist weiter `procd`, wurde nicht geflasht.

Keine Uhr nach dem Boot
-----------------------

Die meisten Geräte haben keine RTC und starten mit falscher Uhrzeit, bis ntp
sie stellt. Die Zeit kann also mitten in einem Skript springen. Dauern mit
`/proc/uptime` messen; was von Uhrzeit oder Wochentag abhängt, erst nach dem
ersten ntp-Abgleich tun (Hotplug `ntp`), und zwar vor einer Wartezeit prüfen,
nicht erst danach.

Port eines Nachbarn an einer Bridge
-----------------------------------

Bei DSA ist jeder LAN-Port ein eigenes Gerät (`lan1`, `lan2`, …) in einer
Bridge (`br-mesh_other`). Hinter welchem Port eine MAC steht:

```sh
brctl showmacs br-mesh_other
# port no	mac addr		is local?	ageing timer
#   3	a6:91:a4:5e:84:c4	no		   0.02
```

Die Port-Nummer passt zu `/sys/class/net/<bridge>/brif/<port>/port_no`
(dort hexadezimal, `0x3`). Ohne `brctl` steht dieselbe Tabelle binär in
`/sys/class/net/<bridge>/brforward`, je Eintrag 16 Byte: MAC (6), port_no
(1), is_local (1), Alterung (4), port_hi (1), Füllbyte (1), unbenutzt (2).

Port eines Nachbarn an einem swconfig-Switch
--------------------------------------------

Ohne DSA (swconfig) sind alle LAN-Ports ein einziges Gerät, etwa `eth1.1`.
Der Switch leitet zwischen den Ports in Hardware weiter. ebtables sieht
diesen Verkehr nicht, eine Port-Isolation gibt es zur Laufzeit nicht.
Manche Switches (ar8xxx, etwa AR8327) nennen aber den Port einer MAC:

```sh
swconfig dev switch0 get arl_table
# Port 2: MAC a6:f7:ba:13:fd:0c
```

Andere swconfig-Switches kennen `arl_table` nicht.

batman auf einem Kabel abschalten, ohne das Gerät abzubauen
-----------------------------------------------------------

Gluon legt für ein Kabel-Mesh ein Interface mit `proto gluon_wired` an
(etwa `mesh_other`) und dazu ein dynamisches Interface `<name>_mesh` mit
`proto gluon_mesh`, das das Gerät an batman hängt.

- `ifdown mesh_other_mesh` nimmt nur batman vom Gerät. Das Gerät bleibt
  oben und behält seine link-local-Adresse.
- **Danach gibt es `mesh_other_mesh` nicht mehr.** `ifup mesh_other_mesh`
  scheitert mit `Interface mesh_other_mesh not found`. Wieder an batman
  kommt das Gerät nur über das übergeordnete Interface:
  `ifup mesh_other`. Das legt `mesh_other_mesh` neu an.
- gluon-respondd hört nur auf Geräten von `gluon_mesh`-Interfaces, die
  oben sind. Nach dem `ifdown` antwortet der eigene respondd auf diesem
  Kabel also nicht mehr. Selbst fragen geht weiter:
  `gluon-neighbour-info -i eth1.1 -d ff02::2:1001 -p 1001 -r nodeinfo`
  bekommt die Antworten der Nachbarn.

Wer einen Totmannschalter mit `ifup <name>_mesh` baut, schaltet damit
nichts wieder ein (am TL-WR1043ND v2 war das LAN-Mesh dadurch einige
Minuten weg, bis von Hand `ifup mesh_other` kam).

batman-Frames je Port verwerfen
-------------------------------

`ebtables-tiny` kann neben `--logical-in`/`--logical-out` (die Bridge) auch
`-i`/`-o` (der Port). Nur batman (Ethertype 0x4305) an einem Port, für den
Knoten selbst und für die Weiterleitung zu den anderen Ports:

```sh
ebtables-tiny -I INPUT   -p 0x4305 -i lan3 -j DROP
ebtables-tiny -I OUTPUT  -p 0x4305 -o lan3 -j DROP
ebtables-tiny -I FORWARD -p 0x4305 -i lan3 -j DROP
ebtables-tiny -I FORWARD -p 0x4305 -o lan3 -j DROP
```

IPv6 geht weiter durch, respondd-Abfragen über diesen Port funktionieren
also auch mit verworfenem batman. Ein Neuladen der Firewall löscht die
Regeln; wer sie braucht, muss sie regelmäßig prüfen und neu setzen.

Keine Zahlen wie `0.1` in `luasrc/`
-----------------------------------

Gluon kürzt Lua unter `luasrc/` beim Bau mit luasrcdiet 1.0.0. Das macht aus
`0.1` die Kurzform `.1` und liest die eigene Ausgabe danach zur Kontrolle
noch einmal mit dem Lexer ein. Das Host-Lua von OpenWrt hat den LNUM-Patch, und dort ist
`tonumber(".1")` **nil**. Der Build bricht dann ab:

```
Minifying .../luadest/usr/bin/nodestatus...
lua: .../luasrcdiet/llex.lua:93: [string]:241: malformed number
```

Die Zeilennummer gehört zur gekürzten Ausgabe, nicht zum Original.
Mit dem Lua 5.1 einer Linux-Distribution läuft dieselbe Datei durch, lokal
fällt das also nicht auf (neanderfunk-banner, Bau 26112207bro, 22.11.2026).
Statt Kommazahlen mit führender Null ganzzahlig rechnen: `a * 10 < b`
statt `a < b * 0.1`, `x + 1 / 2` statt `x + 0.5`. Gilt nur für `luasrc/`;
unter `files/` wird nichts gekürzt.

Vor einem Pin prüfen, mit einem schon gebauten Gluon-Baum (dort liegen
luasrcdiet und das Host-Lua von OpenWrt):

```sh
PATH=<gluon>/openwrt/staging_dir/hostpkg/bin:$PATH \
  luasrcdiet --noopt-binequiv -o /tmp/out.lua <datei>
```

Ohne Baum geht es auch mit Lua 5.1.5 und den Patches aus
`openwrt/package/utils/lua/patches-host` (`make linux`).

Config-Mode: kein `classList` an Eingabefeldern von gluon-web
--------------------------------------------------------------

gluon-web-model.js markiert ungültige Felder mit
`className += " gluon-input-invalid"` und nimmt die Markierung mit
`className.replace(/ gluon-input-invalid/g, "")` wieder ab, **mit
führendem Leerzeichen**. Ein eigenes `el.classList.add(...)` am selben Feld
schreibt `className` normalisiert neu, und dann steht das Wort am Anfang,
ohne Leerzeichen: Die Markierung geht nie mehr weg. Gesehen im Setup-Mode
(neanderfunk-config-mode-theme bis Version 1): Ein angefangenes Passwort ließ
sich nicht mehr leeren, Speichern wurde verweigert. Eigene Zustände an diesen Feldern
deshalb als Datenattribut setzen (`el.setAttribute('data-...', '')`), nie
als Klasse.

Dateien im Overlay nicht hinter dem Rücken löschen
--------------------------------------------------

Eine zum Test überschriebene Datei aus dem Image (etwa
`/lib/gluon/status-page/view/status-page.html`) nicht durch Löschen in
`/overlay/upper/...` zurückholen. overlayfs merkt das zur Laufzeit nicht:
Die Datei sieht danach aus wie das Original, lässt sich aber bis zum
nächsten Neustart nicht mehr überschreiben (`cp: can't create ...: File
exists`, M60, 22.11.2026). Stattdessen das Original vorher nach `/tmp`
sichern und mit `cp` zurückschreiben, oder nur über den gemounteten Pfad
arbeiten.

Unsere Pakete stehen nicht im Paketindex des Builds
---------------------------------------------------

Unter `output/packages/gluon-<site>-<release>/<target>/` (bei uns
`packages/` neben den Images) legt Gluon nur
`openwrt/bin/targets/<target>/packages/` ab, also Kernel-Module und
zielspezifische Pakete (`scripts/copy_output.lua`). Pakete aus Site-Feeds
wie `neanderfunk-*` landen unter `openwrt/bin/packages/<arch>/<feed>/` und
werden nicht kopiert. Das ist Gluons Verhalten, kein Fehler: Sie stecken nur
im Image. Nachinstallieren aus dem Netz geht für sie deshalb nicht; die
installierte Version zeigt auf dem Knoten `apk list --installed` (bis Gluon
2025.1 `opkg list-installed`).

Zwei `device`-Abschnitte für denselben Port
-------------------------------------------

netifd wendet gleichnamige `device`-Abschnitte in `/etc/config/network`
nacheinander an, jeder ersetzt den vorigen. Folge: Bei jedem `ubus call
network reload`, also auch bei `wifi reconf`, verlässt der Port die Bridge und
kommt wieder, auch ohne Änderung, und nur die Optionen des letzten Abschnitts
gelten. Optionen deshalb in den vorhandenen Abschnitt setzen, nie einen zweiten
anlegen. Doppelte findet:

```sh
uci show network | grep 'device\[.*name=' | cut -d= -f2 | sort | uniq -d
```

Aufgefallen am 23.12.2026 am Mercusys MR80X v2: `config_generate` schreibt die
LAN-MAC, Gluons `210-interface-mesh` hängte `isolate` in einem zweiten
Abschnitt an. Behoben per Gluon-Patch.

luasrcdiet ändert den Text von Lua-Dateien
-------------------------------------------

Alles unter `luasrc/` läuft beim Bau durch luasrcdiet. Leerzeichen, die Lua
nicht braucht, fallen dabei weg, auch in den Regeldateien unter
`lib/gluon/ebtables/`: Aus `rule 'MULTICAST_OUT ...'` wird
`rule'MULTICAST_OUT ...'`. Wer so eine Datei mit `sed` oder `grep` auswertet,
muss beide Formen treffen, und zum Testen gehören die Dateien aus dem gebauten
Paket, nicht die aus dem Quelltext. Gefunden am 29.12.2026 an
`neanderfunk-shoutbox` Version 1.

Siehe auch
----------

- [feldgeraete-dsa-swconfig.md](feldgeraete-dsa-swconfig.md): welche
  Geräte im Feld DSA haben und welche swconfig.
- [sysupgrade-aus-skripten.md](sysupgrade-aus-skripten.md): `sysupgrade`
  aus Skripten.
- [gluon-reconfigure.md](gluon-reconfigure.md): was `gluon-reconfigure`
  tut.
