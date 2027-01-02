neanderfunk-port-roles
======================

Gibt jedem Netzwerk-Port eine eigene Rolle (Uplink, Mesh, Client), auch
einzeln aus der LAN-Gruppe heraus, und legt fest, wie Mesh-Ports untereinander
verbunden werden (Mesh-Modus). Bedienung über die Seite „Ports“ in den
Erweiterten Einstellungen oder per `portrole`. Geschrieben für **Gluon
2025.1**.

![Beispiel mit vier Ports: Uplink führt zum Heimrouter und ins Internet, Mesh zu einem weiteren Freifunk-Knoten, Client zu PC, Drucker oder Access Point. Ein Port ohne Rolle wird nicht verwendet.](docs/bilder/rollen.svg)

Vor dem Einsatz: Abhängigkeiten und Dauerlast
---------------------------------------------

Wer Ports einzeln setzt, legt sich je nach Gerät unterschiedlich fest. Auf Geräten
mit DSA ist das folgenlos. **Auf der Archer-C7-Familie gibt es danach keinen
einfachen Weg zurück: Ab dem ersten aufgeteilten Knoten gehört dieses Paket in jede
künftige Firmware.**

| Gerät | nötige Pakete | Bindung |
| --- | --- | --- |
| DSA, eigene Netzwerkkarten | neanderfunk-banner (`portrole`) | keine, es entstehen gewöhnliche Gluon-Einstellungen |
| dasselbe mit Mesh-Modus `separate` | zusätzlich neanderfunk-port-roles | gering: ohne das Paket gilt wieder Gluons `mesh_other` |
| Archer C7 v2/v4/v5, A7 v5, C5 v1 mit einzeln gesetzten LAN-Ports | beide | **dauerhaft**, siehe unten |
| dieselben Modelle, nie aufgeteilt | keines | keine, die Konfiguration ist dieselbe wie ohne das Paket |

### Was auf der Archer-C7-Familie dauerhaft dazukommt

Gluon kennt dort keine einzelnen LAN-Ports. Die VLANs im Switch legt dieses Paket
bei jedem Update neu an ([wie](#lan-ports-einzeln-hinter-swconfig)). Daraus folgt:

* **Das Paket muss in jede Firmware.** Fehlt es auch nur einmal, benutzt ein
  aufgeteilter Knoten seine LAN-Ports nicht mehr, und der Switch verbindet die vier
  Buchsen miteinander. Steckt an einer das Heimnetz und an einer anderen ein
  Freifunk-Client, sind beide im selben Netz. Kommt das Internet nur über einen
  LAN-Port, ist der Uplink weg.
* **Kein Rollback auf eine Version ohne das Paket**, aus demselben Grund.
* **Prüfung vor jedem neuen Gluon- oder OpenWrt-Pin**, auch innerhalb einer Version:
  [Liste](../docs/versionswechsel-pruefung.md#lan-ports-einzeln-auf-der-archer-c7-familie).
* **Stellt OpenWrt ein Modell auf DSA um**, muss die Migration schon in der ersten
  Firmware mit DSA stecken. Sie liegt dem Paket bei, das Gerät selbst war damit aber
  noch nicht zu prüfen.

Das gilt, sobald die Firmware den Befehl anbietet: Jede Person mit Zugang zum
Knoten kann ihn aufteilen, ohne dass es zentral auffällt. Wer das nicht dauerhaft
tragen will, nimmt das Paket für diese Modelle besser gar nicht erst auf.

### Ausstieg

Nur Knoten für Knoten und mit jemandem vor Ort:

1. Kabel aus den LAN-Ports ziehen. Kommt das Internet über einen LAN-Port, das Kabel
   in die WAN-Buchse stecken und `portrole wan uplink` setzen.
2. `portrole lan client` oder `portrole lan none`, dann `reconf`.
3. Erst wenn das auf allen aufgeteilten Knoten erledigt ist, das Paket weglassen.

Eine Firmware, die alle Knoten von selbst zurückstellt, ist keine Lösung: Steckt noch
ein Kabel zum Heimnetz in einem LAN-Port, hinge es danach im Client-Netz.

Bedienung
---------

### Seite „Ports“

Seite **„Ports“** in den Erweiterten Einstellungen (hinter „Netzwerk“): je Port
die Rollen, dazu der Mesh-Modus und für die aktuellen Mesh-Ports, ob der Switch
in Hardware isoliert und was `auto` gerade bedeutet. Umgesetzt wird wie unten
beschrieben (`portroles.apply()`), nur für Zeilen, die auf dieser Seite geändert
wurden, gesammelt in `f:write` auf einem frisch geladenen Cursor (siehe
„Sammelseite“). Gespeichert wird wie auf Gluons Seite „Netzwerk“ nur per
`commit`; wirksam wird es mit dem Reconfigure beim „Speichern & Neustarten“ im
Wizard.

### Von Hand

`portrole lan2 client` (zurück: `portrole lan2 lan`), danach `reconf`; VLANs
siehe [VLANs je Port](#vlans-je-port).

Eine Rolle je Port
------------------

Die Seite „Ports“ zeigt je einzeln verwendbarem Port (DSA-Port, eigene
Netzwerkkarte) eine Zeile, auch wenn er wie ab Werk in einer Gruppe steckt
(`gluon.iface_lan` mit `name='/lan'`). **Eingegriffen wird nur, wenn sich etwas
ändert** - derselbe Weg wie beim Befehl `portrole` (neanderfunk-banner):

* Ein Port mit der Rolle seiner Gruppe bleibt in der Gruppe.
* Bekommt ein Port eine andere Rolle, wird er herausgelöst: die Gruppe behält
  die Liste der übrigen Ports (`name='lan1 lan3'`), der Port bekommt eine
  eigene Sektion `gluon.iface_<port>` (`.` wird `_`; ist der Name belegt,
  `iface_port_<port>`). Die Hop-Penalty der Gruppe wandert mit.
* Wollen alle Ports einer Gruppe dieselbe neue Rolle, bekommt die Gruppe diese
  Rolle, statt zerlegt zu werden.
* Bekommt ein herausgelöster Port wieder die Rolle seiner Board-Gruppe, wandert
  er zurück, seine Sektion entfällt; ist die Gruppe wieder vollständig, steht
  dort wieder `/lan`.
* Sektionen, die nicht nur für den einen Port angelegt wurden (Gluons
  `iface_wan`, `iface_extra_*` von neanderfunk-legacy-migrate), bleiben stehen
  und bekommen nur die Rolle.

Ein Knoten, an dem niemand die Seite benutzt, behält Gluons Aufbau.

**Hinter swconfig** (ältere ath79) hängen alle LAN-Ports an einem `eth0.1`; die
Seite zeigt dann eine Zeile je Gruppe („LAN (eth0.1)“) und einen Hinweis.
Ausnahme ist die Archer-C7-Familie, siehe
[LAN-Ports einzeln hinter swconfig](#lan-ports-einzeln-hinter-swconfig).

Gluon baut aus den Sektionen wie immer `br-client`, `br-wan` und das Mesh. Ein
Port ohne Rolle wird nicht verwendet.

Die Seite bietet je Zeile **genau eine Rolle** (Radio-Buttons). Uplink und Mesh
zusammen (Mesh-on-WAN) gibt es bewusst nicht: Der Heimrouter strahlt die
batman-Frames sonst als Broadcast ins Heim-WLAN ab und legt es lahm. Wer das
wirklich will, setzt es per SSH (`uci add_list gluon.iface_wan.role=mesh`,
dann `gluon-reconfigure`). Stehen in uci mehrere Rollen, zeigt die Seite die
erste in der Reihenfolge Uplink, Mesh, Client als gewählt; geschrieben wird nur, wenn jemand eine andere
wählt, die Kombination bleibt sonst stehen. Eine Zeile ohne Rolle zeigt keine
Wahl und bleibt beim Speichern, wie sie ist. Dieselbe Regel gilt per Patch auf
Gluons Seite „Netzwerk“ (gluon-patches-packages, `config-mode/network-one-role`).

Mesh-Modus
----------

`gluon.port_roles.mesh_mode`, umgesetzt von `230-neanderfunk-port-roles` nach
`210-interface-mesh` und vor `300-firewall-rules`:

| Modus | Ergebnis |
| --- | --- |
| `isolate` (Vorgabe) | Gluons eigener Weg: eine Bridge `mesh_other`, `isolate` an jedem Port |
| `auto` | `isolate`, wenn es auf allen Mesh-Ports wirkt, sonst `separate` |
| `separate` | je Port eine Bridge `mesh_<port>` mit eigenem `gluon_wired`, also ein eigenes batman-adv-Interface - wirkt wie Isolation, ohne dass der Switch sie können muss |
| `bridge` | eine gemeinsame Bridge ohne Isolation |

![Zwei Mesh-Knoten B und C hängen an zwei Ports von Knoten A. Bei isolate und separate sehen sie sich nicht direkt, sondern nur über das Mesh von A. Bei bridge sehen sie sich direkt.](docs/bilder/mesh-modus.svg)

`auto` hält `isolate` für wirksam bei eigenen Netzwerkkarten (die Bridge
arbeitet dort im Kernel, in Software) und bei Switch-Ports mit den Treibern `mt753*` oder `qca8k*` ab
Kernel 6.6; sonst getrennte Bridges.

Bei getrennten Bridges braucht jede eine eigene MAC: alle DSA-Ports teilen sich
die des CPU-Ports, und ohne VXLAN sitzt batman-adv direkt auf der Bridge. Gluons
`generate_mac()` hat nur 8 Plätze, und die sind vergeben. Das Paket leitet die
MAC deshalb aus einem Hash über primäre MAC und Portnamen ab (lokal verwaltet,
stabil über Reboots und Updates). Mit VXLAN bekommt das VXLAN-Device vom Kernel
eine zufällige MAC; `func`/`index` für Gluons Ableitung werden bewusst nicht
gesetzt, sonst hätten alle Bridges dieselbe.

Die Firewall braucht keinen Eingriff: `300-firewall-rules` nimmt jedes
`gluon_wired`-Interface außer `mesh_uplink` in die Zone `wired_mesh`.

VLANs je Port
-------------

Auf einem einzeln verwendbaren Port (DSA-Port oder eigene Netzwerkkarte) lassen
sich getaggte VLANs anlegen. Jedes VLAN ist eine eigene Sektion
`gluon.iface_<port>_<vid>` mit `name='<port>.<vid>'` und eigenen Rollen;
netifd legt das VLAN-Unterinterface an, sobald es in einer Bridge oder einem
Interface auftaucht. Auf der Seite „Ports“ gibt es dafür je Port eine Liste von
VLAN-IDs; ein neues VLAN erscheint nach dem Speichern als eigene Zeile unter
„Rollen“.

**Dieselbe VLAN-ID kann auf verschiedenen Ports verschiedene Rollen haben** -
`lan3.5` und `lan4.5` sind zwei getrennte Netdevs. VLAN-Unterinterfaces verbindet
der Kernel in Software; für reine VLAN-Mesh-Ports wählt `auto` deshalb
`isolate`.

Von Hand:

```
uci set gluon.iface_lan3_5=interface
uci set gluon.iface_lan3_5.name='lan3.5'
uci add_list gluon.iface_lan3_5.role='mesh'
uci commit gluon
```

LAN-Ports einzeln hinter swconfig
---------------------------------

Auf **Archer C7 v2/v4/v5, Archer A7 v5 und Archer C5 v1** lassen sich die vier
LAN-Ports einzeln setzen, mit je einer Rolle:

```
portrole lan1 uplink
portrole lan2 mesh
portrole lan4 client
reconf
```

Beim ersten Mal wird die Gruppe `lan` aufgeteilt, die übrigen Ports behalten
deren Rolle. `portrole lan <rolle>` hebt die Aufteilung wieder auf, ebenso eine
Rolle für `/lan` auf Gluons Seite „Netzwerk“. Sind alle vier Ports client, ist
`lan` von selbst wieder eine Gruppe. Ohne einen solchen Befehl ändert sich an
einem Knoten nichts, auch nicht durch ein Update.

Gespeichert sind nur Port und Rolle:

```
config interface 'iface_lan2'
        option switch_port 'lan2'
        list role 'mesh'
        option name 'eth1.12'
```

`name` ist abgeleitet. `025-neanderfunk-switch-ports` rechnet ihn bei jedem
`gluon-reconfigure`, also auch bei jedem Update, neu aus und schreibt die VLANs
des Switches dazu:

| VLAN | Ports |
| --- | --- |
| 2 | WAN wie ab Werk, dazu alle LAN-Ports mit der Rolle uplink |
| 10 | alle LAN-Ports mit der Rolle client |
| 11-14 | je ein LAN-Port mit der Rolle mesh (`lan1` = 11) |
| 15 | LAN-Ports mit der Rolle uplink, wenn WAN selbst nicht uplink ist |

An den Buchsen ist alles ungetaggt. Zwischen WAN und einem uplink-Port leitet der
Switch direkt weiter, ebenso zwischen mehreren client-Ports. Mesh-Ports sind
getrennt; ohne eigene Einstellung gilt für sie der Mesh-Modus `separate`, jeder
ist ein eigenes batman-adv-Interface (`mesh_lan2`).

* **Passt etwas nicht** (Modell, `board.json`, Rolle), bleibt nur das WAN-VLAN
  stehen: WAN läuft weiter, die LAN-Ports sind ohne Funktion und voneinander
  getrennt. `nodestatus` warnt dann.
* **Auf einer Firmware ohne dieses Skript** (Rückschritt auf eine ältere Version)
  verbindet der Switch die vier LAN-Buchsen wie ab Werk miteinander. WAN ist davon
  getrennt und läuft weiter, der Knoten selbst benutzt die LAN-Ports nicht. Wer
  dort ein Heimnetz und Freifunk-Clients an LAN-Ports hat, zieht vorher ein Kabel.
* **Uplink nur über einen LAN-Port** (WAN ohne Rolle uplink) hängt am Skript: Auf
  einer älteren Firmware fehlt das Internet. `portrole` weist darauf hin.
* Das Skript prüft Modell und `board.json`, rechnet zuerst und schreibt dann. Es
  endet immer mit 0, damit `reconf` in jedem Fall neu startet.
* **Setup-Modus:** Dort gilt die Standard-Belegung, alle LAN-Ports erreichen die
  Setup-Seite (`neanderfunk-port-roles-switch`, direkt nach dem Netzwerk-Start).
* **Wechsel auf DSA:** Stellt OpenWrt ein Modell um, schreibt
  `024-neanderfunk-switch-ports-dsa` beim ersten Update `name` auf die echten
  Ports `lan1` bis `lan4` um, auch bei uplink. Rollen, Mesh-Interfaces und
  deren MACs bleiben, der Mesh-Modus bleibt `separate`. VLAN- und
  Setup-Skript tun dann nichts mehr. `switch_port` bleibt für den Rückweg stehen.
  Bisher nur am Rechner geprüft (`tests/switchports_test.lua`), weil es noch
  keine solche Firmware gibt. Was vor jedem neuen Gluon zu prüfen ist:
  [versionswechsel-pruefung.md](../docs/versionswechsel-pruefung.md).
* Der TL-WR1043ND v2/v3 ist gleich aufgebaut, aber nur für Testgeräte
  freigegeben (`gluon.port_roles.switch_test='1'`).

Die Logik steht in `neanderfunk.switchports`, der Befehl
`neanderfunk-switch-ports` ist der Handgriff dafür (`plan` zeigt die VLANs).

Sammelseite (neanderfunk-setup-mode)
------------------------------------

Im Setup-Mode stehen Gluons Seite „Netzwerk“ und „Ports“ auf einer Seite und
werden gemeinsam gespeichert: erst alle geänderten Admin-Formulare (commit wird
dort zu save), „Netzwerk“ vor „Ports“, zuletzt der Wizard mit
`gluon-reconfigure` und Reboot. Beide schreiben `gluon.iface_*.role`. Damit
eine Änderung auf „Netzwerk“ nicht von unberührten Zeilen dieser Seite
zurückgenommen wird, zählt hier nur, was gegenüber der Anzeige geändert wurde,
und geschrieben wird auf einem frisch geladenen Cursor, der die schon
gespeicherten Deltas von „Netzwerk“ sieht. Bei echtem Widerspruch (dieselbe
Rolle auf beiden Seiten verschieden geändert) gewinnt „Ports“.

Hintergrund
-----------

Gluon baut das kabelgebundene Netz bei jedem `gluon-reconfigure` aus
`/etc/config/gluon` neu; `/etc/config/network` ist ein Wegwerfprodukt (siehe
[docs/gluon-reconfigure.md](../docs/gluon-reconfigure.md)). Jede Sektion `gluon.iface_*` hat eine Portliste
(`name`) und Rollen (`uplink`, `mesh`, `client`). Ab Werk gibt es nur
`iface_lan` (alle LAN-Ports), `iface_wan` und `iface_single` - wer LAN-Ports
unterschiedlich nutzen wollte, hat früher Bridges in `network` gebaut, und die
waren beim nächsten Update weg.

Außerdem legt `210-interface-mesh` alle Mesh-Ports, die nicht Uplink sind, in
**eine** Bridge `mesh_other` mit `isolate` an jedem Port. Ob `isolate` wirkt,
hängt am Switch-Treiber: Kernel 5.15 (Gluon 2023.2) reicht das Flag gar nicht
an den Switch weiter, ein Switch mit Hardware-Bridging leitet zwischen den Ports
dann einfach weiter. Kernel 6.6 in Gluon 2025.1 tut es, und OpenWrt hat die
Umsetzung für `mt7530`/`mt7531` und `qca8k` (auch den IPQ4019-Switch)
nachgerüstet (`790-56-…mt7530…bridge-port-isolation`, `793-03-…qca8k…`).

Einschränkungen
---------------

* **Nur DSA-Ports, eigene Netzwerkkarten und die Archer-C7-Familie.** Bei den
  übrigen Geräten mit **swconfig** (ältere ath79) hängen die LAN-Ports hinter einem VLAN-Unterinterface wie
  `eth0.1` und erscheinen als eine Schnittstelle. Rollen gelten dort für alle
  gemeinsam, einzelne Ports und VLANs je Port lassen sich nicht einstellen - die
  Seite sagt das auf solchen Geräten ausdrücklich. Grund: bei swconfig gilt ein
  VLAN für den ganzen Switch; dieselbe VLAN-ID mit verschiedenen Rollen auf
  verschiedenen Ports wäre dort gar nicht abbildbar, und alles andere hieße, die
  Switch-VLANs selbst zu verwalten.
  Welche Feldgeräte das betrifft (rund die Hälfte, und 2025.1 ändert daran
  nichts): [docs/feldgeraete-dsa-swconfig.md](../docs/feldgeraete-dsa-swconfig.md).
* **Noch nicht am Gerät geprüft:** ob ein VLAN-Unterinterface auf einem
  DSA-Port, der zugleich (ungetaggt) in einer Bridge steckt, bei
  `mt7530`/`qca8k` sauber durchgereicht wird; `qca8k` (IPQ4019) überhaupt;
  der Modus `bridge`, `separate` unter 6.6.
* **Ein Port ohne Rolle** wird nicht verwendet; ein VLAN ohne Rolle ebenso.

Geprüft
-------

**02.01.2027, Gluon 2026.1 (26123107bro und 27010103bro, Kernel 6.12)**,
LAN-Ports einzeln hinter swconfig, zwei TL-WR1043ND v2 mit Testschalter (gleicher
Aufbau wie Archer C7 v2), Dateien von Hand aufgespielt:

* wan+lan1 uplink, lan2 client, lan3+lan4 mesh: zwei Mesh-Nachbarn an zwei
  Buchsen, jeder an seinem eigenen batman-adv-Interface, untereinander nicht
  direkt erreichbar. 1500 Byte große Pakete gehen ohne Verlust durch. VPN über WAN läuft.
* WAN ohne Rolle, lan1+lan3 uplink: Pakete von lan3 kommen in `br-wan` an.
* Update per Autoupdater auf eine Firmware ohne das Skript: gluon-Konfiguration
  bitgleich, WAN und VPN laufen. Mit Skript danach wieder dieselbe Belegung und
  dieselben MACs.
* Unbekannter Port in gluon: nur das WAN-VLAN bleibt, `gluon-reconfigure` endet mit 0.
* `portrole lan mesh`: wieder die Belegung ab Werk.
* Setup-Modus: Standard-Belegung, Nachbar am LAN-Kabel antwortet. Ein
  `/etc/init.d/network reload` von Hand lädt dort wieder die Aufteilung, bis zum
  nächsten Neustart.
* Mesh-Modus `separate` auf DSA (Xiaomi 4A Gigabit, mt7530): läuft. Ohne
  Einstellung ist die Netzkonfiguration dort dieselbe wie mit Version 3.

Noch offen: ein echter Archer C7 (beide Bauarten), ein Kabel in einem
uplink-LAN-Port zusammen mit WAN, Durchsatz, Update von Skript zu Skript.

**06.10.2026, Gluon 2025.1 (26100604bro, Kernel 6.6.151)**, Xiaomi 4A Gigabit
`33f1` (mt7530), lan1 am ERX, lan2 am WDR3600, beide Mesh:

* `isolate` wirkt in Hardware: Der WDR3600 sieht über sein Kabel nur den 33f1,
  nicht den ERX. Gegenprobe: `isolated` an beiden Ports zur Laufzeit 40 s aus -
  der ERX erscheint sofort als Kabel-Nachbar des WDR3600, danach wieder weg.
* Rollen je Port über `portroles.apply()` und echtes `gluon-reconfigure` mit
  Reboot: lan1 Mesh, lan2 Client. `lan2` steckt in `br-client` (MAC des
  WDR3600 dort gelernt), `lan1` direkt am batman-adv, Gateway über lan1; beim
  WDR3600 laufen die Kabel-Nachbarn aus, über den Client-Port kommt kein Mesh.
  Rückweg (lan2 wieder Mesh): `iface_lan2` entfällt, `iface_lan` wieder `/lan`,
  nach dem Reboot Ausgangszustand.
* Seite per Config-Mode-CGI im Normalbetrieb (Dateien per bind-mount aus
  `/tmp`): GET zeigt je Port eine Zeile, die Rollen und „mt7530-mdio, isoliert in
  Hardware"; POST lan2 Client und zurück schreibt dasselbe wie oben.
* WDR3600 (swconfig): GET zeigt „eth0.1“/„eth0.2“ je Gruppe und den Hinweis,
  keine VLANs.

`gluon-reconfigure` meldete dabei rc=1. Ursache war nicht dieses Paket: In
26100604bro waren `009`/`015` von neanderfunk-legacy-migrate nicht ausführbar
(behoben im Feed 9986c08).

**07.10.2026, Sammelseite am 33f1** (Dateien per bind-mount, POST auf
`/wizard` mit allen Feldern der Seite): auf „Netzwerk“ LAN von Mesh auf Mesh +
Uplink, auf „Ports“ nur lan2 auf Client. Nach dem einen Reconfigure des Wizards
stand schon vor dem Reboot `iface_lan` = `lan1` (mesh, uplink) und
`iface_lan2` = `lan2` (client) in `/etc/config/gluon`; nach dem Reboot lan1 in
`br-wan` (Mesh zum ERX darüber), lan2 in `br-client`. Danach zurück auf den
Ausgangsstand. Im Normalbetrieb braucht der Test `mkdir -p
/var/gluon/setup-mode`, sonst wartet wizard-save-lock 50 s und zeigt die
Neustart-Seite, ohne zu speichern.

Falle beim Test: `/tmp` ist nach dem Reboot leer, die per bind-mount
eingehängten Dateien fehlen dann. Testketten deshalb mit `set -e` bzw. `&&`
verketten, sonst laufen Reconfigure und Reboot mit dem alten Stand weiter
(am 06.10. ein unnötiger Reboot).

Host-Test der Logik: `lua5.1 tests/apply_test.lua` (vierzehn Fälle: unverändert,
herauslösen, zurückholen, alle gleich, gemischt, Gruppenrolle zurück, portrole-
und legacy-migrate-Sektionen, swconfig, verwaister Port, VLAN, Hop-Penalty,
Rolle als String, nur geänderte Zeile, VLANs setzen und entfernen).

Geschichte
----------

Bis Version 1 zerlegte das Paket bei jedem `gluon-reconfigure` alle Gruppen
(`025-neanderfunk-port-roles`, `iface_port_*`); das ist entfallen, die Version
war in keinem Image.

Prüfungen von Version 1 (mit automatischem Zerlegen):

Am 10.09.2026 auf einem Xiaomi 4A Gigabit (mt7530, noch Gluon 2023.2, Kernel
5.15) mit Gluons echter Kette `020`, `021`, `025`, `110`, `210`, `230`,
`300-firewall-rules`, `300-gluon-client-bridge-network`, `330` als uci-Delta,
danach zurückgesetzt:

* `auto`: `iface_lan` wird in `iface_port_lan1`/`_lan2` zerlegt; weil mt7530 unter
  5.15 nicht isoliert, entstehen `mesh_lan1`/`mesh_lan2` mit eigenen MACs, beide
  in `wired_mesh`.
* `isolate`: unverändert Gluons Bridge mit `isolate`.
* `bridge`: eine Bridge, `isolate` entfernt.
* `lan2` auf `client`: `lan2` in `br-client`, `mesh_other` nur `lan1`.

Außerdem mit derselben Kette: VLAN 5 auf `lan1` als `client` landet in
`br-client`, VLAN 5 auf `lan2` als `mesh` bekommt bei `auto` eine eigene Bridge
`mesh_lan2_5` (weil `lan1`/`lan2` unter 5.15 nicht isolieren), alle Mesh-Bridges
in `wired_mesh`.

Die Seite ist per Nachbau geprüft (mt7530 unter 5.15 und 6.6, x86, WDR3600 mit
swconfig; VLANs anlegen und entfernen).

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 6 KB im squashfs (xz).
- **RAM dauerhaft:** nichts.
- **RAM kurzzeitig:** nur beim Start nach einem Update, im Config-Mode und bei Aufruf von `portrole`.

Lizenz
------

BSD-3-Clause, siehe `LICENSE`.
