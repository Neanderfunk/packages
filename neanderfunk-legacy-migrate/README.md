neanderfunk-legacy-migrate
==========================

Upgrade-Skripte für große Sprünge auf Gluon 2025.1 oder 2026.1, etwa wenn wir
die Knoten einer Community übernehmen, die noch auf 2014.4, 2015.1, 2016.2 oder
2017.1 steht. Eine Zwischenstufe braucht es für die Konfiguration nicht;
welche Geräte trotzdem einen eigenen Weg brauchen, steht unter
[Grenzen](#grenzen).
Gluon hat die alten Konfigurationsmigrationen über die Jahre entfernt. Ohne
sie kommt so ein Knoten zwar hoch, aber ohne WLAN (kein `band`), ohne Mesh auf
WAN/LAN, mit falschem VPN-Schalter und am fremden Autoupdater.

Dazu kommt auf x86 eine dauerhafte Bindung von LAN/WAN an die Netzwerkkarte
statt an `ethN`.

Das Paket landet in jedem Image. Bei Herkunft ab 2022.1 (unsere Flotte)
ändert es nichts außer der x86-Bindung (siehe Tests) und einer falsch
gespeicherten MAC auf dem TL-WR1043ND v4
([unten](#falsche-primary_mac-009-neanderfunk-legacy-mac)).

Größe im Image: siehe [Platzbedarf](#platzbedarf).

Ablauf beim Upgrade
-------------------

Gluon führt beim ersten Start nach einem Update (und bei jedem
`gluon-reconfigure`) alle Dateien in `/lib/gluon/upgrade/` in alphabetischer
Reihenfolge aus. Die Nummer vorne im Namen legt also fest, wann ein Skript
läuft: `020z-...` kommt nach Gluons `020-interfaces` und vor
`021-interface-roles`. So hängen sich die Skripte dieses Pakets zwischen
Gluons eigene:

| Skript | wann | was |
|---|---|---|
| `009-neanderfunk-legacy-mac` | nur TL-WR1043ND v4 mit falscher MAC | ersetzt eine gespeicherte `primary_mac` `00:00:00:...` durch die MAC aus dem Flash (unten) |
| `009-neanderfunk-legacy-primary-mac` | x86, einmal | fehlende `primary_mac` aus der alten Konfiguration, vor Gluons `010-primary-mac` |
| `010-primary-mac` | Gluon | setzt `primary_mac` (node_id), wenn sie fehlt |
| `015-neanderfunk-legacy-version` | einmal, nur Herkunft 2014.x | `gluon_version` aus `/lib/gluon/version/core`, sonst gilt der Knoten als neu (Hostname, WAN-proto) |
| `018z-neanderfunk-ifbind-anchor` | x86, einmal | alte Aufzählung nachbauen, WAN, LAN und weitere Karten an die Karte binden, nur bei Herkunft vor 2022.1 |
| `019-migrate-interface-order` | Gluon | tauscht LAN/WAN nach alter Treiber-Ladereihenfolge (ab 2022.1) |
| `019z-neanderfunk-ifbind-extra` | x86, einmal, nur Herkunft 2025.1 | weitere Karten mit eigener Rolle (`gluon.iface_eth2` ...) auf den neuen Namen derselben Karte |
| `020-interfaces` | Gluon | setzt `lan_ifname`/`wan_ifname` neu (x86: eth0/eth1) |
| `020a-neanderfunk-ifbind` | x86, **jedes Mal** | `lan_ifname`/`wan_ifname` und `gluon.iface_extra_*` auf die gebundenen Karten |
| `020z-neanderfunk-legacy-migrate` | einmal, nur alte Herkunft | Konfiguration migrieren (unten) |
| `021-interface-roles` | Gluon | legt fehlende `gluon.iface_*` mit Site-Vorgaben an |
| `030-system` | Gluon | Hostname nur bei Neuinstallation (deshalb `015`) |
| `990-neanderfunk-orphan-configs` | **jedes Mal** | verwaiste Konfigurationen löschen (unten) |

### Altkonfiguration (020z)

Läuft nur, wenn `gluon_version` noch eine Version vor 2022 nennt oder die
Konfiguration alte Merkmale hat (`hwmode` ohne `band`, `firewall.client`,
`fastd.mesh_vpn` ohne `gluon.mesh_vpn`). Danach steht der Vermerk
`/lib/gluon/core/sysconfig/neanderfunk_legacy_migrated` (alte Version), und das
Skript läuft nicht noch einmal.

0. `gluon-simple-tc` heißt seit 2016.2 `simple-tc`: umbenennen. Das läuft vor
   der Herkunftsprüfung, also auf jedem Knoten; ab 2016.2 fehlt die Datei, dann
   passiert nichts.
1. WLAN: `hwmode` → `band`. IBSS-Mesh (`ibss_radioX` bis 2019.1, bei 2015.1
   `mesh_radioX` mit `mode adhoc`) wird zu `mesh_radioX` und eingeschaltet, damit der Knoten
   die Rolle mesh bekommt.
2. Rollen aus `mesh_wan`/`mesh_lan` (`auto`/`disabled`), ausgehend von den
   Site-Vorgaben. Gluon 2014.x kennt noch kein `network.mesh_lan`; steht dann
   ein Ethernet-Port in der alten Client-Bridge (`client.ifname` als String
   `'eth0.1 bat0'`), ist LAN `client`. `mesh_lan` aus heißt bis 2021.1 immer: LAN steckt in der
   Client-Bridge, also Rolle `client`. Die alte Client-Bridge liest das
   Skript aus `network_gluon-old`: `11_network-migrate-bridges` (OpenWrt
   uci-defaults, läuft vor `zzz-gluon-upgrade`) hat `client.ifname` dort nach
   `device br-client`/`ports` verschoben. Bei 2014.4 bleiben die Ports dabei
   lesbar; bei 2015.1 stand danach nur `br-client` selbst als Port, dann
   entscheidet allein `mesh_lan`.
3. VPN: `gluon.mesh_vpn` aus `fastd`/`tunneldigger` `enabled` und dem
   Bandbreitenlimit aus `simple-tc` bzw. `limit_bw_down`.
4. `gluon-core` `preserve_channels` → `gluon.wireless`.
5. Koordinaten mit Leerzeichen trimmen.
6. Alte Zonen `firewall.client`, `firewall.local_node`, `dhcp.client` löschen,
   `sysctl.conf` mit `ip_forward=1` auf Vorgabe zurück.
7. Autoupdater: einen fremden `settings.branch` löschen (dann gilt der
   Site-Default) und alle Branch-Sektionen löschen, die unsere Site nicht kennt.
   Sektionen mit Namen aus unserer Site schreibt Gluons `500-autoupdater`
   ohnehin komplett neu, auch wenn der fremde Branch gleich heißt (etwa
   „stable“). Fremde Mirrors und Schlüssel bleiben also nicht hängen.
8. Fremde SSH-Schlüssel bleiben (`100-authorized-keys` hängt nur an). Das
   Skript meldet nur die Anzahl; entfernen ist eine Entscheidung der Betreiber.

### Falsche primary_mac (`009-neanderfunk-legacy-mac`)

Firmware von vor September 2017 las die MAC des TP-Link TL-WR1043ND v4 an einer
Stelle im Flash, an der sie nicht bei jedem Gerät liegt, und speicherte dann
`00:00:00:01:00:00`
([Gluon #1223](https://github.com/freifunk-gluon/gluon/issues/1223)). Gluon
behält `primary_mac` bei jedem Upgrade, der Fehler heilt also nicht von selbst,
und alle betroffenen Geräte haben dieselbe node_id.

Beginnt die gespeicherte MAC mit `00:00:00`, liest das Skript die richtige aus
der Partition `info` (Offset 0x8, dieselbe Stelle wie im DTS von OpenWrt). Ist
sie brauchbar, wird sie übernommen, sonst bleibt alles, wie es ist. Steht die
alte node_id im Hostnamen (`xx-000000010000`), wird sie dort ersetzt. Alles
Weitere leitet Gluon im selben Durchlauf neu ab: DUID, tunneldigger-UUID,
br-client und die MACs der Interfaces.

**Der Knoten bekommt dadurch eine neue node_id und neue IPv6-Adressen.** Auf der
Karte erscheint er als neuer Knoten, der alte Eintrag bleibt offline stehen.
Weitere Modelle: Zeile in der Tabelle `sources` ergänzen.

### x86: LAN/WAN an die Karte gebunden

Gluon setzt auf x86 bei jedem Reconfigure `lan=eth0`, `wan=eth1`, also nach
der Reihenfolge, in der die Treiber laden. Die ändert sich zwischen
Kernel-Versionen; im Feld sind LAN und WAN bei größeren Sprüngen mehrfach
getauscht worden.

Gebunden wird je Rolle an zwei Merkmale, gespeichert als `"<mac> <pci>"` in
`/lib/gluon/core/sysconfig/neanderfunk_bind_lan` und `neanderfunk_bind_wan`:

- die Hardware-MAC, nur lesbar, solange Gluon sie nicht überschrieben hat
  (`addr_assign_type` 0; beim Reconfigure nach einem Update ist sie noch echt),
- den PCI-Pfad, immer lesbar, aber nach Umstecken der Karte veraltet. Bei
  virtio ist es die PCI-Adresse über `virtioN`, denn N verschiebt sich mit
  jedem weiteren virtio-Gerät der VM (Version 4; ältere Einträge mit
  `virtioN` werden noch gefunden und beim nächsten Update ersetzt).

Gesucht wird erst nach MAC, dann nach PCI-Pfad. Sind die Karten nicht
eindeutig zu finden, bleibt es bei Gluons Zuordnung (Meldung „bound cards not
found, keeping“).

- **Herkunft vor 2022.1:** `018z` baut nach, welche Karte bei der alten
  Firmware eth0, eth1 ... hieß. OpenWrt 14.07 bis 19.07 (Gluon 2014.4 bis
  2021.1) zählen auf x86 so: erst fest eingebaute Treiber (virtio_net,
  vmxnet3, xen-netfront; auf geode zusätzlich 8139cp/8139too, natsemi,
  via-rhine), dann `/etc/modules-boot.d` (tg3), dann `/etc/modules.d`, nach
  Dateinamen sortiert (`20-natsemi` < `35-e1000` < `35-igb` < `35-ixgbe` <
  `3c59x` < `8139too` < ... < `pcnet32` < `r8169`), innerhalb eines Treibers
  nach PCI-Adresse. Quelle: `netdevices.mk` und `target/linux/x86/*/config-*`
  der fünf Versionen, die Regeln sind dort gleich. Aus der alten
  network-Konfiguration (`network_gluon-old`) kommt, wofür jede ethN benutzt
  wurde: WAN-Bridge, Mesh (`batadv`, `gluon_mesh`, `gluon_wired`, nur wenn an), Client-Bridge.
  Gebunden werden:
  - WAN: `wan_ifname`, gegengeprüft mit der alten WAN-Bridge,
  - LAN: `lan_ifname`, sonst die Mesh-Karte, sonst die Client-Karte, sonst die
    erste übrige,
  - jede weitere benutzte Karte als `gluon.iface_extra_<alter Name>` mit ihrer
    alten Rolle (client bzw. mesh) und `neanderfunk_bind`; `020a` führt deren
    Namen genauso nach wie LAN/WAN. Gluons `019` tauscht nur eth0/eth1.

  `019` wird dann übersprungen, damit nicht doppelt getauscht wird.

  **Widerspruch, dann nichts binden** (Vermerk
  `/lib/gluon/core/sysconfig/neanderfunk_bind_conflict` mit Grund, Meldung bei
  jedem Reconfigure): unbekannter Treiber; die alte Konfiguration nennt eine
  ethN, die es nicht mehr gibt (eine Karte fehlt, dann stimmt die alte
  Nummerierung nicht mehr); `wan_ifname` und alte WAN-Bridge passen nicht
  zusammen; `primary_mac` zeigt bei einer zweikartigen Erstinstallation auf
  die Karte, die wir für die alte eth1 halten. `020a` schreibt dann auch nicht
  den Stand nach board.json fest.
- **`primary_mac` fehlt** (Sicherungen aus 2014.4 haben sie nicht): Gluons
  `010` nähme die MAC des neuen eth0, die node_id wechselte. `009` nimmt
  vorher `network.client.macaddr` der alten Konfiguration, dort hat die alte
  Firmware bei jedem Upgrade `primary_mac` eingetragen (2014.4:
  `310-gluon-mesh-batman-adv-core-mesh`); sonst die MAC der alten eth0.
- **Herkunft 2025.1, weitere Karten:** Ab 2026.1 heißen die Karten nach
  Steckplatz (`enp0s5`). Gluons `020` übersetzt `eth2` in die dritte Karte der
  neuen Ladereihenfolge; 2026.1 lädt aber e1000 vor igb und pcnet32 vor r8169,
  2025.1 umgekehrt. Zwei solche Karten mit eigener Rolle tauschten dadurch
  Client und Mesh. `019z` läuft davor, baut die Reihenfolge von 2025.1 nach
  (abgelesen aus `/proc/modules`), prüft sie an den gebundenen LAN- und
  WAN-Karten und trägt die richtigen Namen ein, auch für VLANs (`eth4.8`).
  Geht die Prüfung nicht auf, bleibt es bei Gluons Zuordnung, mit Meldung im
  Syslog. Für Herkunft 2022.1 bis 2023.2 gibt es das nicht: Dort die Rollen ab
  der dritten Karte nach dem Update prüfen. LAN und WAN betrifft das nicht.
- **Herkunft ab 2022.1:** `019` entscheidet (es kennt die echte alte
  Ladereihenfolge), `020a` bindet danach den Stand.
- **Ohne Bindung** (Neuinstallation, mehr als zwei Karten) bindet `020a` den
  aktuellen Stand. Ab dann bleiben die Rollen bei ihrer Karte, auch wenn sich
  `ethN` später ändert.

`020a` läuft dauerhaft bei jedem Reconfigure auf jedem x86-Knoten.

### Falsche Bindung korrigieren

Am Knoten, danach `gluon-reconfigure` und Reboot. Rollen tauschen:

```sh
cd /lib/gluon/core/sysconfig
t=$(cat neanderfunk_bind_lan); cat neanderfunk_bind_wan > neanderfunk_bind_lan; echo "$t" > neanderfunk_bind_wan
```

Oder beide Dateien löschen. Dann bindet `020a` beim nächsten Reconfigure die
Zuordnung, die Gluon gerade gewählt hat. Nach einem Widerspruch
(`neanderfunk_bind_conflict`) erst LAN/WAN prüfen, dann die Datei löschen;
beim nächsten Reconfigure wird der dann gültige Stand gebunden.

### Verwaiste Konfigurationen (`990-neanderfunk-orphan-configs`)

Läuft bei jedem Upgrade auf jedem Knoten. Löscht `/etc/config/alfred`,
`luci`, `ucitrack`, `socat` und `keep_settings`, wenn das zugehörige Programm
nicht im Image ist (`/usr/sbin/alfred`, luci-base, `/usr/bin/socat`;
`keep_settings` ist ein Fremdpaket alter Communities). Solche Dateien schleppt
ein sysupgrade aus alten Firmwares mit, oder aus einem Image, das das Paket
noch hatte (Sackgasse: socat seit 04.10.2026 raus). Bewusst nicht:
`/etc/config/fastd` mit dem alten Schlüssel (Entscheidung 05.10.2026) und
`dhcp.local_client` (legt Gluon selbst an). Getestet in der Emulation mit einer
2014.4-Sicherung: alfred, luci, ucitrack gelöscht, fastd bleibt.

Manifeste für alte Knoten
-------------------------

Das Paket übernimmt die Konfiguration beim Sprung. Damit ein Altknoten den
Sprung überhaupt angeboten bekommt, muss er das Manifest lesen können und
darin seinen Modellnamen finden. Dafür gibt es die Werkzeuge in
[Neanderfunk/gluon-manifest-tools](https://github.com/Neanderfunk/gluon-manifest-tools)
(`manifest-altformat.sh`, `manifeste-zusammenfuehren.sh`, `manifest-pruefen.sh`,
für jede Gluon-Community nutzbar; dort auch die Formate je Gluon-Version und
der Weg für x86-Altknoten). Dieser Branch ist das Ziel für alle Geräte, die
Gluon 2025.1 unterstützt; 4/32-Geräte gehen in die Sackgasse (Branch
`v2021.1.x`), ein zusammengeführtes Manifest bietet jedem Modell die passende
Linie an.

Welche Zeilen ein Knoten liest:

| Firmware des Knotens | liest im Manifest |
|---|---|
| Gluon bis 2016.2.3 | `<modell> <version> <sha512> <datei>` (4 Felder), die letzte passende Zeile |
| Gluon 2016.2.4 bis 2017.1 | `<modell> <version> <sha256> <datei>` (4 Felder, 64 Zeichen Prüfsumme) |
| Gluon 2018.1 bis heute | `<modell> <version> <sha256> <größe> <datei>` (5 Felder); Gluon ab 2021.1 erzeugt nur noch diese |

Die Unterschriften decken alles vor `---` ab, egal welches Format.
`manifest-altformat.sh` bzw. `manifeste-zusammenfuehren.sh` schreiben zu
jeder 5-Feld-Zeile die beiden 4-Feld-Zeilen, und für alte Modellnamen (z. B.
`tp-link-tl-wr1043n-nd-v2` aus der ar71xx-Zeit, `x86-kvm`, `x86-virtualbox`)
dieselben Zeilen mit dem alten Namen. Die Zuordnung alt -> neu steht als
Tabelle in den Skripten, eigene Ergänzungen per `-a`.

Ubiquiti AirMax XW: Gluon hat die Aliase der alten ar71xx-Namen beim
AirMax-Ausbau entfernt (Gefahr eines schreibgeschützten Flash) und nicht
zurückgeholt. Die Werkzeuge führen sie wieder (`ubiquiti-loco-m-xw`,
`ubiquiti-nanostation-loco-m2/m5-xw` -> `ubiquiti-nanostation-loco-m-xw`,
`ubiquiti-nanostation-m2/m5-xw` -> `ubiquiti-nanostation-m-xw`): Ein Knoten,
der schon Gluon fährt, hat beschreibbaren Flash, und eine NanoStation XW in
der Domain Radevormwald (48_rdvw) ist per handgemachtem Manifest aus der
Sackgasse nach 2023.1.5 gesprungen und
ohne Eingriff wieder online gekommen (Entscheidung 05.10.2026).

Ohne Weg per Autoupdater (bewusst nicht im Manifest, von Hand umstellen):

- **CPE210/220/510/520 v1:** Das sysupgrade von Gluon 2016.2 lehnt das
  ath79-Image ab, nachdem der Autoupdater das Netz schon gestoppt hat; der
  Knoten bliebe bis zum Stromreset offline. Nur die 5-Feld-Zeile.
- **x86 mit Gluon 2014.x:** `get_image_name()` liefert dort auf x86 `nil`, der
  Autoupdater bricht ab ("doesn't support this hardware model").
- **Xen-Gäste (`x86-xen`, bis Gluon 2016.2):** Das Ziel gibt es seit 2017.1
  nicht mehr; ein heutiges x86-Image bootet dort vermutlich nicht
  (paravirtualisiert gegen GRUB). Ungetestet, daher kein Alias.
- **Netgear WNDR3700 v4:** Upgrade-Pfad nie gegangen (Kernelpartition
  gewachsen, Gluon e1437781).
- **x86 mit Gluon bis 2021.1 braucht das MBR-Image.** Die heutigen x86-Images
  (EFI, Bootpartition FAT) verlieren beim sysupgrade aus OpenWrt bis 19.07
  die ganze Konfiguration (Gluon #2967). Die Werkzeuge lenken die alten
  Zeilen auf `...-mbr-sysupgrade.img.gz`, wenn es im Image-Verzeichnis liegt
  (`-x`).

Offen: ob der Autoupdater sehr alter Firmwares (ecdsautils 0.3.x) heutige
Signaturen annimmt, ist noch nicht im Labor geprüft.

Grenzen
-------

- **Geräte mit `compat_version` ab 1.1, Herkunft bis Gluon 2021.1:** Das alte
  sysupgrade (OpenWrt 19.07) kennt die Angabe nicht und lehnt das Image ab
  („Device ... not supported by this image“). Grund für die Angabe ist meist der
  Wechsel von swconfig auf DSA. Betroffen sind alle ipq40xx-Geräte (GL.iNet
  GL-B1300, FRITZ!Box 4040 und 7530, Aruba AP-303 ...), viele mt7621 (Xiaomi Mi
  Router 4A Gigabit, Netgear R6220 ...), FRITZ!Box 7360 SL und 7362 SL und
  TL-WDR4900 v1. Was ein Image verlangt, steht in seinen Metadaten. Per
  Autoupdater gehört so ein Sprung nicht ins Manifest: Er stoppt nach dem
  Quelltext das Netz, bevor sysupgrade ablehnt, und der Knoten bliebe bis zum
  Neustart offline. Von Hand geht es nur erzwungen (`sysupgrade -F`), aus
  2021.1 nicht getestet. Ab 2022.1 übergeht Gluons Autoupdater die Angabe.
- CPE210/510 v1 und EdgeRouter X scheitern schon vorher am alten sysupgrade
  bzw. am Flash-Layout. Das gehört in die Manifest-Auswahl, nicht in dieses
  Paket.
- IBSS-Mesh: Nach der Migration meshen die Knoten per 802.11s. Zu Nachbarn,
  die noch nicht migriert sind, geht das WLAN-Mesh verloren, bis sie
  nachziehen.
- x86 mit Herkunft vor 2022.1: Die Rekonstruktion setzt voraus, dass dieselben
  Karten drinstecken wie unter der alten Firmware. Wurde eine Karte getauscht
  (anderer Treiber), stimmt die alte Reihenfolge nicht; fehlt eine, greift der
  Widerspruch.
- Ein manuelles `gluon-reconfigure` im laufenden Betrieb sieht die echten MACs
  nicht (Gluon hat sie überschrieben); haben sich dann auch die PCI-Plätze
  geändert, meldet `020a` "bound cards not found, keeping" und lässt alles,
  wie es ist. Beim Reconfigure nach einem Update sind die MACs echt.
- **Echtes sysupgrade von Gluon bis 2021.1 auf die heutigen x86-Images
  verliert die ganze Konfiguration**: OpenWrt bis 19.07 mountet Partition 1
  fest als ext4, die Images sind seit der EFI-Umstellung `-squashfs-combined-efi`
  mit FAT (Gluon #2967). Deshalb gibt es bei uns für x86-generic, -legacy und -64
  zusätzlich ein MBR-Image mit ext4-Boot (`other/...-mbr-sysupgrade.img.gz`,
  gluon-patches-hardware `a50d4b3`), und die Manifest-Werkzeuge lenken alte
  Knoten darauf (x86-generic auf x86-legacy). Getestet, siehe unten.
- **x86 bis Gluon 2016.2.5** (Bootpartition 4 MB): Auch das MBR-Image hilft
  nicht, das alte sysupgrade liest die Partitionstabelle nicht neu ein, die
  Konfiguration geht verloren (Gluon #1010, behoben in 2016.2.6). Weg nur von
  Hand oder über 2016.2.6+ als Zwischenstufe; Sprungmatrix in
  gluon-manifest-tools `docs/x86-altknoten.md`.
- Tauscht Gluons `019` auf x86, tauscht es die Rollen, nicht die Namen: Die
  Uplink-Karte heißt danach `/lan`, die Client-Karte `/wan`. Uplink und Client
  bleiben an der richtigen Karte, das ist so gewollt.

Gluon 2026.1
------------

Von 2025.1 auf 2026.1 hat Gluon keine Migration entfernt (Upgrade-Skripte
verglichen, v2025.1.3-11 mit v2026.1-8). Der Helfer hat also dieselben Lücken zu füllen wie bei 2025.1. Was
seit 2022.1 wegfiel, betraf nur ältere Herkunft: `band`, die Port-Rollen und
`gluon.mesh_vpn` legt schon 2022.1 an. Bei Herkunft ab 2022.1 muss `020z`
deshalb nichts tun.

Die Release Notes von Gluon nennen v2023.2 als Untergrenze. Das ist, was Gluon
unterstützt, keine technische Sperre; direkte Sprünge siehe
[Geprüft](#geprüft).

Auf x86 ergänzt das Paket Gluons neue Skripte (PR #3832):

- Gluon benennt die Karten in `001-reset-uci` um (PCI `enpXsY`, USB mit
  echter MAC `enx<6 Hex>`). `020-interfaces` behält die Rollen nur, wenn die
  bisherigen Namen schon stabil sind (`keep_roles`). Beim ersten Sprung auf
  2026 stehen in sysconfig noch `ethN`; dort greift nur Gluons Standard
  (erste Karte LAN, zweite WAN nach Registrierreihenfolge).
- `020a` läuft danach, findet die gebundenen Karten an der MAC und setzt ihre
  neuen Namen. Ab dem nächsten Reconfigure behält `keep_roles` sie, beide
  kommen auf dasselbe. Hat sich die Treiberreihenfolge beim Sprung geändert,
  hält nur `020a` die Rollen auf ihren Karten.
- Herkunft 2025.1: Gluons `019-migrate-interface-order` ist schon gelaufen
  (`migrated_interface_order` bleibt in sysconfig) und tut nichts.
  Herkunft 2022.1 bis 2023.2: `019` tauscht bei Bedarf die Rollen, `020a`
  bindet den getauschten Stand. Herkunft vor 2022.1 (bei Gluon offiziell
  nicht unterstützt, etwa 2019.1): `019` steigt ohne `gluon.iface_*`-Rollen
  aus, `018z` baut die alte Aufzählung nach und setzt
  `migrated_interface_order` selbst; Gluon allein hätte nur den Standard.
- Die Umbenennung stört nicht: Gebunden und gesucht wird an MAC, Treiber und
  Gerätepfad (bei USB der Port), nie am Interface-Namen.
- Gemeinsame Grenzen: USB-Adapter mit gleicher MAC benennt Gluon nicht um,
  `020a` findet dann für LAN und WAN dieselbe Karte und lässt Gluons
  Zuordnung stehen. Bei Zufalls-MAC hält nur der Port. VLAN-Abschnitte wie
  `eth0.8` zieht `020-interfaces` nach Registrierreihenfolge nach, nicht nach
  Karte; das fasst `020a` nicht an.
- Voraussetzung für Altknoten bis 2021.1 bleibt das MBR-Image mit ext4-Boot
  (siehe Grenzen, Gluon #2967). Gluon selbst baut für x86 weiter nur
  `-squashfs-combined-efi`, wir legen das MBR-Image auch zu 2026.1 dazu.

Geprüft
-------

### Direkt auf 2026.1

Ziel 26122905sta (Gluon v2026.1-8), Paketversion 6, 30.12.2026. Auf jedem alten
System waren Hostname, Kontakt, Koordinaten, VPN mit Limit 3000/200 und Mesh auf
WAN gesetzt; nach dem Sprung läuft der Knoten im Normalbetrieb, und alle Werte
sind da.

| Herkunft | wie | geprüft |
|---|---|---|
| 2014.4 (ffsb, WDR3600) | Emulation | dazu: LAN bleibt client, IBSS wird 802.11s, fremder Autoupdater-Branch weg |
| 2017.1.7 (ffac, WDR3600) | Emulation | dazu: `ibss_radioX` wird `mesh_radioX`, Kanäle bleiben |
| 2020.2.2 (12_dusuk, Archer C7 v2) | Emulation | dazu: Domain erkannt, LAN bleibt mesh, Kanäle 1 und 36 bleiben |
| 2021.1.2 (21_dias, WDR3600) | Emulation | dazu: Domain erkannt, LAN von mesh auf client umgestellt bleibt client |
| 2022.1.4 (ffmk, x86-64) | echtes sysupgrade, EFI-Image, QEMU mit e1000 und igb | dazu: `primary_mac` bleibt, `020z` läuft wie erwartet nicht, Rollen trotz gedrehter Treiberreihenfolge an der richtigen Karte, auch nach `gluon-reconfigure` |

„Emulation“ heißt: QEMU malta-be mit dem Rootfs der echten Images, Sicherung per
`sysupgrade -b` vom alten System, eingespielt wie nach einem sysupgrade. Geprüft
ist damit die Konfiguration, nicht das Schreiben auf den Flash und nicht der
Betrieb im Mesh. Die Knoten fremder Communitys (2014.4, 2017.1.7, 2022.1.4)
landen in der Standard-Domain, die richtige stellt man danach ein.

Ob ein altes System das Image annimmt, geprüft mit `fwtool_check_image` von
2021.1.2 und ganzen Images: GL-B1300 und Xiaomi Mi Router 4A Gigabit werden
abgelehnt (`compat_version` 1.1), Netgear R6120 (1.0) wird angenommen.

`009-neanderfunk-legacy-mac` (Paketversion 7, 31.12.2026), auf einem echten
TL-WR1043ND v2 mit 26122905sta. Für den Test war das Modell mit seiner eigenen
Flash-Stelle (`u-boot 0x1fc00`) in der Tabelle ergänzt:

- `primary_mac` auf `00:00:00:02:00:00` gesetzt, `gluon-reconfigure`, Neustart:
  Die falsche MAC steht danach auch in DUID, tunneldigger-UUID, br-client und
  den IPv6-Adressen.
- Mit dem Skript, `gluon-reconfigure`, Neustart: richtige MAC, node_id im
  Hostnamen ersetzt. `/etc/config` und sysconfig sind danach Zeile für Zeile
  wie vor dem Test, 802.11s-Mesh und Mesh auf LAN laufen.
- Zweiter Lauf des Skripts und `gluon-reconfigure` ohne das Skript ändern
  nichts.

Dazu zehn Fälle in der Emulation, u. a. anderes Modell, richtige MAC
gespeichert, keine brauchbare MAC im Flash. Die Stelle `info 0x8` ist auf einem
echten v4 nur gelesen und stimmt dort mit der gespeicherten MAC überein. Ein
v4 mit dem Fehler stand für den Test nicht bereit.

Nicht geprüft auf 2026.1: Herkunft 2023.1 und 2023.2 mit einem direkten Sprung
(aus dem Code keine Lücke), das x86-MBR-Image mit Herkunft 2021.1 (Aufteilung
und ext4-Boot sind wie bei 2025.1, dort bestanden) und echte Router-Hardware.

### Auf 2025.1

Emulation (QEMU malta-be, Gluon-Rootfs aus dem WDR3600-Image von Build
26100423bro mit RAM-Overlay), Sicherungen echter Altknoten (05.10.2026):

- 2014.4 (ffsb, 1043 v1, kein `gluon_version`, LAN `eth0.1` in `client.ifname`):
  `gluon_version` v2014.4 erkannt, Hostname bleibt, LAN `client` und in der
  Client-Bridge; vorher Hostname auf Vorgabe und LAN `mesh`.
- 2017.1.7 (ffac) und 2020.2.2 (12_dusuk): Rollen wie mit Paketversion 1.


QEMU x86-64, Ziel 26100423bro, echte Sicherung eines 2014.4-Knotens
(v2014.4-57-g8f853aa, `primary_mac` fehlt; alt eth0 e1000 WAN, eth1 igb
Mesh-LAN, eth2 pcnet in der Client-Bridge), Übergabe per `sysupgrade.tgz` auf
der Boot-Partition, neue Skripte im Archiv (05.10.2026):

- 3 Karten (neu: igb eth0, e1000 eth1, pcnet eth2): WAN e1000, LAN igb mesh,
  `iface_extra_eth2` pcnet client in br-client, `primary_mac` = pcnet aus
  `client.macaddr` (alte node_id); `gluon-reconfigure` danach
  unverändert.
- 2 Karten (pcnet, e1000; alte Konfiguration ohne eth2): WAN e1000, LAN pcnet
  mesh. Vorher landete WAN auf der alten Mesh-Karte.
- Konfiguration mit 3 Karten auf 2 Karten: Widerspruch "old config uses eth2,
  only 2 cards now", nichts gebunden.
- sysupgrade mit danach umgesteckten Karten (andere PCI-Plätze): LAN, WAN und
  die dritte Karte per MAC wiedergefunden, PCI-Pfade nachgetragen.

Ende-zu-Ende auf x86 mit echtem sysupgrade, QEMU mit KVM, drei Karten
(e1000, igb, pcnet), 05./06.10.2026:

- 2014.4 -> 2025.1-MBR: Konfiguration weg (Bootpartition 4 MB, oben).
  Danach MBR -> EFI (wie beim nächsten Release): "Partition layout has
  changed", Konfiguration erhalten, bootet im BIOS-Modus.
- Echte 2021.1-Images (24100612bro), eingerichteter Knoten (Hostname, Kontakt,
  Koordinaten, VPN mit Limit 3000/200, e1000 LAN-Mesh, igb WAN, pcnet in der
  Client-Bridge), Ziel 26100600bro:
  - x86-64 -> x86-64-MBR: alles erhalten, Rollen trotz gedrehter Aufzählung
    (igb jetzt eth0) an der richtigen Karte, pcnet als `iface_extra_eth2`
    client, `primary_mac` und node_id bleiben.
  - x86-generic -> x86-legacy-MBR (der Weg der Manifest-Werkzeuge): ebenso.
  - x86-64 -> EFI-Image: `mount: mounting /dev/sda1 on /mnt failed: Invalid
    argument`, Konfiguration weg (Gegenprobe).
- 2014.4 von Hand auf 2021.1 (Sackgasse) und weiter auf 2025.1-x86-legacy-MBR:
  alles erhalten. Die node_id wechselt dabei, weil 2021.1 `primary_mac` von
  eth0 nimmt (dort fehlt `009`); x86 geht im Feld nicht über die Sackgasse.

Auf echter Router-Hardware nicht getestet; die Emulation reicht (Entscheidung
06.10.2026).

Frühere Tests, QEMU x86-64, Ziel 26100312bro, Altkonfigurationen echter Knoten
(x86-Bindung damals noch mit `primary_mac` als Anker):

- 2017.1.8: Rollen, `band`, VPN/Limit, `preserve_channels`, Zonen,
  `sysctl.conf`, Autoupdater; x86-Bindung bei gedrehter Kartenreihenfolge
  (WAN bleibt an der Karte), zweites Update mit erneut gedrehter Reihenfolge
  und veralteten PCI-Pfaden (MAC gewinnt).
- 2015.1.2: Mesh auf WAN, LAN client (eth0 in br-client), IBSS → mesh,
  `simple-tc` umbenannt mit Limit 8000/500, VPN, Koordinaten, Zonen,
  Autoupdater.
- 2023.2.6 Feldstand (igb + e1000, VPN mit Limit, WAN uplink+mesh, LAN mesh):
  mit und ohne Paket dasselbe Ergebnis; kein Legacy-Vermerk, nur die
  Bindungsdateien kommen dazu.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 4 KB im squashfs (xz).
- **RAM dauerhaft:** nichts.
- **RAM kurzzeitig:** nur beim Start nach einem Update (Upgrade-Skripte).

Lizenz
------

BSD-3-Clause, siehe `LICENSE`.
