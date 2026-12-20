# Neanderfunk Packages, Branch v2021.1.x (Sackgasse)

Dieser Branch gehört zu **Gluon 2021.1** (OpenWrt 19.07), der "Sackgasse" für
Geräte mit 4 MB Flash oder 32 MB RAM, für die es kein neueres Gluon gibt. Die
übrigen Knoten laufen auf Gluon 2025.1 aus Branch `v2025.1.x`.

Entstanden am 04.10.2026 aus `v2020.1.x` des Eulenfunk-Feeds, Stand `cd24c70`
(den pinnte der Build der Sackgasse bis dahin). Seitdem sind die meisten
Pakete Ports der Fassungen aus `v2025.1.x`, angepasst an OpenWrt 19.07 und
swconfig; die Unterschiede stehen jeweils oben in der README des Pakets.

<a id="using-this-feed"></a>

## Feed einbinden

Den Feed in die `modules`-Datei der Site eintragen (neben `site.conf`):

```
GLUON_SITE_FEEDS="neanderfunk"
PACKAGES_NEANDERFUNK_REPO=https://github.com/Neanderfunk/packages.git
PACKAGES_NEANDERFUNK_BRANCH=v2021.1.x
PACKAGES_NEANDERFUNK_COMMIT=<commit>
```

`<commit>` durch einen Commit des Branches `v2021.1.x` ersetzen. Nutzt die
Site schon andere Feeds, `neanderfunk` an das vorhandene `GLUON_SITE_FEEDS`
anhängen, statt es zu ersetzen. Danach die gewünschten Pakete in `site.mk`
oder `image-customization.lua` eintragen.

## Kommentare in Shell-Skripten

Gluon verkleinert nur Lua unter `luasrc/` (luasrcdiet). Alles unter `files/`
käme sonst samt Kommentaren ins Image, und auf den 4/32-Geräten dieses
Branches zählt jedes KB Flash. Jedes Makefile eines Pakets bindet direkt nach
`gluon.mk` die Datei [neanderfunk.mk](neanderfunk.mk) ein; die lässt nach der
Installation [scripts/strip-shell-comments](scripts/strip-shell-comments)
laufen, das ganze Kommentar- und Leerzeilen aus allen Shell-Dateien des
Pakets entfernt. Es achtet auf Quotes, `$( ... )` und Heredocs, behält
Shebang und SPDX-Zeilen, lässt `etc/config/` in Ruhe und nimmt das Original,
wenn danach `sh -n` scheitert. Ein Paket mit eigenem
`define Package/<name>/install` beendet es mit `$(call NfStripShell,$(1))`.
Dasselbe Skript wie auf v2025.1.x; es ersetzt das frühere `gluonShellDiet.sh`
je Paket, das nur feste Dateilisten kannte und fünf Pakete ganz übersah.
neanderfunk-nodeplacer wird generiert und hat keine Shell-Dateien, es bleibt
außen vor.

## Pakete

Einzelheiten in der README des jeweiligen Pakets.

### Betrieb und Selbstheilung

- **neanderfunk-hotfix**: Checks für den Zustand des Geräts selbst
  (Treiberfehler, tunneldigger-Instanzen, hostapd, respondd/dropbear weg,
  ath10k, Remote-Syslog) und ein Deadman-Watchdog für micrond; WLAN-Restart
  oder Reboot.
- **neanderfunk-linkcheck**: Checks für das Netz um den Knoten (Mesh-Nachbarn
  auf WLAN und LAN, Bridges, Gateway, IPv6-Anycast); seit Version 3 auch die
  Abhilfe für den Block-Ack-Fehler im Mesh von mac80211.
- **neanderfunk-wifi-blackout**: WLAN-Restart und danach Reboot, wenn stundenlang
  auf dem ganzen Knoten keine einzige Station verbunden ist.
- **neanderfunk-weeklyreboot**: wöchentlicher Reboot donnerstags früh zwischen
  3:15 und 6:00 Uhr.
- **neanderfunk-common**: gemeinsame Hilfen (Prozesssuche ohne die eigene
  Prozesskette, gemeinsames Reboot-Log) für hotfix und linkcheck.

### Updates und Migration

- **ffac-autoupdater-wifi-fallback**: Kopie aus community-packages; ein Knoten
  ohne Mesh holt sich sein Update als WLAN-Client über ein anderes
  Freifunknetz.
- **neanderfunk-migrate-updatebranch**: setzt alte Autoupdater-Branches auf
  `sackgasse` und räumt verwaiste Branch-Sektionen weg.
- **neanderfunk-legacy-migrate**: holt Konfigurationen alter Gluon-Versionen
  (2015.1 bis 2020.x) beim Sprung auf 2021.1 nach.
- **neanderfunk-nodeplacer**: verschiebt einzelne Knoten per signiertem
  Manifest in eine andere Domain (in der Sackgasse über die Firmware der
  Ziel-Domain).

### WLAN

- **neanderfunk-ssid-changer**: schaltet die SSID auf eine Offline-SSID, damit
  Clients sich nicht mit einem Knoten ohne Netz verbinden.
- **neanderfunk-preserve-wifichannel**: hält die WLAN-Kanäle über Updates und
  setzt sie nach einem Wechsel von Site oder Domain einmal neu.
- **neanderfunk-txpowerfix**: Country je Radio aus den Kanälen, htmode,
  entfernt einmal festgepinnte txpower-Werte.

### Anzeige und Config-Mode

- **neanderfunk-banner**: Login-Banner mit `nodestatus` und Befehle wie
  `nodeinfo`, `switch0`, `vpn`, `reconf`.
- **neanderfunk-respondd**: respondd-Modul für Hardware, Radios,
  Offline-SSID, Ethernet-Links, Speicherdruck und Temperaturen.
- **neanderfunk-status-page**: `cgi-bin/dyn/gateway-name` für die Statusseite,
  der Hostname des batman-Gateways, per respondd beim Gateway erfragt. Die
  Seite selbst patcht gluon-patches-packages v2021.1.x
  (`status-page/statuspage-neanderfunk`).
- **neanderfunk-config-mode-theme**: Theme für den Config-Mode, responsiv,
  mit Dark Mode; ersetzt `gluon-config-mode-theme`.
- **neanderfunk-setup-mode**: Config-Mode auf einer Seite, Wizard und
  erweiterte Einstellungen mit einem Speichern.
- **neanderfunk-setup-wifi**: Setup-WLAN `setup.gluon_<MAC>` im Config-Mode,
  über die site.conf einstellbar.
- **neanderfunk-button-bind**: Funktion der WLAN-Taste im Config-Mode
  wählbar.

### Altpakete aus dem Eulenfunk-Feed

Beide stehen in keiner Site der Sackgasse.

- **eulenfunk-ch13to9**: schiebt Radios beim Firmware-Update einmalig von
  Kanal 13 auf 9, auch wenn die Kanäle gehalten werden sollen.
- **gluon-wificheck**: WLAN-Nachbarcheck für IBSS/Ad-hoc; von
  neanderfunk-linkcheck abgelöst.
