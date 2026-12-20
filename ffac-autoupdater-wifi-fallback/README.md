# ffac-autoupdater-wifi-fallback

**Neanderfunk-Feed, Branch v2021.1.x (Sackgasse, OpenWrt 19.07):** Kopie von
freifunk-gluon/community-packages 1493e17 (BSD-2-Clause, siehe LICENSE).
Einzige Änderung: keine Dependency auf gluon-state-check (gibt es in Gluon
2021.1 nicht); dessen Prüfung `has_default_gw4` (batman-Gateways gelistet oder
gw_mode server) steht direkt im Code. Getestet auf einem TL-WR841N v9:
Lua-Module vorhanden, Scan über den Namen des Radios, Update-Hosts,
Gateway-Prüfung, respondd-Modul (mit dem SDK von 19.07 gebaut) lädt. Den
Fallback selbst (-f) hat der Testknoten nicht ausgeführt, er hätte geflasht.

Hat ein Knoten keine Verbindung zum Mesh, weder über WLAN-Mesh noch über das
Mesh-VPN, lässt er sich nicht per `autoupdater` aktualisieren. Dafür wurde der
*wifi-fallback* entwickelt. Er prüft stündlich, ob der Knoten Teil eines voll
funktionierenden Mesh ist. Wenn nicht, verbindet sich der Knoten mit einem
sichtbaren "Freifunknetz" und versucht als WLAN-Client ein Update zu laden,
indem er `autoupdater -f` ausführt.

Laut upstream läuft das ab Gluon/OpenWrt v2022.x (diese Kopie läuft auf
Gluon 2021.1, siehe oben).

## Verhalten laut Code (Neanderfunk, 07.10.2026)

Ausführlich, mit Praxistest und Zeitablauf:
[docs/autoupdater-wifi-fallback.md im Branch v2025.1.x](https://github.com/Neanderfunk/packages/blob/v2025.1.x/docs/autoupdater-wifi-fallback.md).
Der Code dieser Kopie ist bis auf die eingebaute Gateway-Prüfung derselbe.

Kurz, und wo die Beschreibung oben ungenau ist:

- **Wann:** stündlich, 10 Minuten nach der Minute des Autoupdaters
  (`510-autoupdater-wifi-fallback` schreibt `/usr/lib/micron.d/autoupdater-wifi-fallback`).
  Nur mit `enabled=1` **und** eingeschaltetem Autoupdater, und erst ab 1 h
  Uptime.
- **„Offline“** heißt: kein Gateway (`has_default_gw4`) **und** kein Mirror-Host
  des Branches antwortet auf `ping`. Ein Mesh-Nachbar ohne Gateway zählt nicht.
- **Zeitgrenze:** Der erste Offline-Lauf merkt sich die Uhrzeit
  (`unreachable_since`, nur `uci save`, also im RAM; ein Neustart setzt sie
  zurück). Fallback, wenn **mehr als** 2 h vergangen sind. Weil der Lauf
  stündlich zur selben Minute kommt, ist das meist erst der Lauf 3 h nach dem
  Vermerk.
- **Fallback:** `wifi down`, Scan je Radio nach SSIDs mit „freifunk“ (Groß/klein
  egal, also auch „Freifunk verschluesselt“, nicht aber `FF_Offline_...`), je
  Treffer offener `iw connect`, DHCP/DHCPv6 auf `fallback_if`, dann
  `autoupdater -f -b <branch>`. Der Rückgabewert wird nicht ausgewertet: ohne
  Update werden alle Treffer nacheinander versucht, danach `wifi up`, und das
  wiederholt sich jede Stunde.
- `network.fallback`/`fallback6` stehen dauerhaft in der Konfiguration (von
  `510` angelegt), im Normalbetrieb ohne Gerät.
- `autoupdater-wifi-fallback -f` überspringt Vorbedingungen und Zeitgrenze und
  **flasht**, wenn es ein Image gibt.

Praxistest unter Gluon 2025.1 am 06.10.2026 (TL-WR1043ND v2): erster
Offline-Vermerk 19:59:26, Fallback 22:59:06, um 23:02:26 lief die neue Firmware
mit erhaltener Konfiguration. Unter 2021.1 wurde der Fallback selbst nicht
ausgelöst.

## /etc/config/autoupdater-wifi-fallback

**autoupdater-wifi-fallback.settings.enabled:**
- `0` schaltet den Fallback ab
- `1` schaltet den Fallback ein

### Beispiel
```
config autoupdater-wifi-fallback 'settings'
	option enabled '1'
```

## Credits

Upstream enthält gluon-state-check von tecff, um unabhängig vom
Mesh-Protokoll zu sein (in dieser Kopie durch die eingebaute Prüfung
ersetzt), und nutzt das wpa-supplicant-mini von upstream, um die neue Version zu
unterstützen. Ursprünglich von ffho als `ffho-autoupdater-wifi-fallback`
geschrieben.
