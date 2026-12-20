neanderfunk-wifi-blackout
=========================

**Branch v2021.1.x (Sackgasse):** Port des Pakets aus v2025.1.x
(Entscheidung adorfer, 04.10.2026), ersetzt das tote
`eulenfunk-ath9kblackout`. Ohne `neanderfunk-common`: Der Reboot läuft
inline (sync im Hintergrund, `reboot -f`, sysrq als Fallback), der Grund des
Reboots geht nur ins Syslog, und `pgrep` ersetzt `nf-pgrep`. Den
Interface-Typ ermittelt es über den Namen des Netdevs. Alles andere ist
unverändert.

Fork von <https://git.ffho.net/FreifunkHochstift/ffho-packages> →
`ffho-ath9k-blackout-workaround` (GPL, Karsten Böddeker), das über
`eulenfunk-ath9kblackout` zu uns kam. Umbenannt, weil der Name falsch war:
Der Fehler ist nicht ath9k-spezifisch, siehe unten.

Was es erkennt
--------------

Die Radios sind up und sehen aus Sicht des Treibers gesund aus, aber **auf dem
ganzen Knoten ist keine einzige Station verbunden**, kein Client, kein
Mesh-Peer, und das schon seit Stunden. Von selbst erholt sich nichts, weil
nichts im System das für einen Fehler hält.

Bewertet wird der Knoten als Ganzes, nicht je Radio: Jedes Interface mit einer
Station macht ihn gesund. Je Radio wäre ein 5-GHz-Radio ohne Clients ein
dauerhafter False Positive, viele Clients können nur 2.4 GHz.

Warum es neben den anderen Checks existiert
-------------------------------------------

Jeder andere Check in diesem Feed wird erst scharf, wenn er den gesunden State
seit dem Boot mindestens einmal gesehen hat: `no_wifi_clients` nach dem
ersten Client, `mesh_neighbours` und `bsses` nach zwei Nachbarn oder Netzen.
Diese Regel "keine Insel" ist Absicht und hält einen berechtigt einsamen
Knoten vom Eskalieren ab. Sie macht aber alle **blind für ein Radio, das vom
ersten Moment an kaputt ist**, weil der gesunde State nie eintritt und sie nie
scharf werden.

Diesen Fall gibt es wirklich, und deshalb hat dieser Check keine Regel zum
Scharfschalten. Der Preis: Ein Knoten, der tatsächlich keine Nutzenden und
keine Nachbarn hat, wird alle paar Stunden neu gestartet; das lange
`blackoutwait` hält das erträglich.

Es hängt an keinem Chipsatz. Die Vorgängerversion beschränkte sich auf ath9k
und hätte den Aruba AP-303 (ipq40xx) verpasst, an dem das tatsächlich
beobachtet wurde.

Was es tut
----------

1. Alle `stepsize` Minuten jedes eingeschaltete WLAN-Interface nach seinen
   verbundenen Stationen fragen. Irgendwo eine Station → der Knoten ist
   gesund, der Zeitstempel wird erneuert.
2. Länger als `blackoutwait` nirgends eine Station → WLAN-Restart.
3. Nach einer weiteren Runde immer noch nichts → Reboot. Im Feld hat in
   einigen dieser Fälle nur ein Reboot geholfen.

`resetwait` ist der Mindestabstand zwischen zwei dieser Aktionen, und die Uhr
wird auch jedes Mal zurückgesetzt, wenn ein Radio hochkommt. Ein frisch
konfiguriertes Radio wird also nie bewertet, bevor es eine Chance hatte.

site.conf
---------

Alles optional; die Werte in Klammern sind die eingebauten Vorgaben.

```lua
  wifi_blackout = {
    blackoutwait = 171,  -- [171] Minuten ohne jede Station, bevor es handelt
    resetwait    = 281,  -- [281] Minuten Mindestabstand zwischen zwei Aktionen
    stepsize     = 10,   -- [10]  Minuten zwischen zwei Prüfungen (Cron-Periode)
  },
```

Der alte Block `ath9kblackout = { ... }` wird zur Laufzeit weiter gelesen, eine
Site, die nicht umgestellt wurde, läuft also unverändert weiter.

Je Knoten
---------

```
uci set wifi_blackout.settings.disabled='1'             # aus
uci set wifi_blackout.settings.restarts_before_reboot='2'  # Vorgabe 1
uci set wifi_blackout.settings.check_uptime_min='10'    # Vorgabe 5
uci commit wifi_blackout
```

Das Log-Tag ist `neanderfunk-wifi-blackout`, und jede Aktion nennt den Grund,
`logread -f` zeigt also, was es entschieden hat.

Geschichte
----------

Das Paket hat jahrelang auf keinem Knoten irgendetwas getan. Drei Fehler, jeder
auf echter Hardware bestätigt:

* Es wählte die Radios nach `hwmode == '11g'` aus, aber OpenWrt 21.02 ersetzte
  `hwmode` durch `band`, also kam nie ein Interface in Frage;
* der ifup-Hotplug-Handler deklarierte `local` auf Dateiebene, was busybox ash
  rundweg ablehnt, also wurde `/tmp/ath9kblackout.reset` nie geschrieben;
* der Fallback, der diesen Marker angelegt hätte, prüfte auf
  `/etc/config/wireles` (ein Tippfehler), also beendete sich das Skript bei
  jedem einzelnen Run.

Die letzten beiden verdeckten den ersten: Wäre nur der Tippfehler behoben
worden, hätte jeder Knoten sein WLAN alle paar Stunden neu gestartet, egal
welcher Chipsatz.
