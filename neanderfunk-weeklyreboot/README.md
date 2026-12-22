neanderfunk-weeklyreboot
========================

Das Skript rebootet einen Knoten einmal pro Woche, donnerstags früh zu einer
zufälligen Zeit zwischen 3:15 und 6:00 Uhr.

Das räumt lang laufende Speicher- und State-Probleme auf Knoten ab, die sonst
monatelang laufen. Läuft gerade ein Autoupdater-Run, fällt der Reboot für
diese Woche aus, statt das Update zu unterbrechen (`flock` auf
`/var/lock/autoupdater.lock`, dann `pgrep sysupgrade`, siehe unten). Der
Zeitplan steht fest in `files/usr/lib/micron.d/weeklyreboot`; eine Option in
der site.conf gibt es nicht. Wer Tag oder Uhrzeit ändern will, muss diese
Cron-Zeile ändern und neu bauen.

Den Feed in der Datei `modules` der Site eintragen (neben `site.conf`):

```
GLUON_SITE_FEEDS="neanderfunk"
PACKAGES_NEANDERFUNK_REPO=https://github.com/Neanderfunk/packages.git
PACKAGES_NEANDERFUNK_BRANCH=v2021.1.x
PACKAGES_NEANDERFUNK_COMMIT=<commit>
```

Dann `neanderfunk-weeklyreboot` in `site.mk` oder `image-customization.lua`
eintragen. `<commit>` durch einen Commit des Branches `v2021.1.x` ersetzen.
Nutzt die Site schon andere Feeds, `neanderfunk` an das vorhandene
`GLUON_SITE_FEEDS` anhängen, statt es zu ersetzen. Siehe auch
[Feed einbinden](../README.md#feed-einbinden).


Pakete, die sich ausschließen
-----------------------------

Deklariert `CONFLICTS:=ffac-weeklyreboot gluon-weeklyreboot`.
`ffac-weeklyreboot` installiert dieselben zwei Pfade und tut dasselbe;
`gluon-weeklyreboot` ist der frühere Name dieses Pakets und existiert
upstream noch.

Wann NICHT rebootet wird
------------------------

* **In den ersten 60 Minuten nach dem Boot.** Der Knoten ist gerade
  hochgekommen, ein weiterer Reboot bringt nichts. Geprüft wird nach der
  Zufallsverzögerung, weil die bis zu 2h46 dauern kann.
* **Während ein Autoupdater läuft.** Zweistufig: `flock` auf
  `/var/lock/autoupdater.lock` deckt Download und Prüfung ab, `pgrep
  sysupgrade` den Flash selbst. Beides fail-safe: im Zweifel kein Reboot, denn
  ein Reboot in einen laufenden Flash macht aus dem Knoten einen Brick.
* **Wenn die Uhr beim Start des Jobs noch nicht per ntp gestellt war und die Uptime unter 7 Tagen
  liegt.** Ohne ntp startet die Uhr bei jedem Boot mit der Build-Zeit der
  Firmware (`sysfixtime`). Wurde das Image an einem Donnerstag gegen 02:00
  gebaut, erreicht so ein Knoten die Cron-Zeit `15 3 * * 4` etwa eine Stunde
  nach jedem Boot und rebootet endlos. Der Knoten soll trotzdem regelmäßig
  neu starten, nur eben nach Laufzeit statt nach Wochentag: Der Cron feuert
  auch mit falscher Uhr nur einmal pro (falscher) Woche, die 7-Tage-Bedingung
  macht daraus also einen echten Wochenrhythmus statt einer Stundenschleife.

Es zählt der Moment, in dem der Cron-Eintrag feuert, nicht das Ende der
Zufallsverzögerung: Kommt ntp erst während der Wartezeit, war „Donnerstag
3:15“ trotzdem eine falsche Uhrzeit nach dem Boot. Die meisten Knoten haben
keine RTC, das kann also jeden treffen, der länger auf ntp wartet.

Die Markierung für "Uhr wurde gestellt" setzt
`/etc/hotplug.d/ntp/99-neanderfunk-weeklyreboot`: ntpd läuft mit
`-S /usr/sbin/ntpd-hotplug` und feuert bei Synchronisation ein Ereignis mit
`ACTION=stratum`. Die Datei liegt in `/tmp`, muss also nach jedem Boot neu
verdient werden.
