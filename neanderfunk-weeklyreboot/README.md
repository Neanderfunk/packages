neanderfunk-weeklyreboot
========================

Startet einen Knoten einmal pro Woche neu, am Donnerstagmorgen zu einer
zufälligen Zeit zwischen 3:15 und 6:00 Uhr.

Unsere Begründung: Ein Knoten kann manche Fehlerzustände von innen nicht
erkennen; ein regelmäßiger Reboot räumt sie ab, bevor sie auffallen. Andere
Communities verzichten darauf oder starten täglich neu. Ist gerade ein
Autoupdater-Run aktiv, fällt der
Reboot für diese Woche aus, statt das Update zu unterbrechen (`flock` auf
`/var/lock/autoupdater.lock`, dann `pgrep sysupgrade`, siehe unten). Der
Zeitplan steht fest in `files/usr/lib/micron.d/weeklyreboot`; eine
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
* **Wenn die Uhr beim Start des Jobs noch nicht per ntp gestellt war und die Uptime unter 7 Tagen
  liegt.** Ohne ntp startet die Uhr bei jedem Boot mit der Bauzeit der Firmware
  (`sysfixtime`). Wurde das Image an einem Donnerstag gegen 02:00 gebaut,
  erreicht so ein Knoten die Cron-Zeit `15 3 * * 4` etwa eine Stunde nach jedem
  Boot und rebootet endlos. Der Knoten soll trotzdem regelmäßig neu
  starten, nur eben nach Laufzeit statt nach Wochentag: Der Cron-Eintrag greift
  auch mit falscher Uhr nur einmal pro (falscher) Woche, die 7-Tage-Bedingung macht
  daraus also einen echten Wochenrhythmus statt einer Stundenschleife.

Es zählt der Moment, in dem der Cron-Eintrag feuert, nicht das Ende der
Zufallsverzögerung: Kommt ntp erst während der Wartezeit, war „Donnerstag
3:15“ trotzdem eine falsche Uhrzeit nach dem Boot. Die meisten Knoten haben
keine RTC, das kann also jeden treffen, der länger auf ntp wartet.

Die Markierung für „Uhr wurde gestellt“ setzt
`/etc/hotplug.d/ntp/99-neanderfunk-weeklyreboot`: ntpd läuft mit
`-S /usr/sbin/ntpd-hotplug` und löst bei der Synchronisation ein
Hotplug-Ereignis mit `ACTION=stratum` aus. Die Datei liegt in `/tmp` und
entsteht nach jedem Boot erst mit der ersten Zeitsynchronisation.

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
