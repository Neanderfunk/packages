neanderfunk-weeklyreboot
========================

Startet einen Knoten einmal pro Woche neu, am Donnerstagmorgen zu einer
zufälligen Zeit zwischen 3:15 und 6:00 Uhr.

Unsere Begründung: Ein Knoten kann manche Fehlerzustände von innen nicht
erkennen; ein regelmäßiger Reboot räumt sie ab, bevor sie auffallen. Andere
Communities verzichten darauf oder starten täglich neu.

Der Zeitplan steht fest in `files/usr/lib/micron.d/weeklyreboot`; eine
site.conf-Option dafür gibt es nicht. Wer Tag oder Uhrzeit ändern will, muss
diese Cron-Zeile ändern und neu bauen.

Feed einbinden wie im [Feed-README](../README.md#using-this-feed) beschrieben,
dann `neanderfunk-weeklyreboot` in `site.mk` oder `image-customization.lua`
eintragen.

Pakete, die sich ausschließen
-----------------------------

Setzt `CONFLICTS:=ffac-weeklyreboot gluon-weeklyreboot`. `ffac-weeklyreboot`
installiert dieselben zwei Pfade und erledigt dieselbe Aufgabe;
`gluon-weeklyreboot` hieß dieses Paket vor der Umbenennung, upstream gibt es
das noch.

Wann NICHT rebootet wird
------------------------

* **In den ersten 60 Minuten nach dem Boot.** Der Knoten ist gerade
  hochgekommen, ein weiterer Reboot bringt nichts. Geprüft wird nach der
  Zufallsverzögerung, weil die bis zu 2 h 46 min dauern kann.
* **Während ein Autoupdater läuft.** Zweistufig: `flock` auf
  `/var/lock/autoupdater.lock` deckt Download und Prüfung ab, `pgrep
  sysupgrade` den Flash selbst. Beides fail-safe: im Zweifel kein Reboot, denn
  ein Reboot in einen laufenden Flash brickt den Knoten.
* **Wenn ntp die Uhr beim Start des Jobs noch nicht gestellt hatte und der
  Knoten weniger als 7 Tage läuft.** Die meisten Knoten haben keine RTC. Ihre
  Uhr startet mit der jüngsten Dateizeit unter `/etc` (`sysfixtime`), nach
  einem frischen Flash also etwa mit der Bauzeit der Firmware. Liegt die an
  einem Donnerstag gegen 02:00, erreicht der Knoten die Cron-Zeit `15 3 * * 4`
  etwa eine Stunde nach jedem Boot und würde endlos rebooten.
  Es zählt der Moment, in dem der Cron-Eintrag feuert: Kommt ntp erst während
  der Zufallsverzögerung, war „Donnerstag 3:15“ trotzdem falsch.
  Ganz ohne ntp startet der Knoten nach Laufzeit neu: Der Cron-Eintrag greift
  auch mit falscher Uhr nur einmal pro (falscher) Woche, mit der
  7-Tage-Bedingung wird daraus ein Wochenrhythmus.

Die Markierung für „Uhr wurde gestellt“ setzt
`/etc/hotplug.d/ntp/99-neanderfunk-weeklyreboot`: ntpd läuft mit
`-S /usr/sbin/ntpd-hotplug` und löst bei der Synchronisation ein
Hotplug-Ereignis mit `ACTION=stratum` aus. Die Datei liegt in `/tmp` und
entsteht nach jedem Boot erst mit der ersten Zeitsynchronisation.

Wenn das Herunterfahren hängt
-----------------------------

Der Reboot ist ein geordnetes `reboot`: Erst laufen die Stop-Skripte, dann
startet das Gerät neu. Ein hängendes Stop-Skript beendet OpenWrts procd nach
15 Sekunden selbst. Lässt sich ein Prozess gar nicht beenden oder reagiert procd
nicht, liefe der Knoten halb beendet weiter. Ab Version 3 startet er deshalb nach
150 Sekunden hart neu (`nf_reboot_hard` aus neanderfunk-common). Nur dieser Fall
steht im Reboot-Log, als `[weeklyreboot]`, solange der Flash dann noch
beschreibbar ist. Hängt erst der Kernel ganz am Ende des Herunterfahrens, hilft
das nicht, dann läuft kein Skript mehr.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 1 KB im squashfs (xz).
- **RAM, dauerhaft:** nichts.
- **RAM, kurzzeitig:** einmal pro Woche (Shell) und bei der ersten Zeitsynchronisation (Hotplug).

Lizenz
------

BSD-2-Clause, siehe `LICENSE`.
