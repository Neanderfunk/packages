# Neanderfunk Packages

Gluon-Pakete von Neanderfunk (Freifunk im Neanderland): Config-Mode,
Selbstüberwachung der Knoten, WLAN-Funktionen, Domainwechsel,
Upgrade-Migrationen und Shell-Werkzeuge für die Arbeit am Knoten. Andere
Communities können den Feed als Site-Feed einbinden; welche site.conf-Keys ein
Paket braucht, steht in seinem README. Dieser Branch gehört zu Gluon 2026.1.

## Paketübersicht

| Gruppe | Paket | wofür |
| --- | --- | --- |
| Config-Mode und Oberfläche | [neanderfunk-config-mode-theme](#neanderfunk-config-mode-theme) | Layout und Stylesheet des Config-Mode (ersetzt Gluons Theme) |
|  | [neanderfunk-setup-mode](#neanderfunk-setup-mode) | ganzer Config-Mode auf einer Seite |
|  | [neanderfunk-setup-wifi](#neanderfunk-setup-wifi) | Setup-Mode per eigenem WLAN |
|  | [neanderfunk-status-page](#neanderfunk-status-page) | Übersetzungen und Gateway-Namen für die Statusseite |
|  | [neanderfunk-button-bind](#neanderfunk-button-bind) | eigene Funktion für die WLAN-Taste |
|  | [neanderfunk-port-roles](#neanderfunk-port-roles) | eine Rolle je Netzwerkport, Mesh-Modus, VLANs |
| Überwachung und Selbstheilung | [neanderfunk-hotfix](#neanderfunk-hotfix) | Zustand des Geräts überwachen, bei Bedarf WLAN-Neustart oder Reboot |
|  | [neanderfunk-linkcheck](#neanderfunk-linkcheck) | Netz um den Knoten prüfen (Nachbarn, Gateway, Anycast) |
|  | [neanderfunk-wifi-blackout](#neanderfunk-wifi-blackout) | WLAN ohne jede Station über Stunden erkennen |
|  | [neanderfunk-weeklyreboot](#neanderfunk-weeklyreboot) | wöchentlicher Reboot |
| WLAN | [neanderfunk-ssid-changer](#neanderfunk-ssid-changer) | Offline-SSID, wenn kein Gateway erreichbar ist |
|  | [neanderfunk-ap-timer](#neanderfunk-ap-timer) | Zeitschaltung für das Client-WLAN |
|  | [neanderfunk-txpowerfix](#neanderfunk-txpowerfix) | Country und HT-Mode je Radio |
|  | [neanderfunk-preserve-wifichannel](#neanderfunk-preserve-wifichannel) | Kanäle über Updates behalten, nach Domainwechsel neu |
|  | [neanderfunk-node-whisperer](#neanderfunk-node-whisperer) | Status in den Beacons (App NodeMonitor) |
| Netzdienste und Daten | [neanderfunk-respondd](#neanderfunk-respondd) | zusätzliche respondd-Daten für Statusseite und Karte |
|  | [neanderfunk-ddhcpd](#neanderfunk-ddhcpd) | verteilter DHCP-Server auf den Knoten |
|  | [neanderfunk-local-dns](#neanderfunk-local-dns) | feste DNS-Namen der Domain, auch ohne Supernode |
|  | [neanderfunk-shoutbox](#neanderfunk-shoutbox) | Chat im Browser auf dem Knoten, in der Domain und über MeshCore |
| Domains | [neanderfunk-domainhelper](#neanderfunk-domainhelper) | Knoten in der Domain halten, aus der ihr Netz kommt |
|  | [neanderfunk-domain-from-legacy](#neanderfunk-domain-from-legacy) | alte Domain beim Umstieg auf Multi-Domain erkennen |
|  | [neanderfunk-nodeplacer](#neanderfunk-nodeplacer) | einzelne Knoten per signiertem Manifest verschieben |
| Upgrade und Migration | [neanderfunk-migrate-updatebranch](#neanderfunk-migrate-updatebranch) | Autoupdater-Branch zurück auf `stable` |
|  | [neanderfunk-legacy-migrate](#neanderfunk-legacy-migrate) | Sprünge von sehr alten Gluon-Ständen |
|  | [neanderfunk-default-hostname](#neanderfunk-default-hostname) | Vorgabe-Hostname mit Modell und node_id |
| Shell | [neanderfunk-banner](#neanderfunk-banner) | Login-Übersicht und Befehle für die Shell |
| Basis für andere Pakete | [neanderfunk-common](#neanderfunk-common) | gemeinsame Bausteine (Prozesssuche, Reboot-Log, Eingriffszähler, Site-Werte) |

<a id="using-this-feed"></a>

## Feed einbinden

Den Feed in die `modules`-Datei der Site eintragen (neben `site.conf`):

```
GLUON_SITE_FEEDS="neanderfunk"
PACKAGES_NEANDERFUNK_REPO=https://github.com/Neanderfunk/packages.git
PACKAGES_NEANDERFUNK_BRANCH=v2026.1.x
PACKAGES_NEANDERFUNK_COMMIT=<commit>
```

`<commit>` durch einen Commit des Branches `v2026.1.x` ersetzen (Gluon
2026.1; für Gluon 2025.1 `v2025.1.x`, für Gluon 2023.2 `v2023.2.x`, für Gluon 2021.1 `v2021.1.x`, jeweils in
`PACKAGES_NEANDERFUNK_BRANCH` und beim Commit). Nutzt die Site schon andere Feeds, `neanderfunk` an das
vorhandene `GLUON_SITE_FEEDS` anhängen statt es zu ersetzen. Den Namen
`community` nicht wiederverwenden, das ist der Feed von
freifunk-gluon/community-packages. Danach die gewünschten Pakete in `site.mk`
oder `image-customization.lua` eintragen.

Mehrere Pakete sind Forks eines community- oder ffac-Pakets und setzen
`CONFLICTS` auf das Original; das Original dann aus der Paketliste nehmen.
`neanderfunk-config-mode-theme` ersetzt Gluons Theme, die Site muss es mit
`'-gluon-config-mode-theme'` abwählen. Welche site.conf-Keys ein Paket liest
und ob es überhaupt welche braucht, steht in seinem README.

## Branches und Stand

Dieser Branch gehört zu **Gluon 2026.1**. Er wurde am 25.12.2026 von
`v2025.1.x` abgezweigt; Unterschiede gibt es nur dort, wo 2026.1 sie nötig
macht, siehe
[docs/gluon-2026.1-kompatibilitaet.md](docs/gluon-2026.1-kompatibilitaet.md).
Im Feld läuft er noch nicht.

**Die Firmware im Feld wird aus `v2025.1.x` gebaut:** Gluon 2025.1, ein
Multi-Domain-Image je Target. Die meisten Knoten im Feld laufen darauf.
Angaben zu Messungen und Prüfungen in den READMEs stammen von dort, wo nichts
anderes steht.
Geräte mit 4 MB Flash (meist zugleich 32 MB RAM, die 4/32-Klasse), für die
es kein neueres Gluon gibt, bleiben auf Gluon 2021.1 (Branch `v2021.1.x`, bei
uns „Sackgasse“, weil es von dort keinen Weg zu einem neueren Gluon gibt). Den Branch `v2023.2.x`
gibt es weiter, er wird aber nicht mehr gebaut.

* **Xiaomi Redmi AX6S und Linksys E8450 (UBI) bekommen Images, aber keinen
  Eintrag im Autoupdater-Manifest:** Ihr Compat-Level springt mit OpenWrt
  24.10 auf 2.0, `sysupgrade` lehnt den Sprung ab. Von 2023.2 kommen sie nur
  per factory.bin auf 2025.1. Die EdgeRouter X sind migriert, ihre Images
  heißen `-ka` und stehen normal im Manifest.
* **`neanderfunk-erx-migrate` fehlt in diesem Branch:** Es gehört zum
  Zwischenimage auf Gluon 2023.2, mit dem die EdgeRouter X migriert wurden.
* **`neanderfunk-mt7915-backlog` fehlt ebenfalls.**
  * Statt Gluons Patch
    `patches/openwrt/0012-mt7915-detect-and-purge-stuck-PLE-queues.patch` (ein
    Gluon-Patch, nicht Teil von OpenWrt 24.10) enthalten unsere Images die
    sechs mt7915-Patches zu Power Save und AQL aus Gluon main (#3673), siehe
    [gluon-patches-hardware](https://github.com/Neanderfunk/gluon-patches-hardware)
    `kernel/mt7915-ps-aql` (adb6e5377cff0c198750ab96849febf54a82ff29).
  * Annahme, nicht gemessen: Diese Patches verhindern zusammen mit den
    mt7915-Recovery-Fixes und mt76 `e5fef138` (Inactivity Polling) das
    Backlog-Problem. Die Auswertung im Feld steht aus.
  * Auf `v2023.2.x` gibt es das Paket noch.
* Punkte, die sich nur auf laufender Hardware klären lassen, stehen in
  [docs/2025.1-regressionstest.md](docs/2025.1-regressionstest.md) („Was der
  Prüfer NICHT abdeckt“).

## Pakete

### Config-Mode und Oberfläche

#### neanderfunk-config-mode-theme

Ersetzt gluon-config-mode-theme: Layout und Stylesheet des Config-Mode,
responsiv bis zur Handybreite, Dark Mode nach Browser-Einstellung,
Freifunk-Farben, nur Systemschriften. Deckt jede Seite des Config-Mode ab. Die
Site muss Gluons Theme abwählen (`'-gluon-config-mode-theme'`). Siehe
[README](neanderfunk-config-mode-theme/README.md).

#### neanderfunk-setup-mode

Der ganze Config-Mode auf einer Seite: oben der Wizard, darunter jedes
Formular aus "Erweiterte Einstellungen" als eingeklappte Gruppe, ein
"Speichern & Neustarten". Entweder sind alle Formulare gültig, oder es wird
nichts geschrieben; geschrieben werden nur geänderte Formulare, der Wizard
zuletzt. Die Formulare bleiben die von Gluon und den Paketen. Braucht
neanderfunk-config-mode-theme. Siehe [README](neanderfunk-setup-mode/README.md).

#### neanderfunk-setup-wifi

Setup-Mode per WLAN: Im Setup-Mode spannt der Knoten ein eigenes WLAN
`setup.gluon_<MAC>` auf, die Portal-Erkennung des Handys öffnet die
Setup-Seite. Start, Verschlüsselung, Key und Timeout per site.conf. Siehe
[README](neanderfunk-setup-wifi/README.md).

#### neanderfunk-status-page

Übersetzungen (de, fr) für die Neanderfunk-Zeilen der Statusseite und das CGI
`/cgi-bin/dyn/gateway-name`, das den Hostnamen eines batman-Gateways
erfragt. Die Zeilen selbst kommen aus den Patches in
[gluon-patches-packages](https://github.com/Neanderfunk/gluon-patches-packages)
(`status-page/`). Siehe [README](neanderfunk-status-page/README.md).

#### neanderfunk-button-bind

Knotenbetreibende können die WLAN-Taste des Routers im Config-Mode mit einer
Funktion belegen (WLAN an/aus, nichts, WLAN-Reset oder ein Nachtmodus, der die
LEDs dunkel lässt). Portiert von ffffm-button-bind, siehe
[README](neanderfunk-button-bind/README.md).

#### neanderfunk-port-roles

Eine Rolle je Netzwerkport statt je Portgruppe:

- Gluons Interface-Sektionen für mehrere Ports (alle LAN-Ports in
  `gluon.iface_lan`) werden bei Bedarf in eine Sektion je Port aufgeteilt.
- Mesh-Modus: gebridgt, isoliert oder mit einer Bridge und einem
  batman-adv-Interface je Port für Switches, die in Hardware nicht isolieren
  können (`auto` wählt).
- Getaggte VLANs je Port mit eigenen Rollen.
- Seite „Ports“ im Config-Mode.

Nur DSA-Ports und getrennte Netzwerkkarten, kein swconfig. Nur Gluon 2025.1. Siehe
[README](neanderfunk-port-roles/README.md).

### Überwachung und Selbstheilung

#### neanderfunk-hotfix

Überwacht den Zustand des Geräts selbst (nicht des Netzes drumherum) und
startet bei Bedarf das WLAN oder den Knoten neu. Erkennt:

- Kernel- und malloc-Probleme auf dem Weg zum Einfrieren
- hostapd, das AP-Interfaces nicht bedient, und DFS-Fehler
- abgestürzte WLAN-Firmware (mt76) und ath10k-Hänger
- eine unplausibel hohe Zahl von tunneldigger-Instanzen
- br-client ohne Adresse aus dem eigenen (ULA-)Präfix der Site
- dauerhaft hohen Load
- respondd oder dropbear, die nicht laufen
- hängendes Ethernet-TX nach einem Transmit Timeout (ab Werk nur geloggt)
- einen Remote-Syslog-Socket mit veralteter Quelladresse

Dazu ein Deadman-Watchdog, der einen ausgefallenen micrond bemerkt.

Jeder Check lässt sich einzeln abschalten, die Reboot-Sperre nach dem Boot
ist einstellbar. Siehe [README](neanderfunk-hotfix/README.md). Das Netz um
den Knoten (fehlendes Gateway, Anycast, Nachbarn, Bridge-Ports) prüft
neanderfunk-linkcheck.

#### neanderfunk-linkcheck

Prüft das Netz um den Knoten herum:

- ein Interface, das 2 oder mehr Nachbarn hatte und alle verloren hat
- ein batman-Interface oder eine Bridge, die verschwunden ist
- ein Port, der aus seiner Bridge gefallen ist
- ein verschwundener VPN-Uplink, mit eigenen Stufen ohne WLAN-Neustart
  (`mesh_vpn`)
- ein Mesh-Interface, das nicht in batman hängt (`mesh_batman`)
- kein batman-Gateway in Reichweite
- eine nicht mehr erreichbare IPv6-Anycast-Adresse
- ein verlorenes öffentliches IPv6-Präfix (`public_prefix`)
- ein einzelner 802.11s-Peer, der keinen Unicast mehr beantwortet
  (`mesh_peer_unicast`, nur dieser Stationseintrag wird gelöscht)

Eskaliert vom WLAN-Neustart bis zum Reboot; jeder Check ist einzeln
schaltbar. Siehe [README](neanderfunk-linkcheck/README.md).

#### neanderfunk-wifi-blackout

Erkennt einen WLAN-Blackout: Die Radios sind an, aber am ganzen Knoten ist
keine einzige Station assoziiert, weder Client noch Mesh-Nachbar, und das
seit Stunden. Dann startet es das WLAN neu und rebootet, wenn das nicht
hilft. Es ist der einzige Check hier ohne die Regel „erst scharf, wenn der
gesunde Zustand einmal da war“; deshalb fängt nur er ein Radio, das von
Anfang an kaputt ist. Auf keinen Chipsatz beschränkt. Hieß früher
`neanderfunk-ath9kblackout`; warum der Name und drei Fehler weg mussten, steht
im [README](neanderfunk-wifi-blackout/README.md).

#### neanderfunk-weeklyreboot

Wöchentlicher Reboot am Donnerstagmorgen zu einer zufälligen Zeit zwischen
3:15 und 6:00 Uhr. Siehe [README](neanderfunk-weeklyreboot/README.md).

### WLAN

#### neanderfunk-ssid-changer

Schaltet auf eine Offline-SSID um, wenn der Knoten kein Gateway erreicht,
damit sich Clients nicht in ein WLAN ohne Internet einbuchen. Im Config-Mode
abschaltbar. Siehe [README](neanderfunk-ssid-changer/README.md).

#### neanderfunk-ap-timer

Zeitschaltung für das Client-WLAN (täglich, wöchentlich, monatlich), Mesh
bleibt an. Seite im Config-Mode. Fork von `ff-ap-timer` und `ff-web-ap-timer`,
in ein Paket zusammengelegt. Siehe [README](neanderfunk-ap-timer/README.md).

#### neanderfunk-txpowerfix

Setzt je Radio die Country (DE/JP/TW/US) passend zu den eingestellten
Kanälen und den breitesten HT-Mode. Legt die Sendeleistung nicht mehr fest und
entfernt einmal je Knoten vorhandene feste Werte (behalten mit
`gluon.wireless.preserve_txpower=1`). Nur Konfiguration, kein WLAN-Neustart.
Siehe [README](neanderfunk-txpowerfix/README.md).

#### neanderfunk-preserve-wifichannel

Macht `wifi24.preserve_channels` aus der site.conf zur Vorgabe für Gluons
uci-Option `gluon.wireless.preserve_channels`; Gluon selbst hat den Site-Key
nie gelesen. Setzt die Option, wo sie fehlt (bei Neuinstallationen, sobald der
Wizard des Config-Mode durch ist), lässt ein vorhandenes 0 oder 1 in Ruhe und
übernimmt die Kanäle der Site einmal nach einem Site- oder Domainwechsel, die
5-GHz-Kanäle einmal nach einem Wechsel auf Outdoor. Siehe
[README](neanderfunk-preserve-wifichannel/README.md).

#### neanderfunk-node-whisperer

Kodiert Statusinformationen in die Beacons der Client-WLANs, auslesbar mit der
App NodeMonitor. Fork von `ffda-node-whisperer` mit zwei lokalen Korrekturen:
Eine fehlende Domain wird auf Single-Domain-Firmware nicht mehr alle 30
Sekunden als Fehler ins Syslog geschrieben, und das Byte, das die App als
„Gateway“ anzeigt, trägt jetzt den TQ des tatsächlich gewählten
batman-Gateways statt des TQ eines mesh-vpn-Nachbarn. Ein Knoten, der über
WLAN oder LAN mesht, galt sonst als „Gateway nicht erreichbar“. Datenformat
der Beacons und App bleiben unverändert. Der Upstream-Commit ist gepinnt, unsere Änderungen liegen
als Patches daneben; siehe [README](neanderfunk-node-whisperer/README.md)
samt Backport-Anleitung.

### Netzdienste und Daten

#### neanderfunk-respondd

respondd-Modul in C, ergänzt den Abschnitt `neanderfunk`:

- nodeinfo: CPU-Modell, Flashgröße, BIOS, preserve_channels
- statistics: Kanal, HT-Mode, SSID und Sendeleistung je Radio (laufende
  Werte), Zähler der Offline-SSID, Link/Speed/Duplex und Kabelhinweis je
  Ethernet-Port, Speicherdruck, Temperaturen, ddhcpd, domainhelper, Eingriffe
  der Checks (WLAN-Neustarts, Reboots)

Das sind die Werte, die die Statusseite über Gluons respondd hinaus zeigt. Siehe
[README](neanderfunk-respondd/README.md).

#### neanderfunk-ddhcpd

Verteilter DHCP-Server auf den Knoten: Die Knoten einer Domain teilen sich
einen IPv4-Bereich in Blöcken und vergeben Adressen an ihre eigenen Clients.
Daemon aus unserem Fork https://github.com/Neanderfunk/ddhcpd (Node-ID, eine
Lease je Client, NAK für Leases anderer Clients, kürzere Lernphase), Paket nach
`ffgraz-ddhcpd` aus den Gluon community packages. Alles je Domain
(`ddhcpd = { ... }`: Bereich, Client-Präfix für die Netzmaske, Router, DNS,
MTU), ab Werk aus, die Domain schaltet es ein. Siehe
[README](neanderfunk-ddhcpd/README.md).

#### neanderfunk-local-dns

Der dnsmasq des Knotens beantwortet feste Namen der Domain selbst, auch ohne
Verbindung zum Supernode. Die Namen stehen je Domain in
`neanderfunk_local_dns`, ohne den Schlüssel tut das Paket nichts. Siehe
[README](neanderfunk-local-dns/README.md).

#### neanderfunk-shoutbox

Chat im Browser, ohne Internet nutzbar: ein Bereich auf diesem Knoten, einer
für alle Shoutboxen der Domain (Domainfunk, ohne Server). Mit einem
MeshCore-Modul (USB-Companion) am Knoten kommen MeshCore-Kanäle dazu. Neu und
noch in Erprobung. Eingeschaltet, wo das Paket installiert ist, abschaltbar per
site.conf (`shoutbox`) oder uci. Siehe [README](neanderfunk-shoutbox/README.md).

### Domains

#### neanderfunk-domainhelper

Hält Knoten in der Domain, aus der ihr Netz kommt. Vier Teile, alle in Shell:
`bridge`
erkennt Domain-Brücken am LAN-Mesh (mit `mesh.vxlan = false` verschmelzen zwei
Domains, sobald ein Kabel sie verbindet) und trennt sie zur Laufzeit, wenn
beide Seiten einen eigenen Uplink haben. `follow` wechselt einen Knoten ohne
eigenes VPN in die Domain, aus der sein Netz kommt. `island` holt eine Insel
ohne Gateway auf ein WLAN-Mesh in Reichweite. `locate` meldet in der
Halteverbots-Domain (`25_hvb`, Startdomain neuer Knoten im Multi-Domain-Image)
die umgebenden WLANs an den Locator und wechselt am Kabel
in die Domain des Nachbarn. Siehe [README](neanderfunk-domainhelper/README.md).

#### neanderfunk-domain-from-legacy

Erkennt beim ersten Upgrade von einer Single-Domain- auf eine
Multi-Domain-Firmware die alte Domain eines Knotens und setzt
`gluon.core.domain`, bevor Gluon den Knoten in die `default_domain` steckt.
Siehe [README](neanderfunk-domain-from-legacy/README.md).

#### neanderfunk-nodeplacer

Verschiebt einzelne Knoten in eine andere Domain derselben Community,
gesteuert über ein signiertes Manifest auf den Firmware-Servern der Community
(dieselben Signier-Tools und Keys wie beim Autoupdater-Manifest). Ein Knoten,
der seine eigene Node-ID darin findet, wechselt entweder lokal die Domain
(Multi-Domain-Firmware) oder installiert über den regulären Autoupdater die
Firmware der Ziel-Domain. Siehe [README](neanderfunk-nodeplacer/README.md),
Entwurf und Entscheidungen in `neanderfunk-nodeplacer/docs/`. Bis 18.09.2026
außerhalb des Feeds entwickelt, seitdem hier gepflegt.

### Upgrade und Migration

#### neanderfunk-migrate-updatebranch

Upgrade-Skript, das Knoten von den Autoupdater-Branches `experimental`,
`broken`, `beta` und den l2tp-Varianten auf `stable` zurückstellt und die
uci-Sektionen der nicht mehr gebauten Branches löscht. Siehe [README](neanderfunk-migrate-updatebranch/README.md).

#### neanderfunk-legacy-migrate

Upgrade-Skripte für Sprünge von sehr alten Ständen (Gluon 2014.4 bis 2017.1)
direkt auf 2025.1 oder 2026.1, deren Konfigurationsmigrationen Gluon über die Jahre entfernt hat; auf x86
dazu eine dauerhafte Bindung von LAN/WAN an die Netzwerkkarte, auf dem
TL-WR1043ND v4 die Korrektur einer falsch gespeicherten MAC. Siehe
[README](neanderfunk-legacy-migrate/README.md).

#### neanderfunk-default-hostname

Neue Knoten heißen beim ersten Start `<hostname_prefix><Modell>-<letzte 4 Zeichen
der node_id>`, etwa `dias-WDR3600-1b8c`. Braucht den Patch
`hostname/default-hostname` aus
[gluon-patches-packages](https://github.com/Neanderfunk/gluon-patches-packages). Siehe
[README](neanderfunk-default-hostname/README.md).

### Shell

#### neanderfunk-banner

Ersetzt Banner und Profil der Shell: Beim Login zeigt `nodestatus` eine
Übersicht über Knoten, Domain, Firmware, Radios, Mesh, Ports und Uplink, dazu
kommen Befehle für den Betrieb (`help`, `channel`, `domainswitch`, `vpn`,
`flash`, `offlinescan` und weitere). Siehe
[README](neanderfunk-banner/README.md).

### Basis für andere Pakete

#### neanderfunk-common

Bausteine, die mehrere Pakete dieses Feeds brauchen, etwa eine Prozesssuche,
die sich selbst nie findet. Siehe [README](neanderfunk-common/README.md).

## Weitere Doku

- Wie Gluons `gluon-reconfigure` arbeitet und worauf sich die
  Upgrade-Skripte dieses Feeds verlassen:
  [docs/gluon-reconfigure.md](docs/gluon-reconfigure.md).
- Welche Geräte im Feld ihre LAN-Ports per DSA und welche per swconfig
  ansteuern und ob Gluon 2025.1 daran etwas ändert:
  [docs/feldgeraete-dsa-swconfig.md](docs/feldgeraete-dsa-swconfig.md).
- Flash und RAM der Geräte im Feld, gruppiert danach, wie bald ein
  Gluon-Release sie fallen lassen könnte:
  [docs/feldgeraete-flash-ram.md](docs/feldgeraete-flash-ram.md).
- Was jedes Paket dieses Feeds an Flash (xz im squashfs) und RAM zur Laufzeit
  kostet, als Schätzung für die Paketauswahl:
  [docs/platzbedarf.md](docs/platzbedarf.md), dazu der Abschnitt
  „Platzbedarf“ in jedem Paket-README.
- Fallen für Shell-Pakete zur Laufzeit (in busybox fehlende Tools wie `od`
  und `pkill`, busybox-`sort` ignoriert `-o`, `-t` und `-k` stillschweigend,
  `ifdown <name>_mesh` löscht das Interface, sodass nur `ifup <name>` es
  zurückholt, Bridge-Ports per `brctl showmacs`, ebtables je Port):
  [docs/gluon-laufzeit-fallen.md](docs/gluon-laufzeit-fallen.md).
- `sysupgrade` aus einem Skript aufrufen: per exec und danach nichts mehr
  tun. Es kehrt zurück, sobald es an procd übergeben hat, Sekunden bevor
  stage2 das Image liest; jedes Aufräumen danach macht das Upgrade kaputt:
  [docs/sysupgrade-aus-skripten.md](docs/sysupgrade-aus-skripten.md).
- Was sich für diese Pakete mit einem Multi-Domain-Image (eine Firmware für
  alle Domains) ändert, als Checkliste für die Abnahme:
  [docs/multidomain-abnahme.md](docs/multidomain-abnahme.md).
- Ob `autoupdater` und `nodeplacer-fetch` feindliche Manifest-Responses
  (überlange Zeilen, endlose Antworten, zu viele Signaturen, HTML) schnell
  abweisen: Kriterien, Anlässe und ein Prüfskript für den Knoten, fester
  Teil jedes Testlaufs vor einem Release:
  [docs/manifest-haertung-pruefung.md](docs/manifest-haertung-pruefung.md).
- Pakete prüfen, bevor sie in den Feed kommen, vor allem übernommene:
  Checkliste für Herkunft, Code, Zusammenspiel und Tests, aus den Fehlern der
  Durchsicht vom 22.12.2026:
  [docs/paket-pruefung.md](docs/paket-pruefung.md).
- Wechsel der Gluon-Version: Log-Muster und ausgewertete Befehlsausgaben
  prüfen, mit Sammelskript:
  [docs/versionswechsel-pruefung.md](docs/versionswechsel-pruefung.md).

## Für Paket-Autor*innen: Kommentare in Shell-Skripten

Gluon minifiziert nur Lua unter `luasrc/` (luasrcdiet). Alles unter `files/`
käme sonst mitsamt Kommentaren ins Image. Jedes Paket-Makefile bindet direkt
nach `gluon.mk` die [neanderfunk.mk](neanderfunk.mk) ein; nach der
Installation läuft damit
[scripts/strip-shell-comments](scripts/strip-shell-comments), das ganze
Kommentarzeilen und Leerzeilen aus allen Shell-Dateien des Pakets entfernt.
Es beachtet Quotes, `$( ... )` und Heredocs, behält Shebang und SPDX-Zeilen,
lässt `etc/config/` in Ruhe und fällt auf das Original zurück, wenn `sh -n`
danach scheitert. Ein Paket mit eigenem `define Package/<name>/install` ruft
am Ende dieses Blocks `$(call NfStripShell,$(1))` auf. Das ersetzt das frühere
`gluonShellDiet.sh` je Paket.

## Für Paket-Autor*innen: Version bei jeder Änderung erhöhen

Wer etwas an einem Paket ändert, erhöht im selben Commit `PKG_VERSION`, oder
`PKG_RELEASE`, wenn das Paket eine hat. Das gilt für jede Änderung, die im
fertigen Paket ankommt, nicht für README und Tests. apk erkennt ein Update nur
an der höheren Version: Bei gleicher Nummer und anderem Inhalt meldet es nichts
zu tun, und der Knoten behält die alte Fassung.

Am Knoten immer mit Paketnamen aktualisieren, `apk upgrade <paket>`. Das fasst
nur dieses eine Paket an, `apk add -u <paket>` auch seine Abhängigkeiten.
