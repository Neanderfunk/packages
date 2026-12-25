# Neanderfunk-Pakete gegen Gluon 2026.1

Prüfung am Quelltext vom 25.12.2026: Gluon 2025.1 (`ac283dfb`) gegen
`v2026.1` (`02a62062`), dazu OpenWrt 24.10 gegen 25.12. **Noch kein Image
gebaut, nichts auf einem Knoten mit 2026.1 gelaufen.** Was nur dort zu klären
ist, steht am Ende.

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

## Geprüft, passt ohne Änderung

- **x86-Namen `enpXsY`/`enxXXXXXX`:** `neanderfunk-legacy-migrate` bindet an
  MAC und Gerätepfad, nicht an den Namen (siehe dessen README).
  `neanderfunk-port-roles` und `portrole` nehmen jeden Portnamen. Eine
  vorhandene Sektion behält ihren Namen: `gluon.iface_eth2` heißt weiter so,
  zeigt aber auf `enp3s0`, und `portrole eth2 <rolle>` gilt weiter.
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

- Setup-Mode: AP, Portal, Tastendruck, Timeout und das Ende nach 24 h.
- x86 mit zwei und mehr Karten: Sprung von 2025.1, Rollen bleiben an der Karte.
- `check_hostapd.sh` und `ssid-changer` mit den ucode-WLAN-Skripten.
- Speicherbedarf auf 64-MB-Geräten.
