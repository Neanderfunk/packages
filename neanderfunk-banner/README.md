neanderfunk-banner
==================

**Branch v2021.1.x (Sackgasse, OpenWrt 19.07, swconfig):** Kern des Pakets
aus v2025.1.x (Entscheidung adorfer 04.10.2026: nodestatus beim Login, ohne
portrole, channel, offlinescan, scan-guard, flash und den
sysupgrade-Wrapper; ersetzt neanderfunk-gluonbanner-tiny). In nodestatus
angepasst: Rollen aus `network.mesh_wan`/`mesh_lan` (2021.1 hat kein
`gluon.iface_*`), `ifname` aus board.json (Format von 19.07),
`preserve_channels` aus `gluon-core`, Band aus `hwmode`, HT-Mode aus uci
(iwinfo 2019 meldet ihn nicht; die Sendeleistung kommt weiter live aus
iwinfo). Die Lua-Tools liegen in `luasrc/`, damit luasrcdiet sie
verkleinert. Getestet auf einem TL-WR841N v9: Login-Übersicht in 1,5 s,
Ports, nodeinfo, vpn.

Ersetzt `/etc/banner` und `/etc/profile` von OpenWrt durch Gluon-eigene
Fassungen (als Symlinks auf `banner.gluon`/`profile.gluon`; die Originale
bleiben als `.openwrt` erhalten und kommen beim Entfernen automatisch
zurück).

Das Login-Banner zeigt eine kleine ASCII-Grafik und verweist auf `help`. Das
Profil führt zuerst das Profil von OpenWrt unverändert aus (PATH,
`ENV=/etc/shinit`, Failsafe, `/etc/profile.d`, der Hinweis bei
schreibgeschütztem Overlay), danach, nur in interaktiven Shells,
`nodestatus`.

`nodestatus` gibt eine Übersicht in 80 Spalten mit festen Spalten aus,
farbig auf einem Terminal (`NO_COLOR` schaltet ab, `FORCE_COLOR` erzwingt
Farbe). Sie zeigt, was wirklich läuft, nicht nur, was konfiguriert ist:

- Knoten, Image-Name, Domain, Firmware, Uptime, Load, freier RAM und Flash,
  die SoC-Temperatur, wo die Hardware einen Sensor hat (`SoC 56.3 C` neben
  RAM und Flash, aus `statistics.neanderfunk.temperature.soc` von
  neanderfunk-respondd, derselbe Wert wie auf der Statusseite; nichts auf
  Hardware ohne Sensor oder Firmware ohne dieses Feld), Autoupdater, Kontakt
  und Standort
- Ports mit Link und Geschwindigkeit aus `swconfig` (oder `/sys`), über
  `/etc/board.json` ihren Gluon-Rollen zugeordnet, WAN-Adressen. Eigene
  Mesh-Ports in `network` (`proto gluon_wired`, `gluon_preserve 1`) bekommen
  eine eigene Zeile; vor einem Port mit Rolle in mehr als einer Sektion wird
  gewarnt.
- VPN verbunden oder nicht, aus `batctl if` (unabhängig vom TQ des Gateways;
  direkt nach dem Boot steht dort "baut auf"), Gateway mit TQ und
  ausgehendem Interface
- Clients (lokal, je Band, im ganzen Mesh), SSID, und die Offline-SSID in
  den Worten der Statusseite: `online`, `offline` (rot) oder `aus`, mit den
  Zählern jetzt/Umschaltungen seit Boot/Gateway-Verluste seit Boot
- eine Radio-Tabelle mit Kanal, Breite, HT-Mode und Sendeleistung je Radio
  (aus `iwinfo`), AP- und Mesh-State, Clients und Mesh-Nachbarn mit TQ
- eine Warnung, wenn der Kanal eines Radios von der Firmware abweicht
  (site.conf/Domain, so wie Gluons `200-wireless` ihn setzen würde), während
  weder `preserve_channels` noch `preserve_channels_<band>` dieses Band hält:
  Das nächste Update würde ihn zurücksetzen
- Ports außerhalb der LAN/WAN-Gruppen von Gluon bekommen eine eigene Zeile
  (Bezeichnung `Port`): Ports, die von Hand ohne Gluon-Rolle in `br-client`
  oder batman gehängt wurden (Rolle mit `*` und einer Warnung: Sie sind nach
  dem nächsten `gluon-reconfigure`, also dem nächsten Update, weg), und mit
  Link auch Ports ganz ohne Rolle (`-`)
- auf Geräten ohne WLAN an ihrer Stelle eine Port-Tabelle: je Port Link,
  Traffic seit Boot und Fehlerzähler, je Rollengruppe Mesh-State und
  Nachbarn; auf swconfig-Switches der echte Link je Switch-Port.
  `NODESTATUS_NOWIFI=1` zeigt dieses Layout zum Testen auf einem Gerät mit
  WLAN
- Warnungen, nur wenn sie zutreffen: kein Gateway, VPN down (mit dem
  wahrscheinlichen Grund), Mesh-Interface konfiguriert, aber down, Radio
  abgeschaltet, mehrere Rollen auf einem Interface, Standort gesetzt, aber
  nicht freigegeben, Load über der Zahl der Kerne, Flash voll oder
  schreibgeschützt, Uhrzeit vor dem Build der Firmware, Autoupdater aus, kein
  Kontakt oder Standort

Die Daten kommen aus respondd (`gluon-neighbour-info`, dieselben Daten, die
die Karte bekommt), `uci`, `batctl`, `iwinfo`, `ubus` und `/sys`. Es liest
nur, es schreibt nie.

Außerdem installiert es diese Befehle (alle listet `help`):

- `nodestatus` (Alias `status`): die Übersicht oben, auf Abruf.
  `nodestatus details` zeigt zusätzlich jeden Mesh-Nachbarn mit TQ und
  Signal, alle Gateways, die VPN-Broker mit Markierung des verbundenen und
  die Adressen des Knotens; `nodestatus ports [-v]` gibt nur die Port-Tabelle
  aus.
- `nodeinfo`: `nodestatus details`, einschließlich der Zeilen zur
  öffentlichen IPv4 unten.
- `switch0` (Alias `ports`): die Port-Tabelle.
- **Öffentliche IPv4** (in `nodeinfo` und `switch0` unter dem Uplink; die
  Login-Übersicht fragt nicht): parallel bei `ipv4.icanhazip.com`
  (Cloudflare) und `checkip.amazonaws.com` (AWS) mit `wget -4` erfragt, also
  über das WAN und nicht durchs Mesh; höchstens 4 s, markiert als `direkt`,
  `hinter NAT` oder `hinter CGNAT`; `kein IPv4 am WAN` oder `nicht
  ermittelbar`, wenn keine Antwort kommt. Darunter der Reverse-DNS-Name
  dieser Adresse (`...dip0.t-ipconnect.de` = Telekom) und die ASN mit Namen
  (`AS3320 DTAG - Deutsche Telekom AG`), aus dem DNS-Dienst von Team Cymru
  (`<d.c.b.a>.origin.asn.cymru.com`, `AS<n>.asn.cymru.com`, TXT). Die ASN
  nennt den Provider auch dort, wo der Anschluss einen eigenen PTR hat
  (Geschäftsanschlüsse). Alles über den eigenen Resolver des Knotens (das DNS
  im Mesh, nicht das des WAN-Routers), rDNS und ASN parallel, höchstens 2 s
  je Schritt; jede Zeile fällt weg, wenn keine Antwort kommt.
- `switchstatus`: die Port-Tabelle mit MAC, MTU, Bridge, Link-Wechseln seit
  Boot und Drops je Port; `-r` zeigt die rohe swconfig-Ausgabe.
- `reconf`: `gluon-reconfigure` und danach Reboot, losgelöst im Hintergrund
  (übersteht das Ende der SSH-Sitzung); Log in `/tmp/reconf.log`, kein
  Reboot, wenn das Reconfigure scheitert.
- `v4up`: holt IPv4 per DHCP aus dem Mesh auf `br-client`. Verweigert, wenn
  der Uplink schon IPv4 hat: Eine zweite Default-Route würde den Tunnel ins
  Mesh ziehen und den Knoten ohne weiteren Uplink dort abschneiden.
- `routername [name ...]`: zeigt den Knotennamen oder
  setzt ihn wie der "Knotenname" im Setup-Wizard. Gluons
  `pretty_hostname.set()` behält den Namen wie eingegeben (Leerzeichen,
  Umlaute, Emoji; das zeigt die Karte, respondd meldet zuerst
  `pretty_hostname`) und leitet den Hostnamen ab (a-z, 0-9, `-`); der
  Kernel-Hostname gilt sofort, danach `uci commit system`. Mehrere Wörter
  brauchen keine Anführungszeichen; `--default` geht zurück auf den
  Vorgabenamen der Firmware; ist der Name unverändert, wird nichts
  geschrieben. Gluons eigenes `pretty-hostname` tut dasselbe ohne diese
  Extras.
- `kontakt [adresse ...]`: zeigt die Kontaktadresse der
  Betreibenden oder setzt sie wie die "Kontaktinfo" im Setup-Wizard
  (`gluon-node-info.@owner[0].contact`, danach `uci commit
  gluon-node-info`). Mehrere Wörter brauchen keine Anführungszeichen;
  `--delete` entfernt sie; ist sie unverändert, wird nichts geschrieben.
  respondd liest sie bei jeder Anfrage, die Karte zeigt sie also bei ihrer
  nächsten nodeinfo-Abfrage. Der Wert ist öffentlich.
- `vpn [on|off]` (auch `enable`/`disable`): ohne Argument der State des
  Mesh-VPN (beide Schalter, Daemon läuft, Nachbarn über `mesh-vpn`).
  `on`/`off` setzt `gluon.mesh_vpn.enabled` und lässt Gluons
  `/lib/gluon/mesh-vpn/update-config` den eigenen Schalter des Daemons
  ableiten (`tunneldigger.mesh_vpn.enabled` oder den von fastd), committet
  beide Pakete (eine Änderung von Hand, die Updates überstehen soll) und
  startet oder stoppt den Daemon über sein Init-Skript, wie es Gluons
  `reload.d` tut. Ist der Schalter des Daemons aus, startet ihn weder
  `tunneldigger-watchdog` noch neanderfunk-hotfix neu.
- `help`: Spickzettel.

Nur lesende Aliase im Profil: `gwl`, `nb`, `gwtr` (batman-Traceroute zum
gewählten Gateway), `wlc` (WLAN-Clients), `myip`, `logf`, `logerr`, `vpnlog`,
`ports`.

`uci`-Guard (nur interaktive Shells): Ein nacktes `uci commit`, `uci commit
wireless` oder `uci commit autoupdater` wird verweigert, solange Änderungen
offen sind, die nur zur Laufzeit gelten sollen: die Offline-SSID des
ssid-changers (mit abgeschaltetem OWE), bei eingeschaltetem ap-timer
abgeschaltete Client-APs und während eines Firmware-Umzugs durch nodeplacer
die Autoupdater-Branch, die er überschreibt. So committet, hingen sie fest.
`uci commit <paket>` geht immer; `command uci commit` erzwingt es. Skripte
sind nicht betroffen.

Den Feed in der Datei `modules` der Site eintragen (neben `site.conf`):

```
GLUON_SITE_FEEDS="neanderfunk"
PACKAGES_NEANDERFUNK_REPO=https://github.com/Neanderfunk/packages.git
PACKAGES_NEANDERFUNK_BRANCH=v2021.1.x
PACKAGES_NEANDERFUNK_COMMIT=<commit>
```

Dann `neanderfunk-banner` in `site.mk` oder `image-customization.lua`
eintragen. `<commit>` durch einen Commit des Branches `v2021.1.x` ersetzen.
Nutzt die Site schon andere Feeds, `neanderfunk` an das vorhandene
`GLUON_SITE_FEEDS` anhängen, statt es zu ersetzen. Siehe auch
[Feed einbinden](../README.md#feed-einbinden).


Pakete, die sich ausschließen
-----------------------------

Deklariert `CONFLICTS:=ffmuc-custom-banner gluon-banner
neanderfunk-gluonbanner-tiny`. Diese Pakete besitzen ebenfalls
`/etc/banner.gluon` bzw. ersetzen ebenfalls das Login-Banner
(ffmuc-custom-banner erzeugt es aus einem Upgrade-Skript, statt zu
verlinken), die Pakete würden sich also gegenseitig überschreiben.
