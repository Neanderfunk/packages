# neanderfunk-ssid-changer

Fork von
https://github.com/freifunk-gluon/community-packages/tree/v2023.2.x/ffac-ssid-changer,
Stand https://github.com/freifunk-gluon/community-packages/commit/91e5fa8a253b1c5cf73fca7f5f519520cf6c90c2.

Das Paket bringt ein Skript mit, das die SSID ändert, wenn keine Verbindung zu
einem Gateway besteht. Die Offline-SSID lässt sich aus Anfang und Ende des
Knotennamens oder aus der MAC-Adresse bilden; so erkennt man von außen, welcher
Knoten kein Gateway erreicht. `micrond` ruft das Skript jede Minute auf. Es
schaltet auf die Offline-SSID, wenn der Knoten mehrere Prüfungen hintereinander
kein Gateway hatte, und schaltet zurück auf die normale SSID, sobald das Gateway
wieder da ist.

Im Config-Mode lässt es sich ein- und ausschalten.

In einem festen Intervall prüft es, ob ein Gateway erreichbar ist. Dafür gibt
es zwei Verfahren:

-   `tq_limit_enabled=true` (geht nicht mit BATMAN_V): ein oberes und ein
    unteres Limit für den TQ. Solange der TQ dazwischen liegt, bleibt die SSID
    wie sie ist.

-   `tq_limit_enabled=false`: Es wird nur geprüft, ob ein Gateway erreichbar
    ist, mit

        batctl gwl -H

Ist das Gateway wieder da, kommt die normale SSID bei der nächsten
minütlichen Prüfung zurück.

`switch_timeframe` legt fest, über wie viele Minuten die Gateway-Verbindung
aufgezeichnet wird. **Nur** wenn das Gateway in mindestens der Hälfte der
Prüfungen innerhalb von `switch_timeframe` Minuten nicht erreichbar war,
wechselt die SSID auf "FF_Offline_$node_hostname" (bzw. _$node_mac).

`first` legt eine Lernphase nach dem Boot fest (in Minuten), in der die SSID
**jede Minute** auf die Offline-SSID wechseln darf.

Die Offline-SSID steht immer nur im nicht committeten uci-Delta (`uci save`,
zurückgenommen mit `uci revert`); in den Flash wird nichts geschrieben. Ein
**manuelles `uci commit` während der Offline-Phase** schreibt sie trotzdem
nach `/etc/config/wireless`, und das Revert landet dann wieder auf der
Offline-SSID. Das Skript erkennt das, setzt die SSID der Site wieder als Delta
(je Band, wie Gluons `320-gluon-client-bridge-wireless`) und loggt
`offline ssid is stored in /etc/config/wireless`; `gluon-reconfigure` repariert
die gespeicherte Konfiguration dauerhaft. Ein `gluon-reconfigure` oder
sysupgrade während der Offline-Phase schadet nicht: 320 legt `client_radio*`
mit der SSID der Site neu an. Mit `neanderfunk-banner` wird ein blankes
`uci commit` in einer interaktiven Shell verweigert, solange so ein Delta
ansteht, und `nodestatus` warnt vor einer gespeicherten Offline-SSID.

## site.conf

Diesen Block anpassen und in die `site.conf` übernehmen. Alle Keys sind
optional; fehlt einer, gilt die Vorgabe in eckigen Klammern (aus
`/lib/gluon/upgrade/500-ssid-changer`):

    ssid_changer = {
      enabled = true,            -- [true]
      switch_timeframe = 30,     -- [30] nur einmal je Zeitfenster (in Minuten) wechselt die SSID auf die Offline-SSID
                                 -- 1440: einmal am Tag
                                 -- 1: jedes Mal, wenn der Router offline geht
      first = 5,                 -- [5] die ersten Minuten nach dem Boot, in denen die Offline-SSID jede Minute
                                 -- aktiviert werden darf (muss <= switch_timeframe sein)
      prefix = 'FF_Offline_',    -- ['FF_Offline_'] kurz halten, damit Platz für den Knotennamen bleibt (kein '~'!)
      prefix_owe = 'FF_Off_OWE_',-- ['FF_Off_OWE_'] dasselbe für die OWE-SSID ("Freifunk verschluesselt")
      suffix = 'nodename',       -- ['nodename'] SSID mit 'nodename' oder 'mac' bilden, oder nur das Präfix: 'none'
      gwofflinemaxcount = 3,     -- [3] Entprellung: Minuten in Folge ohne Gateway, bis der Knoten als offline gilt;
                                 -- ein lokal per uci gesetzter Wert gewinnt

      tq_limit_enabled = false,  -- [false] bei false nur dann Offline-SSID, wenn kein Gateway erreichbar ist
                                 -- bei true ein oberes und unteres Limit zum Ein- und Ausschalten;
                                 -- dazwischen wechselt die SSID nie, damit sie nicht jede Minute hin- und herspringt:
      tq_limit_max = 45,         -- [45] oberes Limit, darüber gilt die normale SSID
      tq_limit_min = 35,         -- [35] unteres Limit, darunter gilt die Offline-SSID
    },

`debug_log_enabled` gibt es nur als uci-Option, nicht in der site.conf (siehe
unten).

# Auf der Kommandozeile

Der ssid-changer lässt sich auf der Kommandozeile mit `uci` einstellen, etwa
abschalten:

    uci set ssid-changer.settings.enabled='0'

oder das Zeitfenster auf drei Minuten setzen:

    uci set ssid-changer.settings.switch_timeframe='3'
    uci set ssid-changer.settings.first='3'

Zusätzliche Debug-Logs:

    uci set ssid-changer.settings.debug_log_enabled='1'

# Alternative: gluon-ssid-notifier

Wer die Offline-SSID nur für die Administration braucht, ist mit einer
anderen Lösung besser bedient, die bei einem Offline-Knoten nur eine
zusätzliche SSID aufspannt: <https://github.com/freifunk-kiel/gluon-ssid-notifier/>

# In die Firmware einbauen

Feed einbinden wie im [Feed-README](../README.md#using-this-feed) beschrieben,
dann `neanderfunk-ssid-changer` in `site.mk` oder `image-customization.lua`
eintragen.

# Herkunft

Zusammengeführt aus https://github.com/ffac/gluon-ssid-changer,
https://github.com/viisauksena/gluon-ssid-changer und
https://github.com/tecff/gluon-packages/tree/main/tecff-ssid-changer.
SSID-Changer sind unter anderem im Einsatz bei:

-   [Freifunk Aachen](https://github.com/ffac/gluon-ssid-changer/)
-   [Freifunk Kiel](https://github.com/freifunk-kiel/gluon-ssid-notifier)
-   Freifunk Kreis Gütersloh
-   [Freifunk Nord](https://github.com/Freifunk-Nord/gluon-ssid-changer)
-   [Eulenfunk](https://github.com/eulenfunk/packages/tree/v2020.1.x/gluon-ssid-changer)
-   Freifunk Vogtland
-   [Freifunk Berlin](https://github.com/freifunk-berlin/falter-packages/tree/master/packages/falter-berlin-ssid-changer)
-   [Freifunk Stuttgart](https://gitlab.freifunk-stuttgart.de/firmware/gluon-packages.git)
-   [Freifunk Altdorf](https://github.com/tecff/gluon-packages/tree/main/tecff-ssid-changer)


Pakete, die sich ausschließen
-----------------------------

Das Paket erklärt `CONFLICTS:=ffac-ssid-changer gluon-ssid-changer`. Es ist ein
Fork von `ffac-ssid-changer`, installiert genau dieselben sechs Pfade, nutzt
dieselben Zustandsdateien in `/tmp` und steuert dieselbe SSID; beide zusammen
kann man also nur aus Versehen installieren. Der Paketmanager verweigert das
jetzt, statt es dem zu überlassen, der `image-customization.lua` bearbeitet.
`gluon-ssid-changer` ist die ältere Shell-Variante, die dieser Feed früher
mitbrachte (hier entfernt, upstream noch vorhanden).

`ffac-eol-ssid` ist *kein* Konflikt: anderer Zweck, andere Dateien, beide
lassen sich zusammen nutzen.

Stand 2026-09-06: TQ-Schwelle war wirkungslos
---------------------------------------------

`calculate_tq_limit()` las den TQ des gewaehlten Gateways so:

```
batctl gwl -H | grep -e "^\*" | awk -F"[()]" "{print $2}" | tr -d " "
```

Das awk-Programm steht in **doppelten** Anfuehrungszeichen, also expandierte die
Shell das `$2` zu leer, awk bekam `{print }` und gab damit die ganze Zeile aus:

```
*02:ca:ff:ee:21:03(255)02:ca:ff:ee:21:03[mesh-vpn]:1024.0/1024.0MBit
```

`tonumber()` darauf ist `nil`, `calculate_tq_limit()` lief also bei jedem Aufruf
in den Rueckfall und lieferte immer `online`. Die TQ-Schwelle hat damit nie
gegriffen, obwohl `tq_limit_enabled=1` auf den Knoten gesetzt ist - ein Knoten
mit schlechtem, aber vorhandenem Gateway wechselte nie auf die Offline-SSID.
An zwei Geraeten gemessen. Mit einfachen Anfuehrungszeichen kommt der Wert
korrekt heraus (255 bzw. 254).

## Zustandsdateien in /tmp

Alles nur im RAM, bis zum naechsten Boot. Die Namen der drei aelteren Dateien
fuehren in die Irre - sie klingen nach Summen, sind aber keine:

| Datei | Inhalt |
|---|---|
| `ssid-changer-count` | Minuten, die im laufenden Fenster (`switch_timeframe`) als offline galten. An jeder Fenstergrenze auf 0 oder 1 gesetzt, mit Gateway sofort 0 - bei `switch_timeframe = 2` also 0 bis 2. |
| `ssid-changer-gwofflinecount` | Entprellung: Minuten in Folge ohne Gateway, bis `gwofflinemaxcount`; erst danach gilt der Knoten als offline. Nach dem gezaehlten Ausfall `gwofflinemaxcount + 1`, mit Gateway sofort 0. |
| `ssid-changer-offline` | 0/1: galt der Knoten am letzten Fensterwechsel als offline. Nur Diagnose - sagt nicht, ob die Offline-SSID geschaltet hat. |
| `ssid-changer-offline-switches` | **Zaehler seit Boot:** wie oft die Offline-SSID geschaltet wurde. Gezaehlt wird die Entscheidung, einmal je Ausfall, auch wenn `wifi reconf` gerade gesperrt war. |
| `ssid-changer-gateway-losses` | **Zaehler seit Boot:** wie oft das Gateway verloren ging - nach der Entprellung; ein Wackler unter `gwofflinemaxcount` Minuten zaehlt nicht. |

Die beiden Zaehler legt das Skript beim ersten Lauf mit 0 an; die Statusseite
erkennt daran, dass das Paket sie fuehrt. Geschrieben werden sie ueber eine
Nebendatei und `rename`, damit ein Abbruch sie nicht leert.

Die Umschaltentscheidungen sind dadurch unveraendert: auf einem Pruefstand, der
das Skript Minute fuer Minute durch Ausfaelle, einen kurzen Wackler, einen
gesperrten `wifi reconf` und `gwofflinemaxcount = 0` schickt, entscheidet es
Minute fuer Minute wie vorher; hinzu kommen nur die Zaehler.

## Abgleich mit Upstream (16.10.2026)

Vor dem RC-Bau 2025.1 gegen `ffac-ssid-changer` und den offenen
[community-packages PR #180](https://github.com/freifunk-gluon/community-packages/pull/180)
geprueft. Dessen Hauptpunkt, die vertauschte Hysterese im mittleren TQ-Bereich
(upstream `is_online = off_count > 0`), ist hier seit 06.09.2026 behoben
(`is_online = off_count == 0`, wie der Kommentar es meint): zwischen
`tq_limit_min` und `tq_limit_max` bleibt der bisherige Zustand. Die uebrigen
Punkte des PR (Umschalten nur an Fenstergrenzen, Umschalten in den ersten
Minuten nach dem Boot, `uci:save` in der Schleife, leere Zustandsdateien)
wirken mit unseren Site-Werten (`switch_timeframe = 2`, `first = 10`,
`gwofflinemaxcount = 3`, `tq_limit` 35/45) nicht oder sind schon behoben.
Feldbeobachtung: kein Flappen der Offline-SSID. Keine Aenderung.

## Platzbedarf

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 3 KB im squashfs (xz).
- **RAM, dauerhaft:** nur Zustand unter `/tmp`: 20 KB.
- **RAM, kurzzeitig:** `ssid-changer.lua` jede Minute (Lua, unter 1 s, geschätzt 0,3 bis 0,5 MB eigener Speicher).
