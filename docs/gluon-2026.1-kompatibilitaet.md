# Neanderfunk-Pakete gegen Gluon 2026.1

Prüfung am Quelltext vom 25.12.2026: Gluon 2025.1 (`ac283dfb`) gegen
`v2026.1` (`02a62062`), dazu OpenWrt 24.10 gegen 25.12. Was nur am Gerät zu klären
ist, steht am Ende.

Seit dem ersten Probebau (26122502bro) auch in x86-VMs geprüft, siehe
„Geprüft am Image“.

Grundlage: OpenWrt 25.12, Kernel 6.12, GCC 14, apk statt opkg.

## Geändert

- **Setup-Mode:** Gluon legt die Skripte jetzt unter
  `/lib/gluon/setup-mode/init.d/` ab, `rc.d/` enthält nur noch Symlinks.
  `neanderfunk-setup-wifi` und `neanderfunk-setup-mode` machen es genauso.
  Die procd-Dienste heißen dadurch ohne `S21` und dergleichen. Die
  Rücksicht auf den alten Firmware-Patch mit eigenem Setup-WLAN ist raus, in
  einem 2026.1-Image gibt es ihn nicht.
- **Paketversionen:** apk lehnt `v2018.1` ab (`neanderfunk-migrate-updatebranch`),
  jetzt `2018.1`. Alle anderen Versionen sind gültig.
- **`nodestatus`, maximale Sendeleistung:** `iwinfo` ist jetzt ein
  ucode-Skript und schreibt bei `txpowerlist` „dbm“ statt „dBm“. Beides wird
  erkannt. Die übrigen ausgelesenen Zeilen (ESSID, Channel, HT Mode,
  Tx-Power, Mode) sind gleich geblieben.
- **`nodestatus` auf x86:** LAN und WAN kommen aus sysconfig statt aus
  `board.json`. Dort stehen nur die erste und zweite Karte nach
  Registrierung, Gluon und `neanderfunk-legacy-migrate` halten die Rollen
  aber an der Karte fest.
- **`neanderfunk-banner`, Sicherung der OpenWrt-Originale:** Der Image-Bau mit
  apk führt nur `post-install`-Skripte aus, kein `preinst`. In den Images bis
  26122515bro fehlen deshalb `/etc/profile.openwrt` und `banner.openwrt`, und
  damit beim Login `ENV=/etc/shinit`, `/etc/profile.d` und die
  Failsafe-Erkennung. Die Sicherung steht jetzt im `postinst`, seit
  neanderfunk-banner 6 nur noch für das Profil. OpenWrts
  Tabelle „opkg/apk“ bei jedem Login ist über
  `/etc/profile.d/apk-cheatsheet.hush` abgeschaltet. **Neue Pakete: nichts in
  ein `preinst` legen, was im Image gebraucht wird.**

## Geprüft, passt ohne Änderung

- **x86-Namen `enpXsY`/`enxXXXXXX`:** `neanderfunk-legacy-migrate` bindet an
  MAC und Gerätepfad, nicht an den Namen (siehe dessen README).
  `neanderfunk-port-roles` und `portrole` nehmen jeden Portnamen. Eine
  vorhandene Sektion behält ihren Namen: `gluon.iface_eth2` heißt weiter so,
  zeigt aber auf `enp3s0`, und `portrole eth2 <rolle>` gilt weiter. Beim
  Sprung von 2025.1 konnten zwei weitere Karten ihre Rollen tauschen (siehe
  „Regressionstest in x86-VMs“).
- **6 GHz:** Gluon kennt jetzt `wifi6` und `band_6g`. Kanal und Breite von
  6-GHz-Radios lassen unsere Pakete, wie Gluon sie setzt.
  `channel`, `portrole ... hp` und die Client-Zahl in `nodestatus` kennen
  weiter nur 2.4 und 5 GHz.
- **`batadv_hop_penalty`:** Für WLAN setzt sie jetzt
  `305-gluon-mesh-batman-adv-hop-penalty`; für Kabel weiter `210`, das
  `230-neanderfunk-port-roles` ausliest.
- **`/etc/config/gluon`** liegt nicht mehr im Image, `001-reset-uci` legt sie
  an, bevor eines unserer Skripte sie braucht.
- **hostapd:** Die Dateien heißen weiter `/var/run/hostapd-phyN.conf`.
- **Hotplug:** procd reicht bei `ubus call hotplug.*` nur noch bekannte
  Variablen durch; unsere ntp-Skripte brauchen nur `ACTION`.
- **C-Code** (respondd, nodeplacer, ddhcpd, node-whisperer samt Patches):
  übersetzt mit GCC 14.3 aus dem OpenWrt-SDK 25.12.4 ohne Fehler. Gelinkt
  wurde nicht.
- **Dateikonflikte:** keine, außer mit den Originalen, zu denen die Forks
  ohnehin `CONFLICTS` setzen, und dem abgewählten Gluon-Theme.

## Geprüft am Image (26122502bro, x86-64 in QEMU, 25.12.2026)

Drei Karten (e1000, virtio, e1000), sysupgrade von 26122313sta:

- Aus `eth0`/`eth1`/`eth2` werden `enp0s5`/`enp0s8`/`enp0s16`. LAN, WAN und
  die dritte Karte (`iface_eth2`, Rolle client) bleiben an ihrer Karte, auch
  wenn LAN und WAN vorher von Hand getauscht waren. `primary_mac` bleibt.
- Setup-Mode: alle Dienste laufen aus `init.d/`, die Seite kommt, das Ende
  nach 24 h ist scharf. Ohne Funk, also ohne Setup-WLAN.
- Die Meldung `Usage: /sbin/wifi` beim Start des Setup-Modes kommt von Gluon
  (`wifi reload_legacy` gibt es in 25.12 nicht mehr) und stört nicht.
- Gefunden und behoben: `neanderfunk-legacy-migrate` merkte sich
  virtio-Karten als `virtioN`. N verschiebt sich mit jedem weiteren
  virtio-Gerät, jetzt gilt die PCI-Adresse.

- Im Netz der Test-Domain: Mesh-VPN, batman, ddhcpd, respondd, Statusseite im
  Browser und `apk add` in Ordnung. Alle Seiten des Config-Mode kommen ohne
  Fehler, der Assistent speichert (Name, Domain, Kontakt, Portrolle).

- Zurück auf 26122313sta per sysupgrade: Name, Domain, LAN und WAN bleiben.
  Weitere Karten verlieren ihre Rolle, weil 2025.1 den neuen Namen
  (`enp0s16`) nicht kennt; dort `portrole eth2 <rolle>` neu setzen.

## Geprüft am Gerät (26122515bro, Genexis Pulse EX400, 26.12.2026)

Upgrade per Autoupdater von 26122313sta, Mesh über Kabel, 2.4 und 5 GHz,
ohne WAN und ohne Clients.

- **Einstellungen:** Name, Domain, Schlüssel, MACs, Funkkanäle und Portrollen
  bleiben. In uci kommen `network.globals.dhcp_default_duid` und
  `system.zonename` dazu, `hop_penalty='0'` an den WLAN-Mesh-Interfaces fällt
  weg, wirksam bleibt 0.
- **Mesh:** nach 12 Minuten TQ 249 bis 255 zu allen Nachbarn, wie vorher.
- **WLAN-Überwachung (`check_hostapd.sh`):** Alle ausgelesenen Werte (ubus-Objekte,
  `wifi status`, `iwinfo`) sind mit den ucode-Skripten vorhanden. Der
  Fehlerfall ist nicht ausgelöst worden.
- **Log-Muster der Hotfix-Checks (27.12.2026):** gegen den Quelltext von Kernel
  6.12, hostapd und ath10k abgeglichen. Unverändert: `Kernel bug` (MIPS),
  `alloc of size … failed`, `page allocation failure`, `rx ring became
  corrupted`, `NETDEV WATCHDOG`, `warm reset failed`, `Failed to check if DFS is
  required`. Geändert: `iwinfo` schreibt ohne Kanal `Channel: 0 (unknown GHz)`
  statt `Channel: unknown (unknown)`, der Check kennt jetzt beides. Ergänzt: ath10k
  gibt nach vier Fehlschlägen auf (`will shutdown driver`), das gilt schon für
  2025.1. Gegen Kernel 5.15 und ath10k aus 6.1 (Stand 2023.2) fehlt genau eine
  Meldung, `already restarting`.
- **Ausgewertete Befehlsausgaben (27.12.2026):** `batctl`, `ip`, `iw`, `brctl`,
  `swconfig`, `ebtables-tiny`, `netstat`, `df`, `nslookup`, `uci`, `ubus` auf
  2025.1 (1043v2) und 2026.1 (FRITZ!Box 4040, EX400, Archer C7 v5) verglichen
  und die Auswertungen aus domainhelper, hotfix, linkcheck, ssid-changer,
  Statusseite und `nodestatus` dort laufen lassen. Die Formate weichen ab (`ip
  route get` mit `uid` und zweiter Zeile, `ip addr` mit `proto`, hostapd
  zusätzlich als `ujail`), keine Auswertung stört sich daran. Nicht
  ausgelöst: die Fehlerfälle der Checks.
- **RAM:** 148 von 242 MB frei. Keine Kernel- oder Lua-Fehler.
- **2.4 GHz (mt7603):** nach dem Start 20 statt 21 dBm bei gleicher Obergrenze.
  Ursache ist der Ländercode, siehe „Ländercode wird beim Start nicht
  gesetzt“.
- **linkcheck, `bsses` auf mt7615:** immer 0, weil der Treiber
  `scan lowpri` nicht kennt (`Not supported`). Laut Quelltext schon unter
  2025.1 so. Folge: Die Prüfung ist auf diesem Radio wirkungslos, löst aber
  auch nichts aus.
- **Offline-SSID (`ssid-changer`):** in Ordnung. Dem Knoten wurde zur Laufzeit
  „kein Gateway“ vorgegeben, der Rest lief über den normalen Minutentakt.
  Nach vier Minuten ohne Gateway tragen beide Bänder die Offline-SSID, von
  einem Nachbarknoten aus empfangen; „Freifunk verschluesselt“ ist so lange
  aus. Die Prüfskripte griffen in dieser Zeit nicht ein. Mit Gateway stehen
  bei der nächsten Minutenprüfung wieder alle vier SSIDs. Die
  Mesh-Verbindungen blieben beim Umschalten in beiden Richtungen bestehen, in
  uci bleibt nichts zurück.

## Geprüft am Gerät (26122515bro, Mercusys MR80X v2, 26.12.2026)

Upgrade per Autoupdater von 26122313sta, Mesh über Kabel, 2.4 und 5 GHz,
ohne WAN und ohne Clients.

- **Nach dem Upgrade fehlen 5 GHz und das Mesh auf 2.4 GHz.** Der Pfad des
  5-GHz-Funkchips heißt jetzt `platform/soc@0/b00a040.wifi` statt `….wifi1`.
  OpenWrts `05-wifi-migrate` stellt das um, führt dieses Gerät aber nicht in
  seiner Liste. `radio1` zeigt danach ins Leere, ein `radio2` mit
  OpenWrt-Vorgaben kommt dazu, und `network.mesh_radio0` und `mesh_radio1`
  fehlen. Vermutlich bricht Gluons `200-wireless` an `radio1` ab.
- **Abhilfe:** Zeile `mercusys,mr80x-v2|\` im ersten Zweig von
  `target/linux/qualcommax/ipq50xx/base-files/etc/hotplug.d/ieee80211/05-wifi-migrate`.
  Am Gerät mit wiederhergestelltem alten Pfad geprüft: beide Funkteile, alle
  vier APs und das Mesh auf beiden Bändern sind da, der Kanal bleibt. Der Patch gehört ins
  Hardware-Repo, nicht in diesen Feed. Bis er im Image ist, den MR80X v2 nicht
  auf 2026.1 heben.
  In 26122603bro ist der Patch enthalten. Damit läuft das Upgrade von
  26122313sta durch: Pfad umgestellt, kein `radio2`, Kanäle gleich, Mesh auf
  beiden Bändern.
- **Für andere Geräte aus eigenen Patches:** vor dem Upgrade prüfen, ob sich
  der Pfad unter `/sys/class/ieee80211/` geändert hat. OpenWrt pflegt diese
  Listen nur für seine eigenen Geräte.

## Alle Geräte: was sich von 2025.1 auf 2026.1 ändert (26.12.2026)

Verglichen aus den Quellen und den Metadaten der Images 26122313sta und
26122515bro, für alle 374 Boards, die Gluon oder unsere Patches kennen. Am
Gerät geprüft: siehe „Upgrade auf weiteren Geräten“.

- **Funkpfade:** Ohne Umstellung bleibt nur der MR80X v2 (siehe oben). Auf
  ipq40xx, ipq806x und ipq807x heißt der Knoten jetzt `pcie@` statt `pci@`;
  das stellt `05-wifi-migrate` dort für alle Boards um.
- **`compat_version`:** Alle 398 Images, die es in beiden Bauten gibt und die
  Metadaten tragen, haben denselben Wert, außer dem Banana Pi BPI-R3 (1.2
  auf 1.3, erster SFP-Port heißt `sfp1`). Ob ein einzelner Knoten noch einen
  älteren Wert trägt, steht nur auf ihm selbst (`system.@system[0].compat_version`).
- **Gerätename:** Kein Image verliert einen Namen, unter dem sich ein Gerät
  mit 2025.1 meldet.
- **Archer C7 v2, Archer C5 v1, TL-WR1043ND v2/v3, NBG6616, NBG6716,
  DAP-2695, LibreRouter:** Der Switch hat je Rolle einen eigenen CPU-Port.
  OpenWrt nutzt ihn jetzt ohne VLAN-Tag, LAN und WAN heißen `eth1` und `eth0`
  statt `eth1.1` und `eth0.2`. Gluon baut die Netzkonfiguration samt Switch
  beim Upgrade neu, `/lan` und `/wan` zeigen danach auf die neuen Namen. Eine
  Sektion, die `eth1.1` oder `eth0.2` ausdrücklich nennt (von Hand oder mit
  `portrole eth1.1 …` angelegt), zeigt danach ins Leere.
  `nodestatus` und die Seite „Ports“ erkannten den Switch nur am VLAN-Namen;
  behoben in `neanderfunk-banner` und `neanderfunk-port-roles`. Gluon selbst
  ist nicht betroffen, und `swconfig` ist im Image. Am TL-WR1043ND v2 lief die
  neue Switch-Belegung mit 2025.1 zur Laufzeit, samt Mesh über Kabel an `eth1`;
  WAN war ohne Kabel. Das Upgrade ist am TL-WR1043ND v2 geprüft (siehe unten),
  auf den anderen Geräten noch nicht.
- **DSA für diese Geräte:** OpenWrt hatte den Archer C7 v1/v2 am 18.09.2026 in
  `main` auf DSA umgestellt (openwrt#24011) und am 22.09. zurückgenommen
  (openwrt#25308): Bootschleife, ausfallende Ports am QCA8327 und deutlich
  langsameres Routing. 25.12 blieb bei swconfig.
- **Netgear Orbi RBS40, RBS50 und SRS60:** Alle Ports gelten jetzt als LAN, es gibt
  keinen WAN-Port mehr. Gluon behandelt das Gerät dann wie eines mit nur einer
  Portgruppe.

## Geprüft am Gerät (26122603bro, TP-Link TL-WR1043ND v2, 26.12.2026)

Upgrade von 26122313sta (2025.1) per Autoupdater, 64 MB RAM.

- LAN und WAN heißen danach `eth1` und `eth0`, der Switch hat VLAN 1 mit
  `0 1 2 3 4` und VLAN 2 mit `5 6`. `/lan` und `/wan` samt Rollen stimmen.
- Mesh über Kabel an `eth1` (20 von 20 batctl-Pings) und über 2.4 GHz.
- `nodestatus` zeigt die Switch-Ports richtig und warnt nicht fälschlich. Die
  Bibliothek hinter der Seite „Ports“ erkennt beide als Switch-Anschlüsse;
  die Seite selbst wurde nicht im Setup-Mode aufgerufen.
- RAM: rund 9 MB verfügbar, wenige Minuten nach dem Start. Ein Probelauf des
  Autoupdaters mit vollem Image-Download ging ohne OOM durch.
- In `distfeeds.list` ist die Zeile mit `/targets/` auskommentiert.
- WAN und VPN: siehe „Nachprüfung mit 26122617bro“. Offen: Dauerbetrieb.

## Upgrade auf weiteren Geräten (26122603bro, 26.12.2026)

Von 26122313sta per Autoupdater: zwei Xiaomi Mi 4A Gigabit,
COVR-X1860, NWA55AXE, zwei D-Link M60, MR80X v2 und
WS-AP3825i. Alle kamen von selbst zurück, mit denselben Mesh-Nachbarn und
VPN-Verbindungen wie vorher. In uci ändert sich je Gerät nur:
`hop_penalty='0'` an `mesh_radioN` fällt weg (wirksam bleibt 0), `zonename`
kommt dazu, am MR80X v2 der Funkpfad. Freier RAM ist überall gleich oder höher,
etwa am Mi 4A Gigabit 35 statt 16 MB kurz nach dem Start gegenüber zweieinhalb
Tagen Laufzeit.

### Ländercode wird beim Start nicht gesetzt

OpenWrt 25.12 benennt `country` beim Prüfen in `country_code` um,
`mac80211.sh` fragt danach aber noch `config.country` ab. `iw reg set` läuft
deshalb nie, erst hostapd setzt das Land, und das ist zu spät:

- **Kanal 13: Das 2.4-GHz-Mesh kommt nicht hoch.** Am M60 bei jedem Start:
  `command failed: Invalid argument (-22)`, `mesh0` ohne Kanal. Die APs senden
  normal. Vermutlich gilt beim Beitritt noch die Welt-Regdomain, die auf 12
  und 13 kein Senden von sich aus erlaubt.
- **Weniger Sendeleistung auf 2.4 GHz** (vorher, 26122603bro): M60 30/20 dBm,
  COVR-X1860 26/20, Mi 4A Gigabit 23/20, EX400 21/20. Unverändert
  bei MR80X v2, NWA55AXE, WS-AP3825i und TL-WR1043ND v2.

Mit korrigierter `mac80211.sh` an M60, COVR-X1860, Mi 4A Gigabit und EX400 geprüft:
„Setting country code to TW“ im Log, Mesh auf Kanal 13 da, Sendeleistung wie
vorher. Die Korrektur liegt im Repo mit den Gluon-Patches. **Ohne sie nicht
ausrollen.** Im Image geprüft, siehe nächster Abschnitt.

## Nachprüfung mit 26122617bro (26.12.2026)

Elf Testgeräte per Autoupdater von 26122603bro gehoben, dazu x86-VMs. Alles
aus dem Image, nichts eingespielt. uci ist auf allen elf Geräten gleich
geblieben.

- **Sendeleistung 2.4 GHz** ohne Eingriff wie unter 2025.1: M60 30 dBm,
  COVR-X1860 26, Mi 4A Gigabit 23, EX400 21.
- **Kanal 12 und 13:** `mesh0` am M60 nach dem Start aktiv, Verbindung zu
  einem zweiten M60 auf beiden Kanälen.
- **Kabel-Mesh mit mehreren Karten (x86):** 10 von 10 Starts in Ordnung.
- **Migration:** fünf Karten von 2025.1 und aus einer nachgebauten
  2021.1-Konfiguration, alle Rollen richtig.
- **SSH:** Anmeldung mit ECDSA P-256, P-384 und P-521 auf allen elf Geräten.
  Ein OpenSSH-Client, der den ed25519-Hostkey kennt, warnt nicht. In den Images
  für ramips-mt76x8 fehlt ECDSA, dort lief 2026.1 noch auf keinem Gerät.
- **TL-WR1043ND v2, WAN und VPN:** ein LAN-Port zur Laufzeit ins WAN-VLAN
  gelegt. Adresse und Tunnel nach weniger als 45 s, 30 Mbit/s in Senderichtung
  durch den Tunnel, gut zehn Minuten ohne Abriss. Verfügbarer RAM dabei 2.5
  bis 5 MB statt 7 bis 8 MB ohne VPN, kein OOM. `nodestatus` meldet
  „RAM knapp“.
- **Tunneldigger meldet `errno=1`** für einige Sekunden nach jedem Neuladen
  der Firewall. Am langsamen TL-WR1043ND v2 aufgefallen, der Tunnel bleibt
  stehen.
- **WS-AP3825i:** Der erste Start nach dem Upgrade dauert rund sechs Minuten
  länger, weil jffs2 den NOR-Flash löscht (345 s laut Kernel-Log). Nicht den
  Strom ziehen.

## Regressionstest in x86-VMs (26122603bro, 26.12.2026)

- **Weitere Karten tauschten ihre Rollen (behoben).** 2025.1 lädt igb vor
  e1000, 2026.1 umgekehrt. Aus `eth2` (igb, client) und `eth3` (e1000, mesh)
  wurden nach dem Upgrade vertauschte Karten, das Mesh lag am Client-Port. LAN
  und WAN waren richtig. `neanderfunk-legacy-migrate` 5 stellt die Namen vor
  Gluons `020-interfaces` richtig. Geprüft mit fünf und sieben Karten (virtio,
  vmxnet3, igb, e1000, e1000e, 8139cp, pcnet32), samt VLAN.
- **Mesh-Karte aus 2018.1 bis 2021.1 verlor ihre Rolle (behoben).** Diese
  Versionen nennen das Kabel-Mesh `gluon_wired`, das kannte
  `neanderfunk-legacy-migrate` nicht. Geprüft mit einer nachgebauten
  2021.1-Konfiguration und fünf Karten. Der Fehler bestand auch beim Sprung auf
  2025.1.
- **Mehrere Mesh-Karten: Kabel-Mesh fehlt nach dem Start.** Kein Fehler von
  2026.1, unter 2025.1 genauso. Fällt der Link der Bridge beim Start kurz weg,
  legt Gluon `mesh_other_mesh` neu an, während netifd es noch abbaut, und es
  geht verloren. In den VMs bei 13 von 15 Starts, mit korrigiertem netifd bei
  keinem von 10. Router mit mehreren LAN-Ports waren nicht betroffen, dort
  kommt der Link erst Sekunden später. Von Hand hilft
  `ifup mesh_other` (geprüft). Die Korrektur liegt im Repo mit den
  Gluon-Patches.
- **Angepasste Einstellungen** (statische WAN-Adresse, eigener DNS, VPN aus,
  Bandbreitenlimit, Kontakt mit Umlauten, Standort, Autoupdater aus, Schalter
  unserer Pakete, eigene Datei in `sysupgrade.conf`, crontab): Alles
  übersteht das Upgrade, nur die Kartennamen ändern sich.
- **`gluon-reconfigure`** zweimal hintereinander: keine Fehler, uci bleibt
  gleich.
- **`nodestatus` zeigte „5G ?“ auf Knoten ohne 5 GHz (behoben).** Gluon 2026.1
  meldet `clients.wifi24`, `wifi5` und `owe*` nur noch für vorhandene Bänder.
  Nebenbei behoben: Die Spalte Clients je Radio zählte OWE-Clients doppelt,
  schon unter 2025.1.
- **respondd:** sonst gleiche Felder und Typen wie 2025.1, verglichen an zwei
  VMs und zwei MR80X v2. Karte und Adressbuch nehmen die Knoten ohne
  Parserfehler auf.
- **Setup-Mode:** alle Seiten bis auf Versionsangaben und Portnamen gleich wie
  unter 2025.1. Der Assistent speichert im Browser (Name, Kontakt, Passwort),
  der Knoten startet neu und kommt in `25_hvb` mit VPN hoch. Portrollen,
  statische WAN-Adresse, Autoupdater, nodeplacer und SSH-Schlüssel lassen sich
  ändern und gelten nach dem Neustart. Das automatische Ende nach Ablauf der
  Frist startet den Knoten mit gültiger Konfiguration neu. Nicht am Gerät
  geprüft: Setup-WLAN. Laut Quelltext beachtet das neue netifd dafür das
  Konfigurationsverzeichnis des Setup-Mode.
- **domainhelper und nodeplacer:** siehe `domainhelper-testprotokoll.md`.
- **Ortung (`locate`):** Meldung 74 s nach dem Start, vom Locator
  vollständig angenommen.

## community-packages

- `ffda-node-whisperer` (4856601, 5672797): Unser Fork steht schon auf
  demselben Upstream-Stand (`c2d410d`).
- `ffac-ssid-changer` (ab53413): nicht übernommen. Behoben wird dort das
  seltene Zählen bei großem `switch_timeframe`; wir nutzen 2 Minuten und
  entprellen mit `gwofflinemaxcount`. `first` bleibt in unserem Fork gültig.
- `ffac-ap325-no-reset-wipe`: sinnvoll für Images des Aruba AP-32x. Dort
  löscht ein beim Einschalten gehaltener Reset-Taster beide Images und die
  Bootloader-Umgebung. Fertig verwendbar, kein Fork nötig.
- `ffmuc-dlink-aquila-mac-fix`: nur für D-Link AQUILA PRO AI M30/M60 aus
  Mehrfachpackungen, die eine MAC mit `06:00:` tragen. Das Paket ändert die
  node_id des Knotens.

## Offen, nur am Gerät zu klären

- Setup-Mode mit Funk: AP, Portal, Tastendruck.
- `check_hostapd.sh` im Fehlerfall mit den ucode-WLAN-Skripten.
- Speicherbedarf auf 64-MB-Geräten im Dauerbetrieb und mit VPN.
