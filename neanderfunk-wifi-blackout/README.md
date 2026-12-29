neanderfunk-wifi-blackout
=========================

Erkennt einen WLAN-Blackout und startet dann das WLAN neu, notfalls den
Knoten. Blackout heißt: Die Radios sind an und sehen aus Sicht des Treibers gesund aus, aber **am
ganzen Knoten ist keine einzige Station assoziiert**, kein Client, kein
Mesh-Nachbar, und das seit Stunden. Von selbst erholt sich nichts, weil nichts
im System das für einen Fehler hält.

Bewertet wird der Knoten als Ganzes, nicht je Radio: Ein Interface mit einer
Station reicht, und der Knoten gilt als gesund. Je Radio wäre ein 5-GHz-Radio
ohne Clients ein dauerhafter Fehlalarm, denn viele Clients können nur 2.4 GHz.

Was es tut
----------

![Ist 171 Minuten lang keine Station verbunden und laufen die Radios seit mindestens 281 Minuten, startet das Paket das WLAN neu. Ist 281 Minuten später immer noch keine da, startet es den Knoten neu.](docs/bilder/ablauf.svg)

1. Alle `stepsize` Minuten (der Cron-Eintrag kommt vom Upgrade-Skript und
   folgt `stepsize`) jedes aktivierte WLAN-Interface nach seinen
   assoziierten Stationen fragen. Irgendwo eine Station → der Knoten ist
   gesund, der Zeitstempel wird erneuert.
2. Länger als `blackoutwait` nirgends eine Station, und das letzte Radio ist
   seit mindestens `resetwait` oben → WLAN neu starten.
3. Nach `restarts_before_reboot` WLAN-Neustarts (Vorgabe 1), frühestens
   `resetwait` Minuten nach dem letzten, immer noch nichts → Reboot. Im Feld
   hat in einigen dieser Fälle nur ein Reboot geholfen.

Ist ein Client-WLAN nur zur Laufzeit abgeschaltet (uci-Delta, etwa vom
ap-timer), zählt die Zeit nicht: Ohne Client-WLAN heißt „keine Station“
nichts, und ein Reboot schaltete es wieder ein. Danach beginnt die Wartezeit
neu. Ist das Client-WLAN dauerhaft abgeschaltet (mit `uci commit`), gilt die
Ausnahme nicht: Dann zählen die übrigen Interfaces wie sonst.

`resetwait` ist der Mindestabstand zwischen zwei solchen Aktionen. Der
Zeitstempel wird außerdem zurückgesetzt, sobald ein Radio hochkommt; ein frisch
konfiguriertes Radio wird also nie bewertet, bevor es eine Chance hatte.

site.conf
---------

Alles optional; die Werte in eckigen Klammern sind die eingebauten Vorgaben.

```lua
  wifi_blackout = {
    blackoutwait = 171,  -- [171] Minuten ohne jede Station, bevor etwas passiert
    resetwait    = 281,  -- [281] Minuten Mindestabstand zwischen zwei Aktionen
    stepsize     = 10,   -- [10]  Minuten zwischen zwei Prüfungen (Cron-Takt)
  },
```

Der alte Block `ath9kblackout = { ... }` wird zur Laufzeit weiter gelesen; eine
Site, die noch nicht umgestellt ist, läuft also unverändert weiter.

Je Knoten
---------

```
uci set wifi_blackout.settings.disabled='1'             # aus
uci set wifi_blackout.settings.restarts_before_reboot='2'  # Vorgabe 1
uci set wifi_blackout.settings.check_uptime_min='10'    # Vorgabe 5
uci commit wifi_blackout
```

Der Log-Tag ist `neanderfunk-wifi-blackout`, und jede Aktion nennt ihren Grund;
`logread -f` zeigt also, was entschieden wurde.

Warum es neben den anderen Checks existiert
-------------------------------------------

Jeder andere Check in diesem Feed wird erst scharf, wenn er seit dem Boot
mindestens einmal den gesunden Zustand gesehen hat: `no_wifi_clients` nach dem
ersten Client, `mesh_neighbours` und `bsses` nach zwei Nachbarn bzw. Netzen.
Diese Regel („erst scharf, wenn der gesunde Zustand einmal da war“) ist Absicht
und verhindert, dass ein Knoten, der zu Recht allein ist, eskaliert. Sie macht aber alle diese Checks **blind für ein
Radio, das vom ersten Moment an kaputt ist**: Der gesunde Zustand tritt nie
ein, also werden sie nie scharf.

Diesen Fall gibt es wirklich, und deshalb hat dieser Check keine solche Regel.
Der Preis: Ein Knoten, der tatsächlich keine Clients und keine Nachbarn hat,
startet alle paar Stunden das WLAN neu und danach den Knoten; das lange
`blackoutwait` macht das erträglich. Wer das für einen einzelnen Knoten nicht
will, schaltet den Check mit `wifi_blackout.settings.disabled` ab.

Er ist an keinen Chipsatz gebunden. Die vorige Version beschränkte sich auf
ath9k und hätte den Aruba AP-303 (ipq40xx) übersehen, an dem der Fehler
tatsächlich beobachtet wurde.

Herkunft und Geschichte
-----------------------

Fork von <https://git.ffho.net/FreifunkHochstift/ffho-packages> →
`ffho-ath9k-blackout-workaround` (Karsten Böddeker), das über
`eulenfunk-ath9kblackout` zu uns kam. Umbenannt, weil der Name falsch war: Der
Fehler ist nicht ath9k-spezifisch, siehe unten.

Das Paket hat jahrelang auf keinem Knoten irgendetwas getan. Drei Fehler, jeder
auf echter Hardware bestätigt:

* Es wählte Radios über `hwmode == '11g'` aus, aber OpenWrt 21.02 hat `hwmode`
  durch `band` ersetzt, also kam nie ein Interface in Frage.
* Der ifup-Hotplug-Handler deklarierte `local` auf Dateiebene, was busybox ash
  rundweg ablehnt; `/tmp/ath9kblackout.reset` wurde also nie geschrieben.
* Der Rückfall, der diese Markierung hätte anlegen sollen, prüfte auf
  `/etc/config/wireles` (ein Tippfehler); das Skript beendete sich also bei
  jedem einzelnen Run.

Die letzten beiden verdeckten den ersten: Wäre nur der Tippfehler behoben
worden, hätte jeder Knoten unabhängig vom Chipsatz alle paar Stunden sein WLAN
neu gestartet.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 2,5 KB im squashfs (xz).
- **RAM, dauerhaft:** nur Zustand unter `/tmp`: 8 KB.
- **RAM, kurzzeitig:** `wifi-blackout` alle 10 min (Lua, unter 1 s, geschätzt 0,3 bis 0,5 MB eigener Speicher).

Lizenz
------

BSD-2-Clause, siehe `LICENSE` (© 2016 Karsten Böddeker). Der frühere
Fork-Hinweis nannte GPL; maßgeblich ist die `LICENSE` im Paket.
