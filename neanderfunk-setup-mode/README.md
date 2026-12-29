neanderfunk-setup-mode
======================

Der Config-Mode auf **einer** Seite: oben der Wizard (Knoten, Standort,
Internetverbindung, Außenbereich), darunter jedes Formular der Erweiterten
Einstellungen als eingeklappte Gruppe mit Zustandszeile. Gespeichert wird mit
einem einzigen „Speichern & Neustarten“. Information und Firmware-Upgrade
bleiben eigene Seiten und stehen oben im Menü.

In Gluons Config-Mode verliert, wer vom Wizard in die Erweiterten Einstellungen
wechselt, seine Eingaben. Auf einer Seite gibt es keinen Wechsel mehr.

Braucht [neanderfunk-config-mode-theme](../neanderfunk-config-mode-theme/README.md)
(kommt per `DEPENDS` mit); Gluons Theme muss dafür raus
(`-gluon-config-mode-theme` in `image-customization.lua`):

```lua
packages {
    '-gluon-config-mode-theme',
    'neanderfunk-setup-mode',
}
```

Ohne das Paket ist der normale Wizard zurück.

Was die Seite tut und was nicht
-------------------------------

Die Formulare bleiben die von Gluon und den Paketen. Das Paket lädt, prüft
und schreibt sie so wie `gluon-web-model`. Es entscheidet nur, welche
Formulare auf die Seite kommen, wie sie aussehen und wann sie geschrieben
werden. Neue Seiten unter „Erweiterte Einstellungen“ (ein neues
`model()`-Paket) erscheinen ohne Zutun als weitere Gruppe.

Regeln beim Speichern (`luasrc/usr/lib/lua/neanderfunk/setup-mode.lua`):

1. **Alles oder nichts.** Geschrieben wird nur, wenn alle Formulare gültig
   sind. Passwort und Bestätigung vergleicht gluon-web-admin erst beim
   Schreiben, deshalb prüft das Paket das vorher. Bei einem Fehler öffnet sich
   der Abschnitt, das Feld ist markiert, die Seite springt hin.
2. **Nur geänderte Formulare.** Verglichen wird, was die Seite angezeigt hat,
   mit dem, was zurückkommt. Ein unverändertes Formular wird nicht geschrieben.
   Das spart Flash-Schreibvorgänge und vermeidet Nebenwirkungen. Das
   Passwortformular würde leer sonst `passwd -l root` ausführen, und
   `authorized_keys` würde neu geschrieben.
3. **Der Wizard zuletzt, und immer.** Sein Schreiben setzt `configured`, ruft
   `gluon-reconfigure` und startet neu.
4. **Commit wird zu Save, Reconfigure wird übersprungen**, solange die
   Erweiterten Formulare schreiben. Der `gluon-reconfigure` des Wizards
   committet alles auf einmal (`001-reset-uci` beginnt mit `uci commit`) und
   lässt alle Upgrade-Skripte laufen: ein Commit und ein Reconfigure statt
   vieler.
5. **Frisch gelesen vor jedem Schreiben.** Vor jedem geänderten Formular der
   Erweiterten Einstellungen vergessen deren Cursor, was sie geladen haben
   (`refresh`), und lesen `/etc/config` samt Deltas neu. Sonst nähme ein
   Formular die Änderung eines anderen an derselben Liste zurück, etwa an den
   Rollen der WLAN-Bänder („WLAN“ und „Privates WLAN“). Der Wizard braucht das
   nicht: Er setzt nur einzelne Werte, die kein anderes Formular der Seite
   schreibt, und libuci liest beim Commit neu ein.

**Außenbereich** fragt Gluon doppelt ab: im Wizard (nur Outdoor-Geräte) und
unter WLAN. Auf der Seite steht es einmal. Die WLAN-Variante bleibt, weil
HT-Modus und der 5-GHz-Mesh-Schalter an ihr hängen. Auf Outdoor-Geräten
rückt sie in den Einrichtungsteil, auf allen anderen bleibt sie unter WLAN.

**Passwort:** Auf der Sammelseite bedeutet ein leeres Passwortfeld
„unverändert“. Zum Löschen gibt es den Schalter „Passwort entfernen“. Er
erscheint nur, solange ein Passwort gesetzt ist, und blendet die beiden
Felder aus. Gespeichert führt gluon-web-admin dann wie gewohnt
`passwd -l root` aus. Ist auch das Feld der SSH-Schlüssel leer, gibt es gar
keinen Fernzugriff mehr.

**Meldungen:** Unter einem Feld mit Fehler steht, was es erwartet, zum
Beispiel „Mindestens 12 Zeichen.“, „Keine gültige IPv4-Adresse.“ oder
„Pflichtfeld, bitte ausfüllen.“. Die Meldung ergibt sich aus dem Datentyp des
Feldes. Passwort und Bestätigung vergleicht die Seite schon im Browser
(„Die Passwörter sind nicht gleich.“) und noch einmal auf dem Knoten.

Die alten Adressen unter `admin/` funktionieren weiter und zeigen die
einzelnen Seiten wie bisher.

**Nur „Speichern & Neustarten“** (bewusst): Einen Knopf
„Speichern“ ohne Reboot gibt es auf der Sammelseite nicht, ohne
Seitenwechsel wäre er sinnlos. Im klassischen Wizard bleibt er. Unten rechts
läuft eine Leiste mit dem Knopf und einem Zähler der Änderungen mit.

**Größe:** siehe [Platzbedarf](#platzbedarf), zusammen mit
neanderfunk-config-mode-theme etwa 22 KB.

Setup-Mode beendet sich selbst
------------------------------

Ein Knoten, der im Setup-Mode vergessen wird, kommt nach einer Frist (Vorgabe
24 h) von allein zurück ins Netz: Nach Ablauf geschieht dasselbe wie bei
„Speichern & Neustarten“ (configured=1, `gluon-reconfigure`, Reboot). Auf
einem nie eingerichteten Knoten bleiben es die Standardwerte. Anlass: ein
Testgerät, gut 25 h im Setup-Mode vergessen (04.10.2026).

Dateien: `/lib/gluon/setup-mode/init.d/neanderfunk-setup-autoexit` (Symlink
`rc.d/S98…`) startet beim Eintritt in den Setup-Mode eine procd-Instanz mit
`/lib/gluon/neanderfunk-setup-mode/autoexit run <sekunden>`. Die Frist misst
`sleep`, also unabhängig von der Uhrzeit (die steht im Setup-Mode ohne NTP).

Einstellung, die erste gesetzte gilt:

| Ort | Schlüssel | Werte |
|---|---|---|
| uci | `gluon-setup-mode.@setup_mode[0].autoexit` | 0/1 (auch true/false, on/off, yes/no) |
| uci | `gluon-setup-mode.@setup_mode[0].autoexit_timeout` | Sekunden |
| site.conf | `setup_mode.autoexit.enabled` | true/false |
| site.conf | `setup_mode.autoexit.timeout` | Sekunden, 600 bis 604800 (check_site) |
| Vorgabe | | an, 86400 s |

```lua
setup_mode = {
  autoexit = {
    enabled = true,      -- ohne Angabe: an
    timeout = 86400,     -- ohne Angabe: 24 h
  },
},
```

`/lib/gluon/neanderfunk-setup-mode/autoexit conf` zeigt, was gilt
(`<an> <sekunden>`).

**Kein paralleles Speichern.** Das Skript nimmt denselben Lock wie der
Wizard (`/var/gluon/setup-mode/wizard-save`, gluon-patches-fixes
`wizard-save-lock`): atomar anlegen, PID hinein, nach `gluon-reconfigure`
`wizard-save.done`. Hält das Skript den Lock, wartet ein Klick auf
„Speichern & Neustarten“ und bekommt danach nur die Neustart-Seite. Hält ein
Klick den Lock, tritt das Skript zurück und versucht es alle 30 s wieder.
Rebootet der Knoten danach nicht (Formular ungültig, der Wizard gibt den Lock
frei), läuft es weiter, bis es den Lock bekommt oder ein `.done` sieht. Einen
verwaisten Lock (Prozess weg, kein `.done`) übernimmt es wie der Wizard.

Technik: Interna, auf die sich das Paket verlässt
-------------------------------------------------

Bei jedem Gluon-Update prüfen, besonders beim Wechsel der OpenWrt-Basis
(nächster: 25.12):

- **Ladereihenfolge der Controller:** Der Dispatcher lädt
  `controller/*.lua`, dann `controller/*/*.lua`, jeweils nach `posix.glob`
  sortiert. `neanderfunk-setup-mode/` kommt nach `gluon-config-mode/` und
  überschreibt `{"wizard"}`. Ändert sich das, kommt der normale Wizard
  zurück. Kaputt geht dabei nichts.
- **Controller erneut ausgewertet:** Der Dispatcher-Baum hält nur Closures.
  Welche Einträge Formulare sind (`model()`) und zu welchem Paket sie
  gehören, liest das Paket deshalb aus einer zweiten Auswertung der
  Controller-Dateien mit eigener Umgebung.
- **Template je Knoten:** `node.template` und `node.package`. Nur Gluons
  Standard-Templates (`model/form`, `model/section`, `model/valuewrapper`)
  werden ersetzt. Eigene Templates der Pakete bleiben.
- **Wizard-Module:** `wizard.lua` lädt sie mit
  `setfenv(assert(loadfile(file)), getfenv())()(f, uci)`. Für die Zuordnung
  Modul → Gruppe wird `loadfile` für diesen einen Aufruf umhüllt. Lädt
  `wizard.lua` einmal anders, landen die Abschnitte in einer Gruppe ohne
  Titel.
- **Form-IDs** werden eindeutig gemacht (`id.nf-<seite>[-<form>]`), sonst
  hießen die Formulare aller Seiten `id.1`.

Geprüft
-------

In QEMU (x86-64, Setup-Mode, eine NIC mit hostfwd auf 192.168.1.1:80).
Templates, CSS, JS und Lua hängen nicht von der Architektur ab. Ins Overlay
kopiert, laufen sie auf jedem Knoten im Setup-Mode.

Gleichzeitige Änderungen am 22.12.2026, nachgestellt außerhalb des
Setup-Modes, noch nicht im Browser: Client-WLAN 2.4 aus und privates WLAN an in
einem Speichern, beides bleibt erhalten. Dass der Wizard nichts zurücknimmt, ist
mit libuci auf einem D-Link M60 geprüft.

Autoexit am 04.10.2026 in QEMU (x86-64, 26100312bro, frisches Image im
Setup-Mode): Vorgaben und uci-Varianten von `conf`; Ablauf nach 90 s
(gespeichert, Reboot, Normalbetrieb mit configured=1, enabled=0); fremder Lock
mit lebendem Prozess (Rückzug, alle 30 s neu), danach verwaister Lock
übernommen und rebootet; umgekehrt Klick per CGI-POST, während der Lock
gehalten wird (wartet, kein zweites `gluon-reconfigure`, nach `.done`
Neustart-Seite).

LAN-Seite: DHCP-Client statt DHCP-Server im fremden Netz
--------------------------------------------------------

Gluon vergibt im Setup-Mode auf den LAN-Ports sofort Adressen aus
192.168.1.0/24. Steckt der Knoten dabei in einem Bestandsnetz, etwa nach
`sysupgrade -n`, bekommen dessen Geräte falsche Adressen und verlieren den
Internetzugang. Deshalb sucht der Knoten zuerst nach einem DHCP-Server, beim
Start und bei jedem neu gesteckten Kabel (15 s), danach alle 30 bis 46 s:

![Steckt ein Kabel, sucht der Knoten 15 Sekunden nach einem DHCP-Server. Ist keiner da, vergibt er selbst Adressen, die Seite steht unter 192.168.1.1. Am Heimrouter lässt er sich eine Adresse geben. Bei einem anderen Knoten im Setup-Mode ordnet er sich unter. Im Client-Netz eines Freifunk-Routers hält er sich zurück.](docs/bilder/lan-seite.svg)

| Zustand | wann | eigener DHCP-Server, 192.168.1.1 | Setup-Seite am Kabel | SSH am Kabel |
|---|---|---|---|---|
| `server` | kein fremder DHCP-Server, auch wenn am Kabel nur Mesh läuft | ja | ja | ja |
| `client` | fremder DHCP-Server | nein, Adresse von dort | ja | nein |
| `peer` | der DHCP-Server ist ein anderer Knoten im Setup-Mode (192.168.1.1, nennt keinen Router) | nein, Adresse von dort | ja | nein |
| `freifunk` | die Adresse liegt im `prefix4` einer unserer Domains, das Kabel steckt im Client-Netz | nein | nein | nein |
| `probe`, `idle` | Suche läuft, kein Kabel | nein | nein | nein |

Kommt die Suche aus dem Zustand `server`, bleiben Adresse und Seite so lange
erreichbar, nur der DHCP-Server hält still. SSH ist in fremden Netzen zu, weil
root im Setup-Mode kein Passwort hat. Der Knoten meldet sich beim DHCP-Server
als `gluon-setup-XXXX` (die letzten vier Stellen der primären MAC-Adresse),
unter diesem Namen steht er im Heimrouter.

**Mehrere neue Knoten an einem Switch.** Einer vergibt die Adressen und hat
die 192.168.1.1, die anderen ordnen sich als `peer` unter. Sie suchen alle 30
bis 46 s nach. Ist der erste fertig eingerichtet, übernimmt innerhalb etwa
einer Minute der nächste die 192.168.1.1. Die Frist unten gilt in `peer`
nicht. Welcher Knoten gerade antwortet, zeigt der Hostname auf der Seite.

**Frist.** In `client` und `freifunk` speichert der Knoten nach 20 Minuten
ohne Eingabe und startet neu. Seitenaufrufe und Eingaben beginnen die Frist
neu (`cgi-bin/alive`, höchstens einmal pro Minute). Ist `autoexit`
abgeschaltet, gilt auch diese Frist nicht.

**Bekanntgabe der Adresse.** Manche Bootloader melden sich ebenfalls als
192.168.1.1, aber mit einer anderen MAC-Adresse. Ein Rechner, der sich die
gemerkt hat, erreichte den Knoten danach oft minutenlang nicht, auch nicht nach
Umstecken. Der Knoten gibt seine Adresse deshalb selbst per Gratuitous ARP
bekannt, in `server` eine Minute lang alle 5 s, in `client` einmal.

**Getrennte LAN-Ports.** Hat das Gerät mehrere LAN-Ports als einzelne
Interfaces (DSA), sind sie im Setup-Mode voneinander isoliert. Wer zwei Netze
an einen Knoten steckt, verbindet sie damit nicht. WAN ist im Setup-Mode
ohnehin nicht Teil der Bridge.

```lua
setup_mode = {
  lan = {
    dhcp_client = true,  -- ohne Angabe: an; false: LAN-Seite wie bei Gluon
    timeout = 1200,      -- Sekunden, 300 bis 86400; ohne Angabe: 20 min
  },
},
```

Braucht den Firmware-Patch `setup-mode-lan` (gluon-patches-packages). Fehlt
er, bleibt die LAN-Seite wie bei Gluon, mit einer Zeile im Log.

Grenzen:

- Antwortet ein DHCP-Server erst nach mehr als 15 s, etwa weil der Switch den
  Port so lange sperrt, vergibt der Knoten bis zur Nachsuche selbst Adressen.
- Ein Heimnetz, das zufällig einen Adressbereich unserer Domains nutzt, gilt
  als Freifunk-Netz. Umgekehrt gilt das Client-Netz einer anderen Community
  als Heimnetz.
- In `client` gibt es keine Default-Route: Die Seite ist nur aus dem Netz am
  Kabel erreichbar, nicht aus anderen gerouteten Netzen.
- Stecken Heimrouter und Rechner an zwei LAN-Ports desselben Knotens (DSA),
  bekommt der Rechner keine Adresse: Der Knoten ist Client und vergibt keine,
  und zum Router kommt der Rechner wegen der getrennten Ports nicht durch. Den
  Rechner dann an den Router stecken oder das Kabel zum Router abziehen.
- Geräte ohne DSA (swconfig) sehen kein neu gestecktes Kabel, dort hilft nur
  die Nachsuche. Ihre LAN-Ports trennt der Knoten nicht.

Dateien: `/lib/gluon/neanderfunk-setup-mode/lan` (Wächter),
`/lib/gluon/setup-mode/init.d/neanderfunk-setup-lan` (S21), Zustand in
`/var/gluon/setup-mode/lan-state`.

Getestet am 28.12.2026 mit Gluon 2026.1 (26122719bro und 26122804bro):

- x86-VM mit zwei LAN-Ports: ohne DHCP-Server Adresse, Seite und SSH an beiden
  Ports wie bisher, zwischen den Ports kommt nichts durch (Gegenprobe ohne
  Isolation: alles). Fremder DHCP-Server, auch wenn er erst nach 6 s antwortet:
  Seite erreichbar, SSH über IPv4 und IPv6 zu, kein eigenes DHCP-Angebot.
  Adresse aus 10.21.0.0/16: alles zu. Kabel ab, umgesteckt, DHCP-Server weg,
  Wächter abgeschossen, zusammen mit dem Setup-WLAN. Ablauf der Frist mit und
  ohne Eingabe (gespeichert, neu gestartet).
- Dasselbe mit dnsmasq und udhcpd als Router, mit Antworten nach 4 und 10 s
  und mit Servern, die erst 20 und 40 s nach dem Kabel starten. Client-Netz und
  reines LAN-Mesh eines zweiten Gluon. `sysupgrade -n` vom Vorgängerbau.
- Zwei Setup-Knoten an einem Kabel, nacheinander und zugleich eingeschaltet:
  einer Server, einer `peer` mit gleichbleibender Adresse. Nach dem Einrichten
  des einen hatte der andere nach 33 s die 192.168.1.1. Heimrouter mit
  derselben Adresse: `client`.
- Falsche MAC-Adresse zu 192.168.1.1 im ARP-Cache: ohne Bekanntgabe nach 25 s
  noch kein Ping, mit Bekanntgabe sofort, sobald der Knoten die Adresse hat.
- Zyxel NWA55AXE am Heimrouter: Client, nachdem die Suche von 5 auf 15 s verlängert
  war. Der Router brauchte bis zu 4 s für seine Antwort. Mi Router 4A Gigabit
  mit reinem Mesh am Kabel: Server.
- Spanning Tree und LLDP sendet die Bridge nicht.

Noch nicht geprüft: ob die Switch-Chips aller DSA-Geräte die Ports wirklich
trennen (mit Kabeln an zwei Ports).

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro; LAN-Seite ergänzt am 28.12.2026). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 17 KB im squashfs (xz).
- **RAM dauerhaft:** nichts.
- **RAM kurzzeitig:** nur im Config-Mode.

Lizenz
------

BSD-3-Clause, siehe [LICENSE](LICENSE).
