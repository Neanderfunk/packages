neanderfunk-ap-timer
====================

Zeitschaltung für das Client-WLAN mit drei Modi (täglich, wöchentlich,
monatlich). Sie schaltet die `client_radio*`-Interfaces ein und aus, lässt
aber Mesh und privates WLAN in Ruhe. Die Seite im Config-Mode (Erweiterte
Einstellungen, „AP-Timer“) richtet den täglichen Plan ein; Wochen- und
Monatspläne gehen nur über uci (siehe unten).

Geschaltet wird jedes vorhandene `client_radioN` (auch ein drittes Radio) und
das OWE-BSS daneben (`owe_radioN`). Das OWE-BSS geht mit seinem Client-AP aus,
kommt aber nur wieder an, wenn die Offline-SSID des ssid-changer nicht aktiv
ist. Alles als uci-Delta ohne Commit. Angewendet wird es mit `wifi reconf` unter dem
WLAN-Lock, den sich ap-timer mit ssid-changer, hotfix und linkcheck teilt
(`/var/lock/neanderfunk-wifi.lock`). Ein bloßes `wifi` würde alle Radios
herunter- und wieder hochfahren, Mesh eingeschlossen.

Geschaltet wird erst, wenn ntp die Uhr seit dem Boot gestellt hat (Marker
`/tmp/ap-timer.clock-synced`, gesetzt aus `/etc/hotplug.d/ntp`). Die meisten
Router haben keine RTC und starten mit einer falschen Uhrzeit; träfe die eine
Ausschaltzeit, bliebe das Client-WLAN bis zur nächsten Einschaltzeit aus.
Ohne ntp schaltet der Timer also gar nicht, das Client-WLAN bleibt an. Dasselbe
gilt nach einem Reboot in der Aus-Zeit: Das Client-WLAN ist an bis zur nächsten
Ausschaltzeit.

site.conf
---------

```lua
ap_timer = {
  web = true,   -- Seite im Config-Mode zeigen (optional, Vorgabe true)
},
```

Mit `web = false` ist die Seite versteckt, außer auf Knoten, auf denen der
Timer schon eingeschaltet ist; dort lässt er sich weiterhin abschalten.

/etc/config/ap-timer
--------------------

**ap-timer.settings.enabled:**
- `0` schaltet den ap-timer ab (Vorgabe)
- `1` schaltet den ap-timer ein

**ap-timer.settings.type:**
- `day`, $day = all
- `week`, $day = [Mon|Tue|Wed|Thu|Fri|Sat|Sun]
- `month`, $day = [01-31]

**ap-timer.$day.on:**
- Liste der Uhrzeiten, zu denen das WLAN eingeschaltet wird

**ap-timer.$day.off:**
- Liste der Uhrzeiten, zu denen das WLAN ausgeschaltet wird

### Beispiel
```
config ap-timer 'settings'
	option enabled '1'
	option type 'week'

config week 'Sun'
	list on '06:00'
	list off '23:00'
```

Herkunft und Unterschiede zu den Originalen
------------------------------------------

Fork von `ff-ap-timer` und `ff-web-ap-timer` aus den Gluon community packages
(Commit `91e5fa8`), zu einem Paket zusammengelegt.

* Ein Paket statt zwei; `CONFLICTS` mit `ff-ap-timer` und `ff-web-ap-timer`.
  Die uci-Konfiguration heißt weiter `ap-timer`, bestehende Pläne überleben
  also den Wechsel.
* `000-neanderfunk-ap-timer`: Der Timer schaltet die Client-APs nur als nicht
  committetes uci-Delta. `gluon-reconfigure` committet zuerst alles
  (`001-reset-uci`), und `320-gluon-client-bridge-wireless` übernimmt
  `disabled` aus den vorhandenen `client_radio*`; ein Reconfigure während der
  Aus-Zeit hat deshalb früher „aus“ dauerhaft gespeichert. Dieses Skript
  verwirft die Laufzeit-Deltas des Timers vor `001-reset-uci`; ein Reconfigure in der
  Aus-Zeit verhält sich jetzt wie ein Reboot in der Aus-Zeit (Client-WLAN an
  bis zur nächsten Ausschaltzeit).
* Der Cron-Eintrag startet den Lua-Worker nur, solange
  `ap-timer.settings.enabled` 1 ist (vorher eine Prüfung per `uci`); sonst tut
  der Worker ohnehin nichts. Auf 64-MB-Geräten wie dem Archer C25 kann der
  Page Cache Lua nicht von einer Minute zur nächsten halten, jeder Start kam
  also aus dem Flash: 450 bis 900 ms jede Minute, jetzt etwa 100 ms für die
  Prüfung.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 2 KB im squashfs (xz).
- **RAM, dauerhaft:** nichts.
- **RAM, kurzzeitig:** ein `uci get` je Minute; nur wenn eingeschaltet auch `/usr/sbin/ap-timer` (Lua, unter 1 s, geschätzt 0,3 bis 0,5 MB eigener Speicher).

Lizenz
------

BSD-2-Clause, siehe `LICENSE`.
