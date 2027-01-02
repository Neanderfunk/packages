neanderfunk-banner
===================

Login-Übersicht (`nodestatus`) und Befehle für die Arbeit am Knoten per SSH
(alle in `help` aufgeführt), dazu zwei Schutzfunktionen für interaktive
Shells: ein Gate vor `uci commit` und ein Wrapper um `sysupgrade`.

nodestatus
----------

`nodestatus` gibt eine Übersicht aus, 80 Zeichen breit, mit festen Spalten, auf
einem Terminal farbig (`NO_COLOR` schaltet die Farbe ab, `FORCE_COLOR`
erzwingt sie). Es zeigt, was tatsächlich läuft, nicht nur, was konfiguriert
ist:

- Knoten, Image-Name, Domain (Code und auf Multi-Domain-Firmware statt des
  Site-Namens der Domain-Name aus `domain_names`; darunter der letzte
  Domainwechsel durch neanderfunk-domainhelper oder nodeplacer,
  `gewechselt 22.11.26  21_dias -> 18_nefuk  follow-R1`, aus
  `/lib/gluon/core/sysconfig/neanderfunk_domainhelper_last_switch`),
  Firmware, Uptime, Load, freies RAM und freier Flash, die SoC-Temperatur,
  wo die Hardware einen Sensor hat (`SoC 56.3°C` neben RAM und Flash, aus
  `statistics.neanderfunk.temperature.soc` von neanderfunk-respondd, derselbe
  Wert wie auf der Statusseite; auf Hardware ohne Sensor oder Firmware ohne
  dieses Feld steht dort nichts), Autoupdater, Kontakt und Standort
- Ports mit Link und Geschwindigkeit aus `/sys` (DSA) oder `swconfig`, über
  `/etc/board.json` ihren Gluon-Rollen zugeordnet, WAN-Adressen. Ports, die in
  weitere `gluon`-Interface-Sektionen abgespalten sind (z. B. `iface_client`)
  oder in eigene Mesh-Ports in `network` (`proto gluon_wired`,
  `gluon_preserve 1`, wie in der Anleitung
  [LAN-Ports trennen](https://github.com/Neanderfunk/freifunk-docs/blob/main/lan-ports-trennen-2023.2.md)
  für Gluon 2023.2 eingerichtet), bekommen eigene Zeilen; ein Port mit einer Rolle in mehr als
  einer Sektion wird angemahnt.
- VPN verbunden oder nicht, aus `batctl if` (unabhängig vom Gateway-TQ;
  direkt nach dem Boot steht dort "baut auf"), Gateway mit TQ und ausgehendem
  Interface
- Clients (lokal, je Band, im ganzen Mesh), SSID, und die Offline-SSID in
  denselben Worten wie die Statusseite: `online`, `offline` (rot) oder `aus`,
  mit den Zählern jetzt/Umschaltungen seit Boot/Gateway-Verluste seit Boot
- ddhcpd (Zeile `DHCP`, nur mit neanderfunk-ddhcpd): `laeuft`,
  `Lernphase`, eigene und fremde Blöcke, Leases vergeben/gesamt (angebotene,
  wenn es welche gibt); `nodeinfo` ergänzt freie Blöcke, Leases von Clients,
  die nicht hier hängen, Roaming herein/hinaus und IPv4-Clients. Die Werte
  kommen aus `statistics.neanderfunk` von neanderfunk-respondd, dieselben wie
  im Block "DHCP (ddhcpd)" der Statusseite. `steht` rot mit Warnung nur, wenn
  die Domain ddhcpd einschaltet, sonst `ddhcpd aus`
- eine Radio-Tabelle mit dem Live-Kanal, Breite, HT-Mode und Sendeleistung je
  Radio (aus `iwinfo`), Zustand von AP und Mesh, Clients und Mesh-Nachbarn mit
  TQ
- eine Warnung, wenn der Kanal eines Radios von der Firmware abweicht
  (site.conf/Domain, so wie Gluons `200-wireless` ihn setzen würde) und weder
  `preserve_channels` noch `preserve_channels_<band>` dieses Band hält: Das
  nächste Update würde ihn zurücksetzen
- Ports außerhalb von Gluons LAN/WAN-Gruppen bekommen eine eigene Zeile
  (Beschriftung `Port`): Ports mit eigener `gluon.iface_*`-Sektion (z. B.
  `eth2` auf x86), Ports, die ohne Gluon-Rolle von Hand in `br-client` oder
  batman gehängt wurden (Rolle mit `*` und Warnung: Sie sind nach dem nächsten
  `gluon-reconfigure`, also dem nächsten Update, weg), und auf x86 oder mit
  Link Ports ganz ohne Rolle (`-`)
- auf Geräten ohne WLAN (x86, ERX, ...) an deren Stelle eine Port-Tabelle: je
  Port Link, Traffic seit Boot und Fehlerzähler, je Rollengruppe Mesh-Zustand
  und Nachbarn; auf swconfig-Switches der echte Link je Switch-Port.
  `NODESTATUS_NOWIFI=1` zeigt dieses Layout zum Testen auch auf einem Gerät
  mit WLAN
- Warnungen, nur wenn sie zutreffen: kein Gateway, VPN down (mit dem
  wahrscheinlichen Grund), Mesh-Interface konfiguriert, aber down, Radio
  abgeschaltet, mehrere Rollen auf einem Interface, Standort gesetzt, aber
  nicht freigegeben, Load über der Zahl der Kerne, Flash voll oder
  schreibgeschützt, Uhr vor dem Build-Datum der Firmware, Autoupdater aus,
  kein Kontakt oder Standort

Jeder Abschnitt ist einzeln abgesichert. Scheitert einer, steht hinter seiner
Beschriftung `?`, die übrigen Abschnitte und die Warnungen erscheinen trotzdem,
und eine Zeile auf stderr nennt den Abschnitt:
`nodestatus: Fehler in Clients (nodestatus:1123: ...)`. Der Rückgabewert ist
dann 1. Die Zeilennummer gilt für das verkleinerte Skript im Image, nicht für den
Quelltext.

Direkt nach einem Update fehlen für einige Minuten noch die Domain oder
`br-client`. Dann steht dort „Knoten wird noch eingerichtet, bitte warten“, und
Warnungen zu Ports, Mesh und Gateway bleiben weg. Fehlt eines davon nach zehn Minuten
immer noch, warnt `nodestatus` davor. Im Setup-Modus steht dort „Knoten ist im
Setup-Modus“.

Die Daten kommen aus respondd (`gluon-neighbour-info`, dieselben Daten, die
die Karte bekommt), `uci`, `batctl`, `iwinfo`, `ubus` und `/sys`. Es liest
nur, es schreibt nie.

Befehle
-------

- `nodestatus` (Alias `status`): die Übersicht oben, auf Abruf.
  `nodestatus details` ergänzt jeden Mesh-Nachbarn mit TQ und Signal, alle
  Gateways, die VPN-Broker mit Markierung des verbundenen und die Adressen des
  Knotens; `nodestatus ports [-v]` gibt nur die Port-Tabelle aus.
- `nodeinfo`: `nodestatus details`, samt der Zeilen zur öffentlichen IPv4
  (siehe unten).
- `switch0` (Alias `ports`): die Port-Tabelle auf jedem Gerät, swconfig wie
  DSA.
- **Öffentliche IPv4** (in `nodeinfo` und `switch0`, unter dem Uplink; die
  Übersicht beim Login fragt nicht): parallel erfragt bei
  `ipv4.icanhazip.com` (Cloudflare) und `checkip.amazonaws.com` (AWS) mit
  `wget -4`, also über das WAN und nicht durchs Mesh; höchstens 4 s,
  markiert als `direkt`, `hinter NAT` oder `hinter CGNAT`; `kein IPv4 am WAN`
  oder `nicht ermittelbar`, wenn keine Antwort kommt. Darunter der Reverse-DNS-
  Name dieser Adresse (`...dip0.t-ipconnect.de` = Telekom) und die ASN mit
  ihrem Namen (`AS3320 DTAG - Deutsche Telekom AG`), aus dem DNS-Dienst von
  Team Cymru (`<d.c.b.a>.origin.asn.cymru.com`, `AS<n>.asn.cymru.com`, TXT).
  Die ASN nennt den Provider auch dort, wo der Anschluss einen eigenen PTR hat
  (Geschäftsanschlüsse). Alles über den eigenen Resolver des Knotens (das
  Mesh-DNS, nicht das des WAN-Routers), rDNS und ASN parallel, höchstens 2 s
  je Schritt; jede Zeile entfällt, wenn keine Antwort kommt.
- `switchstatus`: die Port-Tabelle mit MAC, MTU, Bridge, Link-Wechseln seit
  Boot und Drops je Port; `-r` zeigt die rohe swconfig-Ausgabe.
- `portrole [lan|wan|single|<port>|<section> [roles] [-y]]`: Ohne Argumente
  listet es jede Rollen-Sektion, eigene Mesh-Ports und Ethernet-Ports ganz
  ohne Sektion. Mit einem Interface zeigt oder setzt es dessen Rollen, geprüft
  wie in Gluons Erweiterten Einstellungen (client nur allein, uplink+mesh
  erlaubt). Neben Gluons Gruppen lan/wan/single nimmt es einen Port-Namen:
  Gluon kennt nur die Ports in `board.json` (auf x86 `eth0` LAN und `eth1`
  WAN); jeder weitere Port wie `eth2` braucht eine eigene
  `gluon.iface_<port>`-Sektion, die `portrole eth2 client` anlegt (`.` wird zu
  `_`) und `portrole eth2 none` entfernt. Nur eine solche Sektion übersteht
  `gluon-reconfigure`; ein Port, der von Hand in `network.client` gehängt
  wurde, ist nach dem nächsten Update weg. Ein Port in einer Gruppe mit
  mehreren Ports (DSA `lan3` in `/lan` oder eine Liste wie `eth0 eth2`) wird
  herausgelöst: `portrole lan3 client` gibt der Gruppe die Liste der übrigen
  Ports und `lan3` eine eigene Sektion (fragt vorher, `-y`); `portrole lan3
  lan` setzt ihn zurück, und eine wieder vollständige Gruppe bekommt `/lan`
  zurück. Ebenso nimmt `portrole lan3 wan` den Port aus der LAN- und setzt
  ihn in die WAN-Gruppe (fragt vorher). Ist der Port der einzige seiner Gruppe,
  gilt die Rolle für die Gruppe: `portrole lan2 uplink` wirkt dann wie
  `portrole lan uplink`, und `portrole lan2 wan` gibt `lan` die Rolle von `wan`.
  Mehrere Ports mit der Rolle uplink sind zusammen ein Switch im Heimnetz: ein
  Kabel zum Router, an die anderen Ports zum Beispiel Fernseher oder Drucker,
  wenn am Router LAN-Ports fehlen. Nie zwei Kabel zum selben Router oder Switch
  stecken, das gibt eine Schleife; `portrole` weist darauf hin.
  Alle Änderungen stehen in `/etc/config/gluon` und überstehen Updates; Gluon
  lässt vorhandene Rollen dabei unverändert. Einzelne LAN-Ports gibt es auf
  Geräten mit DSA und mit neanderfunk-port-roles auf Archer C7 v2/v4/v5, A7 v5
  und C5 v1: `portrole lan2 mesh` teilt dort die Gruppe auf, `portrole lan mesh`
  fasst sie wieder zusammen. Bei den übrigen älteren Switches (`swconfig`) sind
  alle LAN-Buchsen zusammen ein Port, dort gelten Rollen für `lan` und `wan` im
  Ganzen. **Achtung:** Auf der Archer-C7-Familie bindet das Aufteilen dauerhaft,
  neanderfunk-port-roles muss danach in jede künftige Firmware. Vorher lesen:
  [Abhängigkeiten und Dauerlast](../neanderfunk-port-roles/README.md#vor-dem-einsatz-abhängigkeiten-und-dauerlast).
  `portrole eth2 lan` nimmt auch einen zusätzlichen Port in die
  LAN-Gruppe auf. Gluon bridgt alle Mesh-Ports zusammen; ein eigenes
  batman-Interface je Port gibt es auf Gluon 2025.1 mit
  [neanderfunk-port-roles](../neanderfunk-port-roles/README.md) (Mesh-Modus
  `separate`), unter 2023.2 nur mit der Anleitung
  [LAN-Ports trennen](https://github.com/Neanderfunk/freifunk-docs/blob/main/lan-ports-trennen-2023.2.md). Das Entfernen des letzten Uplinks oder einer
  Mesh-Rolle fragt vorher (`-y` überspringt das); Ports eine Rolle zu geben,
  die sie schon anderswo haben, verweigert es (auch mit `-y`). Ersetzt
  `lanrole`/`wanrole`. Auf Gluon 2025.1 zeigt oder setzt
  `portrole <lan|wan|port|2g|5g> hp [wert|none]` die Hop Penalty je
  Interface (`gluon.iface_<name>.batadv_hop_penalty`,
  `gluon.band_<band>.batadv_hop_penalty`, #3454); `nodestatus` listet Werte
  ungleich null je Interface unter der Gateway-Zeile.
- `reconf`: `gluon-reconfigure` und danach Reboot, losgelöst im Hintergrund
  (übersteht das Ende der SSH-Sitzung); Log in `/tmp/reconf.log`, kein Reboot,
  wenn `gluon-reconfigure` fehlschlägt.
- `v4up`: holt IPv4 per DHCP aus dem Mesh auf `br-client`. Verweigert, wenn
  der Uplink schon IPv4 hat: Eine zweite Default Route würde den Tunnel ins
  Mesh ziehen und den Knoten ohne weiteren Uplink dort abschneiden.
- `routername [name ...]` (Alias `nodename`): zeigt den Knotennamen oder setzt
  ihn wie „Knotenname“ im Wizard: Gluons
  `pretty_hostname.set()` behält den Namen, wie er eingegeben wurde
  (Leerzeichen, Umlaute, Emoji; das zeigt die Karte, respondd meldet
  `pretty_hostname` zuerst), und leitet daraus den Hostnamen ab (a-z, 0-9,
  `-`). Der neue Hostname gilt sofort im Kernel und wird mit
  `uci commit system` gespeichert. Mehrere
  Wörter brauchen keine Anführungszeichen; `--default` geht zurück zum
  Vorgabenamen der Firmware; bei unverändertem Namen wird nichts geschrieben.
  Gluons eigenes `pretty-hostname` macht dasselbe ohne diese Extras.
- `kontakt [adresse ...]` (Alias `contact`): zeigt die Kontaktadresse der
  Betreibenden oder setzt sie wie „Kontakt“ im Wizard
  (`gluon-node-info.@owner[0].contact`, danach
  `uci commit gluon-node-info`). Mehrere Wörter brauchen keine
  Anführungszeichen; `--delete` entfernt sie; ist sie unverändert, wird nichts
  geschrieben. respondd liest sie bei jeder Anfrage, die Karte zeigt sie also
  bei ihrer nächsten nodeinfo-Abfrage. Der Wert ist öffentlich.
- `domainswitch [domain] [-f] [-n]`: Ohne Argument listet es alle Domains
  eines Multi-Domain-Images (`/lib/gluon/domains/*.json`): Code und Name aus
  `domain_names`, die aktuelle mit `*` markiert, versteckte (`hide_domain`)
  ebenfalls markiert. Mit Argument wechselt es: der Code (`06_han`), seine
  Nummer (`6`, `06`), der Teil nach dem Unterstrich (`han`), der Name (`Haan`)
  oder ein eindeutiger Anfang von Teil oder Name, ohne Rücksicht auf Groß- und
  Kleinschreibung; mehrdeutige Eingaben listen die Treffer und tun nichts. Es
  zeigt aktuelle und neue Domain und fragt (`-f`/`--force`/`-y` überspringt
  das, ohne Terminal ist `-f` Pflicht; `-n`/`--dry-run` zeigt nur). Dann
  startet es Gluons `gluon-switch-domain`, das committet und rebootet;
  `/etc/init.d/gluon-core-reconfigure` lässt beim Boot `gluon-reconfigure`
  laufen, ein `reconf` ist also nicht nötig (im Setup-Mode rekonfiguriert es
  sofort). `--no-reboot` gibt es absichtlich nicht: Gluon speichert dann nur,
  ohne Commit, und der nächste Reboot würde den Wechsel verwerfen. Der Knoten
  kommt mit Adressen der neuen Domain zurück.
- `vpn [on|off]` (auch `enable`/`disable`): Ohne Argument zeigt es den Zustand
  des Mesh-VPN (beide Schalter, Daemon läuft, Nachbarn über `mesh-vpn`).
  `on`/`off` setzt `gluon.mesh_vpn.enabled` und lässt Gluons
  `/lib/gluon/mesh-vpn/update-config` den eigenen Schalter des Daemons ableiten
  (`tunneldigger.mesh_vpn.enabled` oder den von fastd), committet beide Pakete
  (eine Änderung von Hand, die Updates überstehen soll) und startet oder
  stoppt den Daemon über sein Init-Skript, wie es Gluons `reload.d` tut. Ist
  der Schalter des Daemons aus, startet ihn weder `tunneldigger-watchdog` noch
  neanderfunk-hotfix neu.
- `channel [2g [5g]] [--no-keep] [-f]`: Ohne Argumente
  je Radio: Band, Live- und uci-Kanal, HT-Mode, ob der Kanal Updates
  übersteht, Mesh-Nachbarn. Mit Argumenten setzt es die Kanäle: Der erste Wert
  ist immer 2.4 GHz, der zweite 5 GHz, egal welches Radio welches Band hat
  (`wireless.<radio>.band`); `auto` für Autochannel, `-` lässt ein Band, wie
  es ist.
  - `autofix` (auch `fixauto`) wählt per Scan einen Kanal, auf dem das eigene
    Mesh des Knotens nicht zu hören ist (danach die wenigsten anderen
    Freifunk-Netze, zufällig, wenn der Scan nichts liefert). Auf 5 GHz nimmt
    es zuerst 36-48 und DFS (52-144) nur als Ausweg, und sagt das, weil das
    5-GHz-Mesh auf DFS-Kanälen nicht hochkommt (gemessen auf MT7981 und
    ath10k). `channel autofix` allein bedient alle Bänder, die das Gerät hat
    (ebenso `channel mesh`), `channel - autofix`
    nur 5 GHz, `channel autofix -` nur 2.4 GHz.
  - `mesh` ist das Gegenstück, für einen Knoten, der offline ist oder per
    Mesh kaum erreicht wird: Es schaltet das Mesh des Radios ein, falls es aus
    ist, und wechselt auf den Kanal, auf dem der Knoten sein eigenes Mesh (die
    `mesh_id` dieses Radios, sie kann je Band verschieden sein) am stärksten
    hört; hört es keins, bleibt der Kanal. Es braucht kein `-f`, wenn das Mesh
    auf dem neuen Kanal stärker ist als auf dem aktuellen.
  - `-n` zeigt, was passieren würde. Einen Kanal, den das Radio nicht kann
    (`iwinfo freqlist`), verweigert es; 5 GHz im Outdoor-Modus bleibt Gluon
    überlassen. Die Breite bleibt.
  - Jedes angegebene Band bekommt `gluon.wireless.preserve_channels_<band>=1`,
    mit `--no-keep` `=0` (das Band folgt beim nächsten Update wieder der
    Site). neanderfunk-preserve-wifichannel beachtet das zusätzlich zu Gluons
    globalem `preserve_channels`; ein noch auf 1 stehender globaler Schalter
    wird in die Keys je Band übernommen (alle Bänder 1, mit `--no-keep` die
    angegebenen Bänder 0; global 0).
  - Geht der Weg zum gewählten Gateway (`batctl gwl`) über das
    Mesh-Interface eines Radios hinaus, wird dessen Kanal nur mit `-f`
    geändert, immer, auch bei `autofix` und `mesh` (der Knoten würde
    vermutlich seinen besten Weg zum Gateway verlieren). Hängen Mesh-Nachbarn
    am Mesh-Interface eines Radios, wird dieses Radio nur mit `-f` geändert:
    Ein Kanalwechsel kappt diese Links, womöglich den, über den die SSH-Sitzung
    läuft.
  - Nach dem eigenen Wechsel löscht es die Marker, mit denen
    neanderfunk-linkcheck die Mesh-Checks dieses Radios scharf schaltet, damit
    der geplante Verlust der Mesh-Nachbarn nicht 20 Minuten später in einem
    Reboot endet.
  - Es schreibt nur seine eigenen Optionen nach `/etc/config` (über eine
    umbenannte Kopie, damit Laufzeitänderungen im uci-Delta wie die
    Offline-SSID nicht in den Flash geraten) und startet danach nur das
    geänderte Radio mit `wifi up <radio>` neu (`wifi reload` lässt den AP nach
    einem Kanalwechsel ohne seine hostapd-BSS zurück).
  - Kein Scan-Guard auf v2025.1.x: Der mt76/mt7915e-Bug aus Gluon 2023.2
    (Radio ohne Unicast nach einem Scan, MR90X, NWA50AX Pro) zeigte sich am
    04.10.2026 auf keinem 2025.1-Knoten (MT7981, mt7603e, ath10k, ath9k),
    während der Guard auf jedem Radio ohne WLAN-Mesh-Nachbarn das WLAN neu
    startete. v2023.2.x behält ihn.
- `offlinescan`: sucht auf allen Radios nach benachbarten Knoten, die in die
  Offline-SSID gefallen sind, anhand der ssid-changer-Präfixe dieses Knotens
  (`prefix`, `prefix_owe`). Eine Zeile je Knoten und Kanal: Name (das
  SSID-Suffix: Knotenname, MAC oder nichts), Band, Kanal, Signal, BSSID, die
  stärksten zuerst. Das Mesh eines solchen Knotens liegt auf demselben Kanal,
  ein Nachbar kann ihn also mit `channel <kanal>` per WLAN-Mesh wieder
  anbinden. Jedes Radio wird dreimal gescannt und zusammengeführt
  (`neanderfunk.wifiscan`), weil ein einzelner passiver Scan auf manchen
  Chips bis zu einem Drittel der Netze verpasste (Zahlen im README von
  neanderfunk-domainhelper); auf einem Dualband-MR80X v2 dauert das etwa 35 s.
- `flash <url|verzeichnis-url|datei> [sysupgrade-optionen]`: lädt ein
  Firmware-Image nach `/tmp` (eine `https://`-URL wird als `http://` geholt,
  nicht jeder Knoten kann TLS), zeigt Größe, freies RAM und sha256, prüft es
  mit `sysupgrade -T` und startet erst dann `sysupgrade`. Ohne TLS ist das
  Image nur bei der Suche über das Manifest (sha256) gegen Austausch
  geschützt; `sysupgrade -T` prüft nur, ob es zum Gerät passt.
  - Eine URL ohne Dateinamen (z. B. `.../sysupgrade/`) lässt es das Image für
    dieses Gerät selbst suchen: in den Autoupdater-Manifesten dort (der
    eingestellte Branch zuerst), deren sha256 der Download dann treffen muss,
    sonst in der Verzeichnisliste des Servers, anhand des Gluon-Image-Namens
    (`platform_info`).
  - Optionen nach der URL werden weitergereicht, und zwar vor die Datei, wie
    sysupgrade es erwartet, z. B. `flash <url> -n`, um die Konfiguration zu
    verwerfen.
  - Mit wenig RAM (MemAvailable unter 32 MB vor dem Download oder unter
    16 MB mit dem Image in `/tmp`) geht es den Weg des Autoupdaters: Zuerst
    werden die Dienste aus `/usr/lib/autoupdater/download.d` angehalten
    (respondd, uhttpd, cron, micrond ...), am Ende laufen `upgrade.d` (wifi
    down, Netz gestoppt, bat0 entfernt) und sysupgrade losgelöst von der
    Sitzung, denn „wifi down“ kappt eine SSH-Sitzung über WLAN oder Mesh. Log
    in `/tmp/flash.log` und im Syslog (`logread -e flash`). `--hooks` erzwingt
    diesen Weg, `--no-hooks` schaltet ihn ab (an beliebiger Stelle der
    Befehlszeile, wird nicht an sysupgrade weitergereicht; auch über
    `FLASH_HOOKS=1`/`0`).
  - sysupgrade wird per exec gestartet, wie es der Autoupdater tut: Von
    `flash` läuft danach nichts mehr (warum, steht in
    [docs/sysupgrade-aus-skripten.md](../docs/sysupgrade-aus-skripten.md)).
  - Abbrechen mit Strg-C, ein Verbindungsabbruch oder `kill` während des
    Downloads oder der Prüfung räumen auf: Das halbe Image wird gelöscht,
    angehaltene Dienste laufen wieder an.
  - `flash -h` erklärt das alles; in interaktiven Shells gibt
    `sysupgrade -h` die Hilfe von OpenWrt aus und danach denselben Text. In
    interaktiven Shells tut ein einfaches `sysupgrade <url>` dasselbe (siehe
    unten); `flash` ist für `ssh node flash <url>` gedacht.
- `help`: Spickzettel.

Nur lesende Aliase im Profil: `gwl`, `nb`, `gwtr` (batman-Traceroute zum
gewählten Gateway), `wlc` (WLAN-Clients), `myip`, `logf`, `logerr`,
`vpnlog`, `ports`, `cd..`.

Gate vor `uci commit`
---------------------

Nur in interaktiven Shells: Ein bloßes `uci commit`, `uci commit wireless`
oder `uci commit autoupdater` wird verweigert, solange Änderungen anstehen,
die nur zur Laufzeit gelten sollen: die Offline-SSID des ssid-changer (bei
abgeschaltetem OWE), von ap-timer abgeschaltete Client-APs und während eines
Firmware-Umzugs durch nodeplacer der Autoupdater-Branch, den er überschreibt.
Mitcommittet würden sie dauerhaft gespeichert. `uci commit` für andere Pakete
geht immer; `command uci commit` erzwingt es. Skripte sind nicht betroffen.

Wrapper um `sysupgrade`
-----------------------

Nur in interaktiven Shells: Ist das Image-Argument eine `http://`- oder
`https://`-URL (Datei oder Verzeichnis) oder eine vorhandene Datei, geht der
Aufruf an `flash` (Prüfungen, und bei wenig RAM das Anhalten der Dienste wie
beim Autoupdater), mit dem Image vorn und allen Optionen dahinter. Optionen
dürfen also auch hinter dem Image stehen, was das echte sysupgrade
stillschweigend ignoriert. Der Wert hinter `-d`, `-f`, `-b` und `-r` gilt
nicht als Image. Ohne Image-Argument (etwa `sysupgrade -b <datei>`, `-l` oder
ganz ohne Argument) startet unverändert das Original, ebenso für Skripte und
den Autoupdater (`/sbin/sysupgrade`); `-h` zeigt die Hilfe des Originals und
danach die von `flash`. `command sysupgrade <image>` umgeht den Wrapper.

Einbinden
---------

Feed einbinden wie im [Feed-README](../README.md#using-this-feed) beschrieben,
danach `neanderfunk-banner` in `site.mk` oder `image-customization.lua`
aufnehmen.

Pakete, die sich ausschließen
-----------------------------

Das Paket deklariert `CONFLICTS:=ffmuc-custom-banner`. `ffmuc-custom-banner`
liefert ebenfalls `/etc/banner.gluon` und ersetzt das Login-Banner (es
erzeugt es aus einem Upgrade-Skript per Template, statt einen Symlink zu
setzen), die beiden würden sich also gegenseitig überschreiben.

Technik
-------

`/etc/banner` und `/etc/profile` werden zu Symlinks auf
`banner.gluon`/`profile.gluon`. OpenWrts Banner wird ohne Sicherung ersetzt, nach
dem Entfernen des Pakets gibt es kein Banner mehr. Das Original-Profil bleibt als
`profile.openwrt` liegen, weil unser Profil es ausführt, und kommt beim Entfernen
zurück.

Das Login-Banner zeigt eine kleine ASCII-Grafik und verweist auf `help`. Das
Profil führt zuerst OpenWrts eigenes Profil unverändert aus (PATH,
`ENV=/etc/shinit`, Failsafe, `/etc/profile.d`, den Hinweis auf ein
schreibgeschütztes Overlay), danach, nur in interaktiven Shells,
`nodestatus`.

Ab OpenWrt 25.12 gibt `/etc/profile.d/apk-cheatsheet.sh` bei jedem Login eine
Tabelle „opkg/apk“ aus. Das Paket legt `apk-cheatsheet.hush` daneben, damit
überspringt OpenWrts Profil sie.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und Vergleich aller Pakete:
[docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 31 KB im squashfs (xz), vor allem `nodestatus` und `channel`.
- **RAM, dauerhaft:** nichts.
- **RAM, kurzzeitig:** nur beim Login und wenn ein Befehl läuft: `nodestatus` (Lua) 0,6 MB eigener Speicher, 2,1 MB samt der Seiten von Lua und seinen Bibliotheken (gemessen auf einem TL-WR1043ND v2), etwa 1 bis 2 s.

Lizenz
------

GPL-3.0, siehe `LICENSE`.
