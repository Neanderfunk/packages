neanderfunk-weeklyreboot
========================

Startet einen Knoten einmal pro Woche neu, am Donnerstagmorgen zu einer
zufälligen Zeit zwischen 3:15 und 6:00 Uhr.

Das räumt Speicher- und Zustandsprobleme ab, die sich auf Knoten ansammeln,
die sonst monatelang durchlaufen. Läuft gerade ein Autoupdater, fällt der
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

Erklärt `CONFLICTS:=ffac-weeklyreboot gluon-weeklyreboot`. `ffac-weeklyreboot`
installiert dieselben zwei Pfade und erledigt dieselbe Aufgabe;
`gluon-weeklyreboot` hieß dieses Paket vor der Umbenennung, upstream gibt es
das noch.

Wann NICHT rebootet wird
------------------------

* **In den ersten 60 Minuten nach dem Boot.** Der Knoten ist gerade
  hochgekommen, ein weiterer Neustart bringt nichts. Geprueft wird nach der
  Zufallsverzoegerung, weil die bis zu 2h46 dauern kann.
* **Waehrend ein Autoupdater laeuft.** Zweistufig: `flock` auf
  `/var/lock/autoupdater.lock` deckt Download und Pruefung ab, `pgrep
  sysupgrade` den Flash selbst. Beides fail-safe - im Zweifel kein Reboot, denn
  ein Reboot in einen laufenden Flash brickt den Knoten.
* **Solange die Uhr nie per ntp gestellt wurde und die Uptime unter 7 Tagen
  liegt.** Ohne ntp startet die Uhr bei jedem Boot mit der Bauzeit der Firmware
  (`sysfixtime`). Wurde das Image an einem Donnerstag gegen 02:00 gebaut,
  erreicht so ein Knoten die Cron-Zeit `15 3 * * 4` etwa eine Stunde nach jedem
  Boot - und rebootet endlos. Der Knoten soll trotzdem regelmaessig neu
  starten, nur eben nach Laufzeit statt nach Wochentag: der Cron feuert auch
  mit falscher Uhr nur einmal pro (falscher) Woche, die 7-Tage-Bedingung macht
  daraus also einen echten Wochenrhythmus statt einer Stundenschleife.

Die Markierung fuer "Uhr wurde gestellt" setzt
`/etc/hotplug.d/ntp/99-neanderfunk-weeklyreboot`: ntpd laeuft mit
`-S /usr/sbin/ntpd-hotplug` und feuert bei Synchronisation ein Ereignis mit
`ACTION=stratum`. Die Datei liegt in `/tmp`, muss also nach jedem Boot neu
verdient werden.

Platzbedarf
-----------

Schätzung (22.11.2026, Build 26112210bro). Methode und alle Pakete im
Vergleich: [docs/platzbedarf.md](../docs/platzbedarf.md).

- **Flash:** etwa 1 KB im squashfs (xz).
- **RAM, dauerhaft:** nichts.
- **RAM, kurzzeitig:** einmal pro Woche (Shell) und bei der ersten Zeitsynchronisation (Hotplug).
